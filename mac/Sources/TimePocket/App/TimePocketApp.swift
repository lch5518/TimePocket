import AppKit
import SwiftUI

@main
@MainActor
enum TimePocketApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var store: FocusStore!
    private var item: NSStatusItem!
    private let popover = NSPopover()
    private var floating: NSPanel?
    private let keys = HotKeys()
    private var clock: Timer?
    private var windows: [String:NSWindow] = [:]
    private var quitSource: DispatchSourceSignal?
    private var previous: NSRunningApplication?
    private var lastIcon: MenuBarIcon?
    private var isDemo: Bool { Bundle.main.bundleIdentifier == "app.timepocket.mac.preview" || CommandLine.arguments.contains("--preview-session") }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if !isDemo, let id = Bundle.main.bundleIdentifier,
           let other = NSRunningApplication.runningApplications(withBundleIdentifier:id).first(where: {
               $0.processIdentifier != ProcessInfo.processInfo.processIdentifier && !$0.isTerminated
           }) {
            DistributedNotificationCenter.default().postNotificationName(.init("app.timepocket.mac.show"), object:nil, userInfo:nil, deliverImmediately:true)
            other.activate()
            NSApp.terminate(nil)
            return
        }
        let directory = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
            .appendingPathComponent("TimePocket",isDirectory:true)
        let path = directory.appendingPathComponent("TimePocket.sqlite")
        let first = !FileManager.default.fileExists(atPath:path.path)
        do {
            let db = try Database(url:isDemo ? nil : path)
            store = try FocusStore(db)
            #if DEBUG
            if isDemo {
                try store.change {
                    try $0.saveProject(L10n.demoDevelopment)
                    try $0.saveProject(L10n.demoMeetings)
                    try $0.saveProject(L10n.demoWriting)
                }
            }
            #endif
        } catch {
            NSApp.activate(ignoringOtherApps:true)
            let alert = NSAlert(error:error)
            alert.messageText = L10n.dbNotOpen
            alert.informativeText = error.localizedDescription + "\n" + path.path
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        buildMenu()
        item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        item.autosaveName = "TimePocketTimer"
        item.button?.target = self
        item.button?.action = #selector(toggle)
        item.button?.font = .monospacedDigitSystemFont(ofSize:13, weight:.medium)
        item.button?.imagePosition = .imageLeading
        item.button?.sendAction(on:[.leftMouseUp,.rightMouseUp])
        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self
        store.playChime = { NSSound(named: NSSound.Name("Glass"))?.play() }
        store.refresh = { [weak self] in self?.render() }
        store.languageChanged = { [weak self] in
            guard let self else { return }
            self.buildMenu()
            self.windows["settings"]?.title = L10n.settings
            self.windows["history"]?.title = L10n.historyWindow
            self.render()
        }
        store.hide = { [weak self] in self?.closePanel() }
        store.reveal = { [weak self] in self?.showPanel() }
        store.settings = { [weak self] id in self?.settings(project:id) }
        store.records = { [weak self] id in self?.records(edit:id) }
        store.updateKeys = { [weak self] value in try self?.keys.apply(value) }
        keys.run = { [weak self] value in self?.hotKey(value) }
        do { try keys.apply(store.ledger.shortcuts) }
        catch { store.message = error.localizedDescription }
        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(self, selector:#selector(sleeping), name:NSWorkspace.willSleepNotification, object:nil)
        nc.addObserver(self, selector:#selector(wake), name:NSWorkspace.didWakeNotification, object:nil)
        DistributedNotificationCenter.default().addObserver(self,selector:#selector(reopen),name:.init("app.timepocket.mac.show"),object:nil)
        let timer = Timer(timeInterval:1,target:self,selector:#selector(tick),userInfo:nil,repeats:true)
        timer.tolerance = 0.08
        clock = timer
        RunLoop.main.add(timer,forMode:.common)
        signal(SIGTERM,SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal:SIGTERM,queue:.main)
        source.setEventHandler { NSApp.terminate(nil) }
        source.resume()
        quitSource = source
        render()
        if first || isDemo || store.recovery != nil || store.message != nil || store.ledger.current?.pause != nil {
            // Wait for the menu bar to position the item before choosing a popover or window.
            DispatchQueue.main.asyncAfter(deadline:.now() + 0.4) { [weak self] in self?.showPanel() }
        }
    }

    @objc private func tick() { store.tick() }
    @objc private func sleeping() { store.perform { try store.suspend(.sleep) } }
    @objc private func wake() {
        if store.ledger.current?.running == true && store.recovery == nil { store.requireReview() }
        store.tick()
    }
    @objc private func reopen() { showPanel() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if store != nil { showPanel() }
        return true
    }

    private func render() {
        guard let button = item?.button else { return }
        let active = store.ledger.current
        let rest = store.ledger.plan.rest
        let icon = MenuBarIcon(running: active?.running, needsReview: store.recovery != nil,
                               resting: rest != nil, ready: store.ready)
        if lastIcon != icon {
            button.image = icon.image()
            lastIcon = icon
        }
        let time = store.menuBarTime
        var project: String?
        var state = L10n.idle
        if let rest {
            state = store.ready ? L10n.ready : (rest.isLong ? L10n.longBreak : L10n.shortBreak)
        } else if let active {
            state = active.pause?.label ?? L10n.running
            if store.ledger.plan.enabled { state += " · " + L10n.pomodoro + " " + store.ledger.plan.roundLabel }
            if store.ledger.showName {
                let name = store.ledger.name(active.project)
                project = String(name.prefix(6)) + (name.count > 6 ? "…" : "")
            }
        }
        let layout = MenuBarLayout.current(for:button)
        let font = button.font ?? NSFont.menuBarFont(ofSize:13)
        let label = MenuBarLayout.title(time:time, project:project,
                                        width:store.menuBarShowsTime ? (layout?.availableWidth ?? 0) : 0) { text in
            let textWidth = (text as NSString).size(withAttributes:[.font:font]).width
            return ceil(textWidth) + (button.image?.size.width ?? 16) + 20
        }
        let position: NSControl.ImagePosition = label.isEmpty ? .imageOnly : .imageLeading
        if position != button.imagePosition { button.imagePosition = position }
        if label != button.title { button.title = label }
        if store.recovery != nil { state = L10n.review }
        let timer = store.menuBarCurrentTime
        let current = timer.isEmpty ? nil : L10n.currentTimer + " " + timer
        let total = L10n.todayTotal + " " + Clock.full(store.today.seconds)
        let details = ["Time Pocket", state, project, current, total].compactMap { $0 }.joined(separator:" · ")
        button.setAccessibilityLabel(details)
        if button.toolTip != details { button.toolTip = details }
    }

    @objc private func toggle() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            let menu = NSMenu()
            menu.addItem(withTitle:L10n.history,action:#selector(openRecords),keyEquivalent:"").target = self
            menu.addItem(withTitle:L10n.openSettings,action:#selector(openSettings),keyEquivalent:",").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle:L10n.quit,action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
            item.menu = menu
            item.button?.performClick(nil)
            item.menu = nil
        } else { togglePanel() }
    }

    private func togglePanel() {
        if popover.isShown || floating?.isVisible == true { closePanel() }
        else { showPanel() }
    }
    private func showPanel() {
        guard let button = item?.button else { return }
        if let floating, floating.isVisible {
            NSApp.activate(ignoringOtherApps:true)
            floating.makeKeyAndOrderFront(nil)
            return
        }
        if popover.isShown {
            if MenuBarLayout.current(for:button)?.canAnchor == true { return }
            popover.performClose(nil)
        }
        let app = NSWorkspace.shared.frontmostApplication
        if app?.processIdentifier != ProcessInfo.processInfo.processIdentifier { previous = app }
        let view = NSHostingController(rootView:LanguageRoot(store:store,content:PocketView(store:store)))
        view.sizingOptions = [.preferredContentSize,.intrinsicContentSize]
        NSApp.activate(ignoringOtherApps:true)
        if MenuBarLayout.current(for:button)?.canAnchor == true {
            popover.contentViewController = view
            popover.show(relativeTo:button.bounds,of:button,preferredEdge:.minY)
            popover.contentViewController?.view.window?.makeKey()
            if popover.isShown { return }
        }
        let panel = NSPanel(contentRect:.zero,styleMask:[.titled,.closable,.utilityWindow],backing:.buffered,defer:false)
        panel.title = "Time Pocket"
        panel.isFloatingPanel = true
        panel.contentViewController = view
        panel.setContentSize(view.view.fittingSize)
        panel.center()
        panel.makeKeyAndOrderFront(nil)
        floating = panel
    }
    private func closePanel(restore: Bool = true) {
        let visible = popover.isShown || floating?.isVisible == true
        let app = previous
        previous = nil
        popover.performClose(nil)
        floating?.orderOut(nil)
        floating = nil
        if restore && visible { app?.activate() }
    }
    func popoverDidClose(_ notification: Notification) {
        previous = nil
    }

    private func hotKey(_ value: String) {
        if value == "panel" { togglePanel(); return }
        store.perform {
            switch value {
            case "pause": try store.toggle()
            case "end": try store.finish()
            default:
                if let id = UUID(uuidString:value) { try store.select(id) }
            }
        }
    }
    private func buildMenu() {
        let bar = NSMenu()
        func submenu(_ title: String, _ items: [(String,Selector,String)]) {
            let root = bar.addItem(withTitle:title,action:nil,keyEquivalent:"")
            let menu = NSMenu(title:title)
            for (label,sel,key) in items { menu.addItem(withTitle:label,action:sel,keyEquivalent:key) }
            root.submenu = menu
        }
        submenu("Time Pocket", [(L10n.openSettings,#selector(openSettings),","), (L10n.quit,#selector(NSApplication.terminate(_:)),"q")])
        submenu(L10n.file,[(L10n.history,#selector(openRecords),"1"),(L10n.close,#selector(NSWindow.performClose(_:)),"w")])
        submenu(L10n.edit,[(L10n.undo,Selector(("undo:")),"z"),(L10n.redo,Selector(("redo:")),"Z"),
                      (L10n.cut,#selector(NSText.cut(_:)),"x"),(L10n.copy,#selector(NSText.copy(_:)),"c"),
                      (L10n.paste,#selector(NSText.paste(_:)),"v"),(L10n.selectAll,#selector(NSText.selectAll(_:)),"a")])
        NSApp.mainMenu = bar
    }
    @objc private func openSettings() { settings(project:nil) }
    @objc private func openRecords() { records(edit:nil) }
    private func settings(project:UUID?) {
        present("settings",title:L10n.settings,size:NSSize(width:580,height:540), refresh:project != nil,
                content:PreferencesView(store:store,project:project))
    }
    private func records(edit:UUID?) {
        present("history",title:L10n.historyWindow,size:NSSize(width:800,height:550),refresh:edit != nil,
                content:HistoryView(store:store,edit:edit))
    }
    private func present<Content:View>(_ key: String, title: String, size: NSSize, refresh: Bool, content: Content) {
        closePanel(restore:false)
        NSApp.activate(ignoringOtherApps:true)
        if let window = windows[key], window.isVisible, !refresh || window.attachedSheet != nil {
            window.makeKeyAndOrderFront(nil)
            return
        }
        let window = windows[key] ?? NSWindow(contentRect:NSRect(origin:.zero,size:size),
            styleMask:[.titled,.closable,.resizable,.miniaturizable],backing:.buffered,defer:false)
        window.title = title
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView:LanguageRoot(store:store,content:content.tint(.orange)))
        window.contentMinSize = NSSize(width:size.width-65,height:430)
        if windows[key] == nil { window.setContentSize(size); window.center(); window.setFrameAutosaveName("TimePocket-"+key) }
        windows[key] = window
        window.makeKeyAndOrderFront(nil)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let store else { return .terminateNow }
        do { try store.suspend(.quit); return .terminateNow }
        catch {
            let alert = NSAlert(error:error)
            alert.runModal()
            return .terminateCancel
        }
    }
    func applicationWillTerminate(_ notification: Notification) {
        clock?.invalidate()
        keys.clear()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
    }
}
