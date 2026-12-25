import AppKit
import CoreGraphics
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
enum WindowHost {
    @discardableResult
    static func detach(from window: NSWindow, autosaveName: String = "") -> NSRect {
        let frame = window.frame
        if !autosaveName.isEmpty {
            window.saveFrame(usingName: autosaveName)
            window.setFrameAutosaveName("")
        }
        window.contentViewController = nil
        window.contentView = NSView()
        window.toolbar = nil
        window.setFrame(frame, display: false)
        return frame
    }

    static func attach(
        _ controller: NSViewController,
        to window: NSWindow,
        frame: NSRect,
        minSize: NSSize,
        autosaveName: String = ""
    ) {
        if !autosaveName.isEmpty {
            window.setFrameAutosaveName("")
        }
        window.contentViewController = controller
        window.contentMinSize = minSize
        window.layoutIfNeeded()
        if !autosaveName.isEmpty {
            window.setFrameAutosaveName(autosaveName)
        }
        window.setFrame(frame, display: true)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    private var store: FocusStore!
    private let updater = AppUpdater()
    private let pomodoroNotifier = PomodoroNotifier()
    private let settingsNav = SettingsNavigation()
    private let historyState = HistoryViewState()
    private var item: NSStatusItem!
    private let popover = NSPopover()
    private var anchorWindow: NSPanel?
    private let keys = HotKeys()
    private var clock: Timer?
    private var updateTimer: Timer?
    private var windows: [String:NSWindow] = [:]
    private var savedFrames: [String:NSRect] = [:]
    private var autosaveNames: [String:String] = [:]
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
            let backupDirectory = isDemo ? nil : directory.appendingPathComponent("Backups", isDirectory: true)
            store = try FocusStore(db, autoBackupDirectory: backupDirectory)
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
        store.playBreakChime = {
            (NSSound(named: NSSound.Name("Hero")) ?? NSSound(named: NSSound.Name("Ping")) ?? NSSound(named: NSSound.Name("Glass")))?.play()
        }
        pomodoroNotifier.onStartFocus = { [weak self] projectID in
            self?.store.perform { try self?.store.select(projectID) }
        }
        pomodoroNotifier.onAbsorbBreak = { [weak self] projectID in
            guard let self else { return }
            self.store.perform {
                if self.store.ledger.timer(for: projectID)?.rest != nil {
                    try self.store.absorbBreakIntoFocus(for: projectID, at: Date())
                } else if self.store.ledger.timer(for: projectID)?.session != nil {
                    try self.store.extendPomodoro(for: projectID, by: 300)
                }
            }
        }
        store.requestNotifications = { [weak self] in
            guard let self, !self.isDemo else { return }
            self.pomodoroNotifier.prepareAndRequestAuthorization(language: self.store.language)
        }
        store.onPomodoroEvents = { [weak self] events in
            guard let self, !self.isDemo else { return }
            self.pomodoroNotifier.deliver(events, ledger: self.store.ledger, language: self.store.language)
        }
        if !isDemo && store.ledger.plan.enabled {
            pomodoroNotifier.prepareAndRequestAuthorization(language: store.language)
        }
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
        store.openShortcuts = { [weak self] in self?.openShortcuts() }
        store.records = { [weak self] id in self?.records(edit:id) }
        store.adjust = { [weak self] id in self?.presentAdjustment(project: id) }
        store.updateKeys = { [weak self] value in try self?.keys.apply(value) }
        if !isDemo {
            store.idleSeconds = {
                CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .null)
            }
        }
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

    @objc private func tick() {
        let now = Date()
        guard store.needsTick(at: now) else { return }
        store.tick(at: now)
    }
    @objc private func checkUpdatesIfDue() { if !isDemo { updater.checkIfDue() } }
    @objc private func sleeping() { store.perform { try store.suspend(.sleep) } }
    @objc private func wake() {
        let pausedBySleep = store.ledger.timers.contains { $0.session?.pause == .sleep }
        if store.ledger.current?.running == true && store.recovery == nil { store.requireReview() }
        store.tick()
        if pausedBySleep && store.recovery == nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.showPanel() }
        }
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
        store.syncClock()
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
        popover.contentViewController = nil
        discardAnchor()
        previous = nil
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              let key = windows.first(where: { $0.value === window })?.key else { return }
        let autosave = autosaveNames[key] ?? ""
        savedFrames[key] = WindowHost.detach(from: window, autosaveName: autosave)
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
    private func openShortcuts() {
        settingsNav.showShortcuts()
        settings(project: nil)
    }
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
        present("settings", title: L10n.settings, size: NSSize(width: width, height: 540),
                minSize: NSSize(width: width - 65, height: 430),
                autosaveName: "TimePocket-settings") {
            PreferencesView(store: self.store, navigation: self.settingsNav, updater: self.updater)
        }
    }
    private func records(edit:UUID?) {
        store.syncClock()
        if let edit {
            historyState.pendingEditID = edit
        }
        present("history", title: L10n.historyWindow, size: NSSize(width: 1130, height: 740),
                minSize: NSSize(width: 790, height: 500),
                autosaveName: "TimePocket-dashboard") {
            HistoryView(store: self.store, state: self.historyState)
        }
    }
    private func presentAdjustment(project: UUID?) {
        closePanel(restore: false)
        store.syncClock()
        NSApp.activate(ignoringOtherApps: true)
        let size = NSSize(width: 450, height: 450)
        let isNew = windows["adjust"] == nil
        let window = windows["adjust"] ?? NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = L10n.adjustTime
        window.isReleasedWhenClosed = false
        window.delegate = self
        let previousOrigin = isNew ? nil : (savedFrames["adjust"]?.origin ?? window.frame.origin)
        let sheet = TimeAdjustmentSheet(store: store, initialProject: project, initialDate: nil) { [weak window] in
            window?.close()
        }
        window.contentViewController = NSHostingController(rootView: LanguageRoot(store: store, content: sheet))
        window.setContentSize(size)
        if let previousOrigin {
            window.setFrameOrigin(previousOrigin)
        } else {
            window.center()
        }
        windows["adjust"] = window
        window.makeKeyAndOrderFront(nil)
    }
    private func present<Content:View>(_ key: String, title: String, size: NSSize, minSize: NSSize,
                                       autosaveName: String, content: () -> Content) {
        closePanel(restore:false)
        NSApp.activate(ignoringOtherApps:true)
        if let window = windows[key], window.isVisible, window.contentViewController != nil {
            window.makeKeyAndOrderFront(nil)
            return
        }
        let isNew = windows[key] == nil
        let window = windows[key] ?? NSWindow(contentRect:NSRect(origin:.zero,size:size),
            styleMask:[.titled,.closable,.resizable,.miniaturizable],backing:.buffered,defer:false)
        if #available(macOS 26, *) {
            window.styleMask.insert(.fullSizeContentView)
            window.toolbarStyle = .unified
        }
        window.title = title
        window.isReleasedWhenClosed = false
        window.delegate = self
        autosaveNames[key] = autosaveName
        let host = NSHostingController(rootView: LanguageRoot(store: store, content: content()))
        if isNew {
            window.contentViewController = host
            window.contentMinSize = minSize
            window.setContentSize(size)
            window.center()
            // Start with room for both columns, even after using the old compact list.
            window.setFrameAutosaveName(autosaveName)
            savedFrames[key] = window.frame
        } else {
            let targetFrame = savedFrames[key] ?? window.frame
            WindowHost.attach(host, to: window, frame: targetFrame, minSize: minSize, autosaveName: autosaveName)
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
