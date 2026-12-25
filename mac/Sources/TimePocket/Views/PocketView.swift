import ServiceManagement
import SwiftUI

struct PocketView: View {
    @ObservedObject var store: FocusStore
    var updater: AppUpdater? = nil
    @State private var adding = false
    @State private var title = ""
    @State private var selected: UUID?
    @GestureState private var dragging: UUID?
    @State private var destination: Int?
    @State private var problem: String?
    @State private var loginStatus = SMAppService.mainApp.status
    @Environment(\.controlActiveState) private var activity
    @FocusState private var field: Bool
    @FocusState private var keyboard: Bool
    private var items: [Project] { store.ledger.visible }
    private var showingFirstSessionTip: Bool {
        store.shouldShowFirstSessionTip(loginEnabled: FirstSessionOnboarding.isLoginConfigured(loginStatus))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if let updater {
                UpdateBannerView(updater: updater, language: store.language, recoveryActive: store.recovery != nil)
            }
            if let warning = store.message ?? problem {
                HStack {
                    Text(warning).font(.callout).fixedSize(horizontal:false,vertical:true)
                    Spacer()
                    Button(L10n.close) { store.message = nil; problem = nil }
                }.padding(.bottom,10)
            }
            if let recovery = store.recovery {
                RecoveryView(store:store, end:recovery)
            } else {
                if store.hasSleepPausedTimers {
                    SleepPausedBannerView(store: store)
                }
                if let notice = store.idleNotice {
                    IdleNoticeView(store: store, notice: notice)
                }
                FocusControls(store: store)
                if let undo = store.pending {
                    let left = max(1,Int(ceil(10 - store.now.timeIntervalSince(undo.date))))
                    let source = undo.finishedCount > 1
                        ? L10n.timerCount(undo.finishedCount)
                        : store.ledger.name(undo.before.project)
                    Button {
                        store.perform { try store.undo() }
                    } label: {
                        HStack {
                            Image(systemName:"arrow.uturn.backward")
                            Text(source + " → " + store.ledger.name(store.ledger.current?.project))
                                .lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text(L10n.undo(left)).monospacedDigit().fixedSize()
                        }.font(.callout).padding(8).contentShape(Rectangle())
                    }.panelAction()
                    .padding(.bottom,8)
                } else if let id = store.justSaved {
                    HStack(spacing: 8) {
                        Label(L10n.saved,systemImage:"checkmark.circle").foregroundStyle(.secondary)
                        Spacer()
                        if store.justSavedIsShort {
                            Button(L10n.discard, role: .destructive) {
                                store.perform { try store.discardJustSaved() }
                            }
                            .accessibilityIdentifier("session.discardJustSaved")
                        }
                        Button(L10n.editRecord) { store.records(id) }
                    }.font(.callout).padding(.bottom,8)
                }
                Divider()
                HStack {
                    Text(L10n.projects).font(.headline)
                    Spacer()
                    if !adding && !items.isEmpty {
                        Button { begin() } label: { Label(L10n.addProject, systemImage: "plus") }
                            .labelStyle(.iconOnly).buttonBorderShape(.circle).panelAction()
                            .keyboardShortcut("n").help(L10n.addProject)
                            .accessibilityIdentifier("project.add")
                    }
                }.frame(minHeight:38)
                if adding { creation }
                if items.isEmpty && !adding {
                    Button { begin() } label: {
                        Label(L10n.newProject,systemImage:"plus").fontWeight(.medium)
                            .frame(maxWidth: .infinity)
                    }.controlSize(.large).panelAction(prominent: true).keyboardShortcut("n")
                }
                if !items.isEmpty { projectList }
                Divider().padding(.top,6)
                Button {
                    chooseProject(nil)
                } label: {
                    HStack {
                        Text(store.ledger.timer(for: nil) != nil ? L10n.unassigned : L10n.withoutProject)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        if let n = store.today.byProject[nil] { Text(Clock.brief(n)).monospacedDigit() }
                    }.font(.callout).foregroundStyle(.secondary).padding(.horizontal, 6).frame(maxWidth:.infinity,minHeight:34).contentShape(Rectangle())
                }.buttonStyle(.plain)
                .contextMenu {
                    if store.parallel && store.ledger.timers.contains(where: { $0.project != nil }) {
                        Button(L10n.switchToProjectMenu, systemImage: "arrow.triangle.2.circlepath") {
                            store.perform { try store.switchTo(nil) }
                        }.disabled(store.recovery != nil)
                    }
                    Button(L10n.adjustTimeMenu, systemImage: "clock.badge.plus") { store.adjust(nil) }
                        .disabled(store.recovery != nil)
                }
                if showingFirstSessionTip {
                    FirstSessionTipCard(store: store, loginStatus: $loginStatus)
                }
            }
        }
        .padding(.horizontal,16).padding(.top,12).padding(.bottom,7)
        .frame(width:348)
        .onAppear {
            syncLoginStatus()
            if !adding { keyboard = true }
        }
        .onChange(of: activity) { _, _ in syncLoginStatus() }
        .onExitCommand { if adding { cancel() } else { store.hide() } }
    }

    private func syncLoginStatus() {
        loginStatus = SMAppService.mainApp.status
        if !store.firstSessionTipDismissed,
           !store.ledger.history.isEmpty,
           FirstSessionOnboarding.isLoginConfigured(loginStatus),
           store.ledger.shortcuts["panel"] != nil {
            store.dismissFirstSessionTip()
        }
    }

    private var header: some View {
        HStack {
            Text("Time Pocket").font(.system(size: 15, weight: .semibold))
            Spacer()
            HStack(spacing: 0) {
                Button { store.records(nil) } label: {
                    Label(L10n.history, systemImage: "chart.bar.xaxis")
                        .frame(width: 34, height: 30).contentShape(Rectangle())
                }.help(L10n.viewHistory).accessibilityIdentifier("panel.history")
                Divider().frame(height: 14)
                Button { store.settings(nil) } label: {
                    Label(L10n.settings, systemImage: "gearshape")
                        .frame(width: 34, height: 30).contentShape(Rectangle())
                }.help(L10n.settings).keyboardShortcut(",").accessibilityIdentifier("panel.settings")
            }
            .labelStyle(.iconOnly).font(.system(size: 14, weight: .medium))
            .pocketNavigation()
        }.padding(.bottom, 5)
    }

    private var creation: some View {
        VStack(spacing:8) {
            TextField(L10n.projectName,text:$title).textFieldStyle(.roundedBorder).controlSize(.large)
                .onChange(of:title) { _,_ in problem = nil }
                .focused($field).onSubmit { add(true) }
            HStack {
                Button(L10n.cancel) { cancel() }.buttonStyle(.plain)
                Spacer()
                Button(L10n.addOnly) { add(false) }.panelAction()
                Button(L10n.addAndStart) { add(true) }.panelAction(prominent: true)
            }.pocketActionGroup()
        }.padding(.bottom,10)
    }

    private func begin() {
        adding = true
        DispatchQueue.main.async { field = true }
    }
    private func cancel() {
        adding = false; title = ""; problem = nil
        keyboard = true
    }
    private func add(_ start: Bool) {
        do { try store.select(nil, newName:title, start:start); cancel() }
        catch { problem = error.localizedDescription; field = true }
    }

    private var projectList: some View {
        let totals = store.today
        let limit = max(2, (store.ledger.timerInUse ? 5 : 7) - (adding ? 2 : 0) - (store.pending == nil ? 0 : 1) - (showingFirstSessionTip ? 2 : 0))
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing:0) {
                ForEach(Array(items.enumerated()),id:\.element.id) { index,p in
                    let timer = store.ledger.timer(for: p.id)
                    let canSwitch = store.parallel && timer == nil && store.ledger.timers.contains(where: { $0.project != p.id })
                    ProjectRow(p:p, tint:store.ledger.tintColor(for: p.id), timer:timer, now:store.now, seconds:totals.byProject[p.id] ?? 0,
                               selected:keyboard && selected == p.id, canSwitch: canSwitch,
                               choose: { chooseProject(p.id) },
                               switchTo: { store.perform { try store.switchTo(p.id) } })
                    .id(p.id)
                    .opacity(dragging == p.id ? 0.55 : 1)
                    .overlay {
                        if let source = items.firstIndex(where:{ $0.id == dragging }), destination == index, source != index {
                            Rectangle().fill(.orange).frame(height:2).offset(y:source < index ? 19 : -19)
                        }
                    }
                    .gesture(DragGesture(minimumDistance:5, coordinateSpace:.named("projectStack"))
                        .updating($dragging) { _,state,_ in state = p.id }
                        .onChanged { event in
                            guard let target = RowDrop.target(event.location,count:items.count) else {
                                destination = nil
                                return
                            }
                            if target != destination {
                                destination = target
                                proxy.scrollTo(items[target].id)
                            }
                        }
                        .onEnded { event in
                            defer { destination = nil }
                            guard let offset = RowDrop.offset(from:index,to:event.location,count:items.count) else { return }
                            store.perform {
                                try store.change { $0.reorder(IndexSet(integer:index), to: offset) }
                            }
                        }
                        .exclusively(before:TapGesture().onEnded { chooseProject(p.id) }))
                    .contextMenu {
                        if store.parallel && store.ledger.timers.contains(where: { $0.project != p.id }) {
                            Button(L10n.switchToProjectMenu, systemImage: "arrow.triangle.2.circlepath") {
                                store.perform { try store.switchTo(p.id) }
                            }.disabled(store.recovery != nil)
                            Divider()
                        }
                        Button(L10n.editNameColorKey, systemImage: "pencil") { store.settings(p.id) }
                        Button(L10n.adjustTimeMenu, systemImage: "clock.badge.plus") { store.adjust(p.id) }
                            .disabled(store.recovery != nil)
                        Button(L10n.moveUp, systemImage: "arrow.up") { move(p,-1) }.disabled(items.first?.id == p.id)
                        Button(L10n.moveDown, systemImage: "arrow.down") { move(p,1) }.disabled(items.last?.id == p.id)
                        Divider()
                        Button(L10n.archive, systemImage: "archivebox") { store.perform { try store.change { try $0.archive(p.id) } } }
                            .disabled(store.ledger.timer(for: p.id) != nil)
                    }
                }
                }.coordinateSpace(name:"projectStack")
            }
            .frame(height: CGFloat(min(items.count, limit))*40 + 2)
            .focusable().focused($keyboard).focusEffectDisabled()
            .onKeyPress(keys:[.upArrow,.downArrow,.return]) { key in
                guard !adding else { return .ignored }
                if key.key == .return {
                    guard let selected else { return .ignored }
                    store.perform { try store.select(selected) }
                } else {
                    let index = items.firstIndex { $0.id == selected }
                    let i = key.key == .downArrow ? min(items.count-1,(index ?? -1)+1) : max(0,(index ?? items.count)-1)
                    selected = items[i].id
                    proxy.scrollTo(items[i].id)
                }
                return .handled
            }
        }
    }
    private func chooseProject(_ id: UUID?) {
        let optionHeld = NSEvent.modifierFlags.contains(.option)
        store.perform {
            if optionHeld && store.parallel && store.ledger.timers.contains(where: { $0.project != id }) {
                try store.switchTo(id)
            } else {
                try store.select(id)
            }
        }
    }

    private func move(_ p: Project, _ delta: Int) {
        guard let i = items.firstIndex(of:p) else { return }
        store.perform { try store.change { $0.reorder(IndexSet(integer:i),to:i+(delta < 0 ? -1:2)) } }
    }
}

private struct ProjectRow: View {
    @Environment(\.locale) private var locale
    let p: Project
    let tint: Color
    let timer: ProjectTimer?
    let now: Date
    let seconds: TimeInterval
    let selected: Bool
    let canSwitch: Bool
    let choose: () -> Void
    let switchTo: () -> Void
    @State private var over = false
    var body: some View {
        let live = timer != nil
        let running = timer?.running == true
        let restReady = timer?.rest.map { now >= $0.end } ?? false
        let icon = timer?.rest != nil ? (restReady ? "checkmark.circle" : "cup.and.saucer") : (running ? "waveform" : "pause.circle")
        let state = timer?.rest.map { restReady ? L10n.ready : ($0.isLong ? L10n.longBreak : L10n.shortBreak) } ?? (running ? L10n.running : L10n.paused)
        HStack(spacing: 9) {
            Image(systemName: live ? icon : (over ? "line.3.horizontal" : "folder"))
                .font(.system(size: 14, weight: .medium))
                .frame(width: 17).foregroundStyle(live ? (running ? tint : Color.secondary) : (over ? Color.secondary : tint))
                .accessibilityHidden(true)
            Text(p.name).fontWeight(live ? .semibold : .regular).lineLimit(1)
            if live { Text(state).font(.caption).foregroundStyle(.secondary).fixedSize() }
            Spacer(minLength:0)
            if over && canSwitch {
                Button {
                    switchTo()
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .background(Color.primary.opacity(0.08), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(L10n.switchToProjectMenu)
                .accessibilityLabel(L10n.switchToProjectMenu)
                .accessibilityIdentifier("project.switch.\(p.id.uuidString)")
            }
            Text(Clock.brief(seconds,language:locale.language.languageCode?.identifier == "ko" ? .korean : .english)).foregroundStyle(.secondary).monospacedDigit().fixedSize()
        }.padding(.horizontal,8).frame(height:38)
        .background(live ? tint.opacity(0.14) : Color.primary.opacity(over ? 0.08 : 0),
                    in: RoundedRectangle(cornerRadius:8))
        .overlay { if selected { RoundedRectangle(cornerRadius:8).strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor),lineWidth:2) } }
        .frame(height:40).contentShape(Rectangle()).onHover { over = $0 }
        .help(p.name)
        .accessibilityElement(children:.combine).accessibilityAddTraits(.isButton)
        .accessibilityAction { choose() }
        .accessibilityAction(named: L10n.switchToProjectMenu) {
            if canSwitch { switchTo() }
        }
    }
}

private struct SleepPausedBannerView: View {
    @ObservedObject var store: FocusStore

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "moon.zzz.fill")
                    .foregroundStyle(.indigo)
                    .accessibilityHidden(true)
                Text(L10n.sleepPausedBanner)
                    .font(.callout.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 6) {
                Spacer(minLength: 0)
                Button(L10n.finish) {
                    store.perform { try store.finishSleepPaused() }
                }
                .controlSize(.small)
                .panelAction()
                .accessibilityIdentifier("sleepBanner.finish")
                Button(L10n.resume) {
                    store.perform { try store.resumeSleepPaused() }
                }
                .controlSize(.small)
                .panelAction(prominent: true)
                .accessibilityIdentifier("sleepBanner.resume")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.indigo.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.indigo.opacity(0.24), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .padding(.bottom, 8)
    }
}

private struct IdleNoticeView: View {
    @ObservedObject var store: FocusStore
    let notice: IdleNotice

    var body: some View {
        let away = Clock.brief(notice.awaySeconds, language: store.language)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "clock.badge.questionmark")
                    .foregroundStyle(.orange)
                Text(L10n.idleDetectedTitle(away))
                    .font(.callout.weight(.semibold))
                Spacer()
                Button(L10n.keepIdleTime) {
                    store.keepIdleTime()
                }
                .controlSize(.small)
                .panelAction()
            }
            Text(L10n.idleDetectedDetail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Button(L10n.discardAndPause) {
                    store.perform { try store.discardIdleTime(keepRunning: false) }
                }
                .controlSize(.small)
                .panelAction()
                Spacer(minLength: 0)
                Button(L10n.discardAndContinue) {
                    store.perform { try store.discardIdleTime(keepRunning: true) }
                }
                .controlSize(.small)
                .panelAction(prominent: true)
            }
            Menu {
                ForEach(store.ledger.visible) { project in
                    Button(project.name) {
                        store.perform { try store.moveIdleTime(to: project.id, keepRunning: true) }
                    }
                }
                if !store.ledger.visible.isEmpty { Divider() }
                Button(L10n.unassigned) {
                    store.perform { try store.moveIdleTime(to: nil, keepRunning: true) }
                }
            } label: {
                Label(L10n.moveIdleToProject, systemImage: "arrow.right.circle")
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.small)
            .accessibilityIdentifier("idle.moveToProject")
        }
        .padding(10)
        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.24), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .padding(.bottom, 8)
    }
}

private struct RecoveryView: View {
    @ObservedObject var store: FocusStore
    @State var end: Date
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            Label(L10n.confirmTime,systemImage:"clock.badge.exclamationmark").font(.headline)
            if store.ledger.runningCount > 1 {
                Text(L10n.runningCount(store.ledger.runningCount)).font(.headline)
                Text(store.ledger.timers.filter(\.running).map { store.ledger.name($0.project) }.joined(separator: ", "))
                    .lineLimit(3).foregroundStyle(.secondary)
            } else {
                Text(store.ledger.name(store.ledger.current?.project) + " · " + Clock.full(store.elapsed)).font(.title2).monospacedDigit()
            }
            Text(L10n.lastKnown)
                .fixedSize(horizontal:false,vertical:true).foregroundStyle(.secondary)
            DateTimeField(L10n.end,selection:$end)
            Button(L10n.saveThrough) { store.perform { try store.resolve(end) } }
                .panelAction(prominent: true)
        }.padding(.vertical,12)
    }
}

private struct UpdateBannerView: View {
    @ObservedObject var updater: AppUpdater
    let language: AppLanguage
    let recoveryActive: Bool

    private var isError: Bool {
        if case .failed = updater.state { return true }
        return false
    }

    var body: some View {
        let _ = language
        if updater.shouldShowBanner {
            let tint: Color = isError ? .red : .orange
            VStack(alignment: .leading, spacing: 6) {
                switch updater.state {
                case .available(let release):
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.down.circle.fill")
                            .foregroundStyle(.orange)
                        Text(L10n.updateAvailable(release.version.description))
                            .font(.callout.weight(.medium))
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Button(L10n.updateNow) {
                            updater.installAvailableUpdate(recoveryActive: recoveryActive)
                        }
                        .controlSize(.small)
                        .panelAction(prominent: true)
                        .disabled(recoveryActive)
                        Button { updater.dismissBanner() } label: {
                            Image(systemName: "xmark")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L10n.close)
                    }
                case .downloading(_, let progress):
                    HStack {
                        Text(L10n.downloadingUpdate(Int(round(progress * 100))))
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                        Spacer()
                        Button(L10n.cancel) { updater.cancel() }
                            .font(.caption)
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                    }
                    ProgressView(value: progress)
                        .progressViewStyle(.linear)
                        .controlSize(.small)
                        .tint(.orange)
                case .verifying:
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(L10n.verifyingUpdate).font(.caption).foregroundStyle(.secondary)
                    }
                case .installing:
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(L10n.installingUpdate).font(.caption).foregroundStyle(.secondary)
                    }
                case .manualInstall(let release, _):
                    HStack(spacing: 8) {
                        Image(systemName: "shippingbox.fill").foregroundStyle(.orange)
                        Text(L10n.updateAvailable(release.version.description))
                            .font(.callout.weight(.medium))
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Button(L10n.openVerifiedDMG) {
                            updater.installAvailableUpdate(recoveryActive: recoveryActive)
                        }
                        .controlSize(.small)
                        .panelAction(prominent: true)
                    }
                case .failed(let error, let release):
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.red)
                                .padding(.top, 1)
                            Text(error.message(in: language))
                                .font(.caption)
                                .foregroundStyle(.red)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 4)
                            Button { updater.dismissBanner() } label: {
                                Image(systemName: "xmark")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(L10n.close)
                        }
                        HStack(spacing: 8) {
                            if let release {
                                Text("v\(release.version.description)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            Spacer()
                            Button(L10n.tryAgain) {
                                if release != nil {
                                    updater.installAvailableUpdate(recoveryActive: recoveryActive)
                                } else {
                                    updater.checkForUpdates(userInitiated: true)
                                }
                            }
                            .controlSize(.small)
                            .panelAction(prominent: true)
                            .disabled(recoveryActive)
                        }
                    }
                default:
                    EmptyView()
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(tint.opacity(0.11), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(tint.opacity(0.24), lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .padding(.bottom, 8)
        }
    }
}
