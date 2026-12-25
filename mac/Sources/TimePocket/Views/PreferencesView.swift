import SwiftUI
import ServiceManagement
import UniformTypeIdentifiers

@MainActor
final class SettingsNavigation: ObservableObject {
    @Published var tab: Int
    @Published var editingProjectID: UUID?

    init(tab: Int = 0, editingProjectID: UUID? = nil) {
        self.tab = tab
        self.editingProjectID = editingProjectID
    }

    func showGeneral() {
        tab = 0
    }

    func showProject(_ id: UUID) {
        tab = 1
        editingProjectID = id
    }

    func showShortcuts() {
        tab = 2
    }
}

struct PreferencesView: View {
    @ObservedObject var store: FocusStore
    @ObservedObject var navigation: SettingsNavigation
    private let updater: AppUpdater?
    @State private var editing: Project?
    @State private var name = ""
    @State private var pickedColor: ProjectColor?
    @State private var goalHoursText = ""
    @State private var goalMinutesText = ""
    @State private var problem: String?
    @State private var imported: Ledger?
    @State private var backupDone = false
    @State private var login = SMAppService.mainApp.status
    @Environment(\.controlActiveState) private var activity

    init(store: FocusStore, navigation: SettingsNavigation, updater: AppUpdater? = nil) {
        self.store = store
        self.navigation = navigation
        self.updater = updater
        let p = navigation.editingProjectID.flatMap { id in store.ledger.projects.first { $0.id == id } }
        _editing = State(initialValue: p)
        _name = State(initialValue: p?.name ?? "")
        _pickedColor = State(initialValue: p.flatMap { store.ledger.projectColor(for: $0.id) })
        let goal = p?.weeklyGoalMinutes
        _goalHoursText = State(initialValue: goal.map { $0 >= 60 ? String($0 / 60) : "" } ?? "")
        _goalMinutesText = State(initialValue: goal.map { $0 % 60 > 0 ? String($0 % 60) : "" } ?? "")
    }
    @ViewBuilder private var sections: some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            TabView(selection: $navigation.tab) {
                Tab(L10n.general, systemImage: "gearshape", value: 0) { general }
                Tab(L10n.pomodoro, systemImage: "timer", value: 4) { pomodoro }
                Tab(L10n.projects, systemImage: "folder", value: 1) { projects }
                Tab(L10n.shortcuts, systemImage: "keyboard", value: 2) { shortcuts }
                Tab(L10n.data, systemImage: "externaldrive", value: 3) { files }
            }
            .tabViewStyle(.sidebarAdaptable)
            .toggleStyle(.switch)
        } else {
            standardTabs
        }
        #else
        standardTabs
        #endif
    }

    private var standardTabs: some View {
        TabView(selection: $navigation.tab) {
            general.tabItem { Label(L10n.general,systemImage:"gearshape") }.tag(0)
            pomodoro.tabItem { Label(L10n.pomodoro,systemImage:"timer") }.tag(4)
            projects.tabItem { Label(L10n.projects,systemImage:"folder") }.tag(1)
            shortcuts.tabItem { Label(L10n.shortcuts,systemImage:"keyboard") }.tag(2)
            files.tabItem { Label(L10n.data,systemImage:"externaldrive") }.tag(3)
        }.padding(16)
    }

    var body: some View {
        sections
        .frame(minWidth:500,idealWidth:580,minHeight:420,idealHeight:520)
        .onAppear { applyRequestedProject(navigation.editingProjectID) }
        .onChange(of: navigation.editingProjectID) { _, id in applyRequestedProject(id) }
        .onChange(of:activity) { _,_ in login = SMAppService.mainApp.status }
        .alert(L10n.settingsFailure,isPresented: Binding(get:{ problem != nil },set:{ if !$0 { problem=nil } })) {
            Button(L10n.ok) {}
        } message: { Text(problem ?? "") }
        .alert(L10n.backupSuccess,isPresented:$backupDone) { Button(L10n.ok) {} }
        .alert(L10n.restoreConfirm,isPresented:Binding(get:{ imported != nil },set:{ if !$0 { imported = nil } }),presenting:imported) { data in
            Button(L10n.cancel,role:.cancel) {}
            Button(L10n.replace,role:.destructive) {
                attempt {
                    guard !store.ledger.timerInUse else { throw Problem(L10n.finishFirst) }
                    try store.commit(data)
                    clearProjectForm()
                }
            }
        } message: { data in
            Text(store.language.backupSummary(old: store.ledger, new: data))
        }
    }
    private func attempt(_ action: () throws -> Void) {
        do { try action() } catch { problem = error.localizedDescription }
    }

    private func applyRequestedProject(_ id: UUID?) {
        guard let id else { return }
        if let p = store.ledger.projects.first(where: { $0.id == id }) {
            beginEditing(p)
        }
        Task { @MainActor in
            if navigation.editingProjectID == id {
                navigation.editingProjectID = nil
            }
        }
    }

    private func beginEditing(_ project: Project) {
        editing = project
        name = project.name
        pickedColor = store.ledger.projectColor(for: project.id)
        if let goal = project.weeklyGoalMinutes {
            goalHoursText = goal >= 60 ? String(goal / 60) : ""
            goalMinutesText = goal % 60 > 0 ? String(goal % 60) : ""
        } else {
            goalHoursText = ""
            goalMinutesText = ""
        }
    }

    private func clearProjectForm() {
        editing = nil
        name = ""
        pickedColor = nil
        goalHoursText = ""
        goalMinutesText = ""
    }

    private var general: some View {
        Form {
            Section {
                Picker(L10n.language, selection:$store.language) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(verbatim:language.displayName).tag(language)
                    }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("preferences.language")
            }
            if let updater {
                SoftwareUpdateSection(updater: updater, language: store.language, recoveryActive: store.recovery != nil)
            } else {
                Section {
                    LabeledContent("Time Pocket for Mac", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.5.0")
                }
            }
            Section(L10n.menuBar) {
                Toggle(L10n.iconOnly, isOn:$store.iconOnly)
                Picker(L10n.timeDisplay, selection:$store.menuBarTimeMode) {
                    ForEach(MenuBarTimeMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }.pickerStyle(.menu).disabled(store.iconOnly)
                    .id(store.language)
                    .accessibilityIdentifier("preferences.menuBarTimeMode")
                Toggle(L10n.showName,isOn:Binding(get:{ store.ledger.showName }, set:{ flag in
                    attempt { try store.change { $0.showName = flag } }
                })).disabled(store.iconOnly)
                if store.ledger.showName && !store.iconOnly { Text(L10n.nameHint).font(.callout).foregroundStyle(.secondary) }
                Text(L10n.iconOnlyHint).font(.callout).foregroundStyle(.secondary)
            }
            Section {
                Toggle(L10n.atLogin,isOn: Binding(get:{ login == .enabled || login == .requiresApproval },set:{ enabled in
                    attempt {
                        if enabled { try SMAppService.mainApp.register() }
                        else { try SMAppService.mainApp.unregister() }
                    }
                    login = SMAppService.mainApp.status
                }))
                if login == .requiresApproval {
                    Button(L10n.loginHelp) { SMAppService.openSystemSettingsLoginItems() }
                }
            }
            Section(L10n.focus) {
                Toggle(L10n.parallelTimers, isOn: Binding(get: { store.parallel }, set: { value in
                    attempt { try store.change { $0.parallelEnabled = value } }
                })).disabled(store.ledger.timers.count > 1)
                Text(store.ledger.timers.count > 1 ? L10n.parallelBusy : (store.parallel ? L10n.parallelHint : L10n.exclusiveHint))
                    .font(.callout).foregroundStyle(.secondary)
                Picker(L10n.idleReminder, selection: $store.idleThreshold) {
                    ForEach(IdleThreshold.allCases) { option in
                        Text(option.label(in: store.language)).tag(option)
                    }
                }
                .pickerStyle(.menu)
                .id(store.language)
                .accessibilityIdentifier("preferences.idleThreshold")
                if store.idleThreshold != .off {
                    Text(L10n.idleReminderHint).font(.callout).foregroundStyle(.secondary)
                }
                LabeledContent(L10n.sleep,value:L10n.autoPause)
                LabeledContent(L10n.lock,value:L10n.keepTiming)
                if !store.parallel { LabeledContent(L10n.undoSwitch,value:L10n.withinTen) }
            }
            Section {
                Button(L10n.quit) { NSApp.terminate(nil) }
            } footer: { Text(L10n.quitHint) }
        }.formStyle(.grouped)
    }

    private var pomodoro: some View {
        let busy = store.ledger.plan.enabled && store.ledger.timerInUse
        return Form {
            Section {
                durationRow(L10n.focus, \.focusMinutes, 1...120)
                durationRow(L10n.shortBreak, \.shortMinutes, 1...60)
                durationRow(L10n.longBreak, \.longMinutes, 1...90)
                durationRow(L10n.longEvery, \.rounds, 2...8, unit:L10n.roundUnit)
            } header: { Text(L10n.pomodoro) } footer: {
                Text(busy ? L10n.adjustLater : L10n.pomoHint)
            }.disabled(busy)
            Section {
                Toggle(L10n.sound, isOn:Binding(get:{ store.ledger.plan.sound },set:{ flag in
                    attempt { try store.change { $0.plan.sound = flag } }
                }))
            }
        }.formStyle(.grouped)
    }

    private func durationRow(_ label: String, _ key: WritableKeyPath<Pomodoro, Int>,
                             _ range: ClosedRange<Int>, unit: String = L10n.minuteUnit) -> some View {
        let value = Binding<Int>(get:{ store.ledger.plan[keyPath:key] }, set:{ n in
            let n = max(range.lowerBound, min(n, range.upperBound))
            guard n != store.ledger.plan[keyPath:key] else { return }
            attempt {
                try store.change {
                    guard !$0.plan.enabled || !$0.timerInUse else { throw Problem(L10n.adjustLater) }
                    $0.plan[keyPath:key] = n
                }
            }
        })
        return HStack {
            Text(label)
            Spacer()
            TextField(label, value:value, format:.number.grouping(.never))
                .labelsHidden().multilineTextAlignment(.trailing).monospacedDigit()
                .textFieldStyle(.roundedBorder).frame(width:52).accessibilityLabel(label)
            Text(unit).foregroundStyle(.secondary).frame(width:48,alignment:.leading)
            Stepper(label, value:value, in:range).labelsHidden().accessibilityLabel(label)
                .accessibilityValue(String(value.wrappedValue) + " " + unit)
        }
    }

    private var colorBinding: Binding<ProjectColor> {
        Binding(
            get: {
                if let pickedColor { return pickedColor }
                if let editing {
                    return store.ledger.projectColor(for: editing.id) ?? .orange
                }
                return ProjectColor.nextAuto(for: store.ledger.visible)
            },
            set: { newColor in
                pickedColor = newColor
            }
        )
    }

    private var projects: some View {
        Form {
            Section(editing == nil ? L10n.newProject : L10n.editProject) {
                HStack {
                    TextField(L10n.name,text:$name).textFieldStyle(.roundedBorder).onSubmit(saveName)
                    if editing != nil { Button(L10n.cancel, action: clearProjectForm) }
                    Button(editing == nil ? L10n.add : L10n.save,action:saveName)
                        .pocketAction(prominent: true).disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                LabeledContent(L10n.projectColor) {
                    ProjectColorPicker(selection: colorBinding, language: store.language)
                }
                LabeledContent(L10n.weeklyTarget) {
                    HStack(spacing: 8) {
                        HStack(spacing: 4) {
                            TextField("0", text: $goalHoursText)
                                .labelsHidden()
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.trailing)
                                .monospacedDigit()
                                .frame(width: 48)
                                .onSubmit(saveName)
                                .accessibilityLabel(L10n.hours)
                            Text(store.language.choose("h", "시간"))
                                .foregroundStyle(.secondary)
                        }
                        HStack(spacing: 4) {
                            TextField("0", text: $goalMinutesText)
                                .labelsHidden()
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.trailing)
                                .monospacedDigit()
                                .frame(width: 44)
                                .onSubmit(saveName)
                                .accessibilityLabel(L10n.minutes)
                            Text(store.language.choose("m", "분"))
                                .foregroundStyle(.secondary)
                        }
                        if !goalHoursText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                           !goalMinutesText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Button {
                                goalHoursText = ""
                                goalMinutesText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .accessibilityLabel(L10n.clearWeeklyTarget)
                            .help(L10n.clearWeeklyTarget)
                        }
                    }
                }
                if let editing { keyRow(editing.name,editing.id.uuidString) }
            }
            Section(L10n.order) {
                if store.ledger.visible.isEmpty { Text(L10n.projectHint).foregroundStyle(.secondary) }
                ForEach(store.ledger.visible) { p in
                    HStack(spacing:10) {
                        Circle()
                            .fill(store.ledger.tintColor(for: p.id))
                            .frame(width: 9, height: 9)
                            .accessibilityHidden(true)
                        Text(p.name).lineLimit(1).fontWeight(editing?.id == p.id ? .semibold : .regular).help(p.name)
                        if let goal = p.weeklyGoalMinutes {
                            Text(L10n.weeklyTargetBadge(goal, language: store.language))
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.primary.opacity(0.06), in: Capsule())
                        }
                        Spacer()
                        Button { move(p, -1) } label: { Image(systemName:"chevron.up") }.disabled(p.id == store.ledger.visible.first?.id).accessibilityLabel(L10n.up).help(L10n.up)
                        Button { move(p, 1) } label: { Image(systemName:"chevron.down") }.disabled(p.id == store.ledger.visible.last?.id).accessibilityLabel(L10n.down).help(L10n.down)
                        Button(L10n.edit) { beginEditing(p) }
                        Button(L10n.archive) { archive(p) }.disabled(store.ledger.timer(for: p.id) != nil)
                    }.buttonStyle(.borderless)
                }
            }
            if store.ledger.projects.contains(where:\.archived) {
                Section(L10n.archived) {
                    ForEach(store.ledger.projects.filter(\.archived)) { p in
                        HStack(spacing: 10) {
                            Circle()
                                .fill(store.ledger.tintColor(for: p.id))
                                .frame(width: 9, height: 9)
                                .accessibilityHidden(true)
                            Text(p.name).lineLimit(1)
                            Spacer()
                            Button(L10n.restore) { archive(p) }
                        }
                    }
                }
            }
        }.formStyle(.grouped)
    }

    private func saveName() {
        let color = editing == nil
            ? (pickedColor ?? ProjectColor.nextAuto(for: store.ledger.visible))
            : (pickedColor ?? editing.flatMap { store.ledger.projectColor(for: $0.id) })
        attempt {
            let weeklyGoal: Int?
            switch Project.parseWeeklyGoal(hoursText: goalHoursText, minutesText: goalMinutesText) {
            case .empty:
                weeklyGoal = nil
            case .valid(let minutes):
                weeklyGoal = minutes
            case .invalid:
                throw Problem(L10n.invalidWeeklyGoalInput)
            case .exceedsLimit:
                throw Problem(L10n.invalidWeeklyGoal)
            }
            try store.change {
                _ = try $0.saveProject(name, id: editing?.id, color: color, weeklyGoalMinutes: .some(weeklyGoal))
            }
            clearProjectForm()
        }
    }
    private func archive(_ p: Project) {
        attempt {
            try store.change { try $0.archive(p.id) }
            if editing?.id == p.id { clearProjectForm() }
        }
    }
    private func move(_ p: Project, _ delta: Int) {
        guard let i = store.ledger.visible.firstIndex(of:p) else { return }
        attempt { try store.change { $0.reorder(IndexSet(integer:i),to:i+(delta < 0 ? -1:2)) } }
    }
    private var shortcuts: some View {
        Form {
            Section {
                keyRow(L10n.togglePanel,"panel")
                keyRow(L10n.toggleTimer,"pause")
                keyRow(L10n.finish,"end")
            } header: { Text(L10n.globalKeys) } footer: {
                Text(L10n.shortcutHelp)
            }
            Section(L10n.switchKeys) {
                ForEach(store.ledger.visible) { p in keyRow(p.name,p.id.uuidString) }
                if store.ledger.visible.isEmpty { Text(L10n.noProjects).foregroundStyle(.secondary) }
            }
        }.formStyle(.grouped)
    }
    private func keyRow(_ label: String, _ id: String) -> some View {
        HStack {
            Text(label).lineLimit(1).help(label)
            Spacer()
            ShortcutField(value:store.ledger.shortcuts[id]) { key in
                attempt {
                    guard !store.ledger.shortcuts.contains(where: { $0.key != id && $0.value.flags == key.flags && $0.value.code == key.code }) else {
                        throw Problem(L10n.keyInUse)
                    }
                    try store.change { $0.shortcuts[id] = key }
                }
            }.frame(width:125,height:26)
            if store.ledger.shortcuts[id] != nil {
                Button { attempt { try store.change { $0.shortcuts[id] = nil } } } label: { Image(systemName:"xmark.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel(L10n.clearShortcut).help(L10n.clearShortcut)
            }
        }
    }
    private var files: some View {
        Form {
            Section(L10n.localData) {
                LabeledContent(L10n.projects,value:store.language.choose(String(store.ledger.projects.count), "\(store.ledger.projects.count)개"))
                LabeledContent(L10n.completed,value:store.language.choose(String(store.ledger.history.count), "\(store.ledger.history.count)건"))
                LabeledContent(L10n.manualAdjustments,value:store.language.choose(String(store.ledger.adjustments.count), "\(store.ledger.adjustments.count)건"))
                Text(L10n.noSync).foregroundStyle(.secondary)
            }
            if let backupDirectory = store.autoBackupDirectory {
                Section {
                    LabeledContent(L10n.autoBackupSaved) {
                        Text(L10n.autoBackupStatusText(store.autoBackupStatus, language: store.language))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Button(L10n.showInFinder) {
                        openAutoBackupFolder(backupDirectory)
                    }
                } header: {
                    Text(L10n.autoBackups)
                } footer: {
                    Text(L10n.autoBackupHint)
                }
            }
            Section {
                Button(L10n.exportBackup,action:export)
                Button(L10n.restoreBackup,action:restore)
                    .disabled(store.ledger.timerInUse)
            } header: { Text(L10n.manualBackup) } footer: {
                Text(store.ledger.timerInUse ? L10n.backupRunningHint : L10n.backupHint)
            }
        }
        .formStyle(.grouped)
        .onAppear { store.refreshAutoBackupStatus() }
    }
    private func openAutoBackupFolder(_ directory: URL) {
        attempt {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            NSWorkspace.shared.open(directory)
        }
    }
    private func export() {
        let p = NSSavePanel()
        p.nameFieldStringValue = "TimePocket-Mac-\(Date.now.ISO8601Format().prefix(10)).json"
        p.allowedContentTypes = [.json]
        if p.runModal() == .OK, let url = p.url {
            attempt { try Backup.exportSnapshot(store.ledger).write(to:url,options:.atomic); backupDone = true }
        }
    }
    private func restore() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.json]
        p.allowsMultipleSelection = false
        if p.runModal() == .OK, let url = p.url { attempt { imported = try Backup.parse(Data(contentsOf:url)) } }
    }
}

private struct SoftwareUpdateSection: View {
    @ObservedObject var updater: AppUpdater
    let language: AppLanguage
    let recoveryActive: Bool

    var body: some View {
        let _ = language
        Section {
            LabeledContent("Time Pocket for Mac", value: updater.currentVersion.description)
            Toggle(L10n.autoCheckUpdates, isOn: $updater.autoCheckEnabled)
            statusRow
        } header: {
            Text(L10n.softwareUpdate)
        } footer: {
            Text(L10n.updateHint)
        }
    }

    @ViewBuilder private var statusRow: some View {
        switch updater.state {
        case .idle:
            HStack {
                Spacer()
                Button(L10n.checkForUpdates) { updater.checkForUpdates(userInitiated: true) }
                    .pocketAction()
            }
        case .checking:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(L10n.checkingUpdates).foregroundStyle(.secondary)
                Spacer()
                Button(L10n.cancel) { updater.cancel() }
                    .buttonStyle(.borderless)
            }
        case .upToDate:
            HStack {
                Label(L10n.upToDate, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.secondary)
                Spacer()
                Button(L10n.checkForUpdates) { updater.checkForUpdates(userInitiated: true) }
                    .pocketAction()
            }
        case .available(let release):
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down.circle.fill").foregroundStyle(.orange)
                    Text(L10n.updateAvailableDetail(release.version.description))
                        .fontWeight(.medium)
                    Spacer()
                }
                HStack(spacing: 10) {
                    Link(L10n.releaseNotes, destination: release.releaseURL)
                        .font(.callout)
                    Spacer()
                    Button(L10n.installAndRestart) {
                        updater.installAvailableUpdate(recoveryActive: recoveryActive)
                    }
                    .pocketAction(prominent: true)
                    .disabled(recoveryActive)
                }
            }
            .padding(.vertical, 2)
        case .downloading(_, let progress):
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(L10n.downloadingUpdate(Int(round(progress * 100))))
                        .monospacedDigit()
                    Spacer()
                    Button(L10n.cancel) { updater.cancel() }
                        .buttonStyle(.borderless)
                }
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                    .tint(.orange)
            }
            .padding(.vertical, 2)
        case .verifying:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(L10n.verifyingUpdate).foregroundStyle(.secondary)
            }
        case .installing:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(L10n.installingUpdate).foregroundStyle(.secondary)
            }
        case .manualInstall(let release, _):
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.manualInstallHint)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Link(L10n.releaseNotes, destination: release.releaseURL)
                        .font(.callout)
                    Spacer()
                    Button(L10n.openVerifiedDMG) {
                        updater.installAvailableUpdate(recoveryActive: recoveryActive)
                    }
                    .pocketAction(prominent: true)
                }
            }
            .padding(.vertical, 2)
        case .failed(let error, let release):
            VStack(alignment: .leading, spacing: 8) {
                Text(error.message(in: language))
                    .font(.callout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    if let release {
                        Link(L10n.releaseNotes, destination: release.releaseURL)
                            .font(.callout)
                    }
                    Spacer()
                    if release != nil {
                        Button(L10n.checkForUpdates) { updater.checkForUpdates(userInitiated: true) }
                            .pocketAction()
                        Button(L10n.tryAgain) {
                            updater.installAvailableUpdate(recoveryActive: recoveryActive)
                        }
                        .pocketAction(prominent: true)
                        .disabled(recoveryActive)
                    } else {
                        Button(L10n.tryAgain) { updater.checkForUpdates(userInitiated: true) }
                            .pocketAction()
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }
}
