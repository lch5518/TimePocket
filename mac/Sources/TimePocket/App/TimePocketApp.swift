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
    private let updater = AppUpdater()
    private let settingsNav = SettingsNavigation()
    private var item: NSStatusItem!
    private let popover = NSPopover()
    private var anchorWindow: NSPanel?
    private let keys = HotKeys()
    private var clock: Timer?
    private var updateTimer: Timer?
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
        popover.delegate = self
        store.playChime = { NSSound(named: NSSound.Name("Glass"))?.play() }
        store.refresh = { [weak self] in self?.render() }
        store.languageChanged = { [weak self] in
            guard let self else { return }
            self.buildMenu()
            self.windows["settings"]?.title = L10n.settings
            self.windows["history"]?.title = L10n.historyWindow
            self.windows["adjust"]?.title = L10n.adjustTime
            self.render()
        }
        store.hide = { [weak self] in self?.closePanel() }
        store.reveal = { [weak self] in self?.showPanel() }
        store.settings = { [weak self] id in self?.settings(project:id) }
        store.records = { [weak self] id in self?.records(edit:id) }
        store.adjust = { [weak self] id in self?.presentAdjustment(project: id) }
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
            // Wait for the menu bar to position the item before attaching the popover.
            DispatchQueue.main.asyncAfter(deadline:.now() + 0.4) { [weak self] in self?.showPanel() }
        }
        if !isDemo {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
                self?.updater.checkIfDue()
            }
            let daily = Timer(timeInterval: 3600, target: self, selector: #selector(checkUpdatesIfDue), userInfo: nil, repeats: true)
            daily.tolerance = 120
            updateTimer = daily
            RunLoop.main.add(daily, forMode: .common)
        }
    }

    @objc private func tick() { store.tick() }
    @objc private func checkUpdatesIfDue() { if !isDemo { updater.checkIfDue() } }
    @objc private func sleeping() { store.perform { try store.suspend(.sleep) } }
    @objc private func wake() {
        if store.ledger.current?.running == true && store.recovery == nil { store.requireReview() }
        store.tick()
        if !isDemo { updater.checkIfDue() }
    }
    @objc private func reopen() { showPanel() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if store != nil { showPanel() }
        return true
    }

    private func render() {
        guard let button = item?.button else { return }
        let active = store.ledger.current
        let count = store.ledger.runningCount
        let rest = store.ledger.plan.rest
        let icon = MenuBarIcon(running: active?.running, needsReview: store.recovery != nil,
                               resting: rest != nil, ready: store.ready, runningCount: count)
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
        if count > 1 { state = L10n.runningCount(count) }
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
        var details = ["Time Pocket", state, project, current, total].compactMap { $0 }.joined(separator:" · ")
        if store.ledger.showName && store.ledger.timers.count > 1 {
            for timer in store.ledger.timers {
                let value = timer.clock(at: store.time, plan: store.ledger.plan)
                let status = timer.session?.pause?.label ?? timer.rest.map { $0.isLong ? L10n.longBreak : L10n.shortBreak } ?? L10n.running
                details += "\n" + store.ledger.name(timer.project) + " · " + status + " " + value
            }
        }
        button.setAccessibilityLabel(details)
        if button.toolTip != details { button.toolTip = details }
    }

    @objc private func toggle() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            let menu = NSMenu()
            menu.addItem(withTitle:L10n.history,action:#selector(openRecords),keyEquivalent:"").target = self
            menu.addItem(withTitle:L10n.openSettings,action:#selector(openSettings),keyEquivalent:",").target = self
            menu.addItem(withTitle:L10n.checkForUpdatesMenu,action:#selector(checkForUpdates),keyEquivalent:"").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle:L10n.quit,action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
            item.menu = menu
            item.button?.performClick(nil)
            item.menu = nil
        } else { togglePanel(click: NSEvent.mouseLocation) }
    }

    private func togglePanel(click: CGPoint? = nil) {
        if popover.isShown { closePanel() }
        else { showPanel(click: click) }
    }

    private func showPanel(click: CGPoint? = nil) {
        guard let button = item?.button, !popover.isShown else { return }
        let app = NSWorkspace.shared.frontmostApplication
        if app?.processIdentifier != ProcessInfo.processInfo.processIdentifier { previous = app }
        let pointer = click ?? NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main
        let layout = MenuBarLayout.current(for: button)
        let view = NSHostingController(rootView: LanguageRoot(store: store, content: PocketView(store: store, updater: updater)))
        view.sizingOptions = [.preferredContentSize, .intrinsicContentSize]
        popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        popover.contentViewController = view
        NSApp.activate(ignoringOtherApps: true)
        // A real click is stronger evidence than the item's visibility or notch estimate.
        if let layout, layout.canPresent(at: click) {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
        if !popover.isShown, let screen {
            // A hidden status item (or a replicated menu bar on another display)
            // still needs a real on-screen view for AppKit to anchor the popover.
            let frame = MenuBarLayout.anchorFrame(screen: screen.frame, visible: screen.visibleFrame,
                                                  barHeight: NSStatusBar.system.thickness, click: click)
            let anchor = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
            anchor.isOpaque = false
            anchor.backgroundColor = .clear
            anchor.hasShadow = false
            anchor.ignoresMouseEvents = true
            anchor.level = .statusBar
            anchor.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            anchorWindow = anchor
            anchor.orderFrontRegardless()
            if let host = anchor.contentView {
                popover.show(relativeTo: host.bounds, of: host, preferredEdge: .minY)
            }
            if !popover.isShown { discardAnchor() }
        }
        popover.contentViewController?.view.window?.makeKey()
    }

    private func discardAnchor() {
        anchorWindow?.orderOut(nil)
        anchorWindow = nil
    }

    private func closePanel(restore: Bool = true) {
        let visible = popover.isShown
        let app = previous
        previous = nil
        popover.performClose(nil)
        if restore && visible { app?.activate() }
    }

    func popoverDidClose(_ notification: Notification) {
        guard !popover.isShown else { return }
        discardAnchor()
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
        submenu("Time Pocket", [(L10n.openSettings,#selector(openSettings),","), (L10n.checkForUpdatesMenu,#selector(checkForUpdates),""), (L10n.quit,#selector(NSApplication.terminate(_:)),"q")])
        submenu(L10n.file,[(L10n.history,#selector(openRecords),"1"),(L10n.close,#selector(NSWindow.performClose(_:)),"w")])
        submenu(L10n.edit,[(L10n.undo,Selector(("undo:")),"z"),(L10n.redo,Selector(("redo:")),"Z"),
                      (L10n.cut,#selector(NSText.cut(_:)),"x"),(L10n.copy,#selector(NSText.copy(_:)),"c"),
                      (L10n.paste,#selector(NSText.paste(_:)),"v"),(L10n.selectAll,#selector(NSText.selectAll(_:)),"a")])
        NSApp.mainMenu = bar
    }
    @objc private func openSettings() { settings(project:nil) }
    @objc private func checkForUpdates() {
        settingsNav.showGeneral()
        settings(project: nil)
        updater.checkForUpdates(userInitiated: true)
    }
    @objc private func openRecords() { records(edit:nil) }
    private func settings(project:UUID?) {
        if let project {
            settingsNav.showProject(project)
        }
        let width: CGFloat
        if #available(macOS 26, *) { width = 770 } else { width = 580 }
        present("settings",title:L10n.settings,size:NSSize(width:width,height:540), refresh:false,
                content:PreferencesView(store:store,navigation:settingsNav,updater:updater))
    }
    private func records(edit:UUID?) {
        present("history",title:L10n.historyWindow,size:NSSize(width:1130,height:740),refresh:edit != nil,
                content:HistoryView(store:store,edit:edit))
    }
    private func presentAdjustment(project: UUID?) {
        closePanel(restore: false)
        NSApp.activate(ignoringOtherApps: true)
        let size = NSSize(width: 450, height: 450)
        let window = windows["adjust"] ?? NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = L10n.adjustTime
        window.isReleasedWhenClosed = false
        let sheet = TimeAdjustmentSheet(store: store, initialProject: project, initialDate: nil) { [weak window] in
            window?.close()
        }
        window.contentViewController = NSHostingController(rootView: LanguageRoot(store: store, content: sheet))
        window.setContentSize(size)
        if windows["adjust"] == nil {
            window.center()
        }
        windows["adjust"] = window
        window.makeKeyAndOrderFront(nil)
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
        if #available(macOS 26, *) {
            window.styleMask.insert(.fullSizeContentView)
            window.toolbarStyle = .unified
        }
        window.title = title
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView:LanguageRoot(store:store,content:content))
        window.contentMinSize = key == "history" ? NSSize(width: 790, height: 500) : NSSize(width:size.width-65,height:430)
        if windows[key] == nil {
            window.setContentSize(size)
            window.center()
            // Start with room for both columns, even after using the old compact list.
            window.setFrameAutosaveName(key == "history" ? "TimePocket-dashboard" : "TimePocket-" + key)
        }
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
        updateTimer?.invalidate()
        keys.clear()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
    }
}
