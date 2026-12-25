import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class HistoryViewState: ObservableObject {
    @Published var period: Period = .week
    @Published var date: Date?
    @Published var scope: HistoryScope = .all
    @Published var reviewing = false
    @Published var expanded = Set<UUID>()
    @Published var pendingEditID: UUID?
}

struct HistoryView: View {
    @ObservedObject var store: FocusStore
    @ObservedObject var state: HistoryViewState
    @State private var edit: Session?
    @State private var delete: Session?
    @State private var addingSession = false
    @State private var adjusting = false
    @State private var deleteAdjustment: TimeAdjustment?
    @State private var copiedSummary = false
    @State private var error: String?

    init(store: FocusStore, state: HistoryViewState) {
        self.store = store
        self.state = state
        _edit = State(initialValue: state.pendingEditID.flatMap { id in store.ledger.history.first { $0.id == id } })
    }

    private var anchor: Date { state.date ?? store.now }
    private var interval: DateInterval { state.period.range(anchor) }
    private var language: AppLanguage { store.language }
    private var selectionName: String {
        if case .project(let id) = state.scope { return store.ledger.name(id) }
        return language.choose("All projects", "전체 프로젝트")
    }
    private var accentColor: Color {
        if case .project(let id) = state.scope { return store.ledger.tintColor(for: id) }
        return .orange
    }

    private var selectedProject: UUID? {
        if case .project(let id) = state.scope { return id }
        return nil
    }
    private var initialAdjustmentDate: Date {
        if state.period != .all && anchor <= store.now { return anchor }
        return store.now
    }

    var body: some View {
        let history = FocusHistory(sessions: store.ledger.sessions, adjustments: store.ledger.adjustments,
                                   scope: state.scope, period: state.period,
                                   anchor: anchor, now: store.now, focusTime: store.time)
        NavigationSplitView {
            sidebar(history.allProjects)
                .navigationSplitViewColumnWidth(min: 175, ideal: 205, max: 275)
        } detail: {
            VStack(spacing: 0) {
                header(history)
                if state.reviewing {
                    review(history.rows, adjustments: history.adjustmentRows)
                } else {
                    HistoryDashboard(data: history, language: language, period: state.period, scope: $state.scope,
                                     ledger: store.ledger, time: store.time, canEdit: store.recovery == nil,
                                     accentColor: accentColor, selectDay: selectDay,
                                     review: { state.reviewing = true }, edit: { edit = $0 })
                }
                if let timer = store.controlled, let active = timer.session, store.recovery == nil {
                    liveControls(timer, session: active)
                }
            }
            .frame(minWidth: 520, maxWidth: .infinity, maxHeight: .infinity)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Picker(L10n.period, selection: $state.period) {
                        ForEach(Period.allCases) { p in Text(p.label).tag(p) }
                    }.pickerStyle(.segmented).labelsHidden().fixedSize().id(language)
                        .accessibilityLabel(L10n.period).accessibilityIdentifier("history.period")
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 760, idealWidth: 1130, minHeight: 470, idealHeight: 740)
        .onAppear { applyPendingEdit(state.pendingEditID) }
        .onChange(of: state.pendingEditID) { _, id in applyPendingEdit(id) }
        .onChange(of: state.period) { _, value in
            if value == .all || value.range(anchor).start == value.range(store.now).start { state.date = nil }
        }
        .onChange(of: store.ledger.projects) { _, projects in
            if case .project(let id?) = state.scope, !projects.contains(where: { $0.id == id }) {
                state.scope = .all
            }
        }
        .sheet(item:$edit) { session in
            SessionEditor(store:store,original:session,save:{ edit = nil })
        }
        .sheet(isPresented: $addingSession) {
            AddSessionSheet(store: store, initialProject: selectedProject, initialDate: initialAdjustmentDate) {
                addingSession = false
            }
        }
        .sheet(isPresented: $adjusting) {
            TimeAdjustmentSheet(store: store, initialProject: selectedProject, initialDate: initialAdjustmentDate) {
                adjusting = false
            }
        }
        .alert(L10n.deleteConfirm,isPresented:Binding(get:{delete != nil},set:{if !$0 { delete=nil }}),presenting:delete) { session in
            Button(L10n.cancel,role:.cancel) {}
            Button(L10n.delete,role:.destructive) {
                do { try store.deleteSession(session.id) }
                catch { self.error = error.localizedDescription }
            }
        } message: { session in
            let trims = store.ledger.orphanedSubtractionCount(deleting: session, at: store.time) > 0
            Text(store.ledger.name(session.project) + " · " + Clock.full(session.seconds(at:store.time)) + "\n" + L10n.deleteDetail + (trims ? "\n" + L10n.trimOrphanNotice : ""))
        }
        .alert(L10n.deleteAdjustmentConfirm,
               isPresented: Binding(get: { deleteAdjustment != nil }, set: { if !$0 { deleteAdjustment = nil } }),
               presenting: deleteAdjustment) { item in
            Button(L10n.cancel, role: .cancel) {}
            Button(L10n.delete, role: .destructive) {
                do { try store.deleteAdjustment(item.id) }
                catch { self.error = error.localizedDescription }
            }
        } message: { item in
            Text(store.ledger.name(item.project) + " · " + L10n.signedDuration(item.seconds, language: language) + "\n" + L10n.deleteAdjustmentDetail)
        }
        .alert(L10n.saveFailed,isPresented:Binding(get:{error != nil},set:{if !$0 {error=nil}})) {
            Button(L10n.ok) {}
        } message: { Text(error ?? "") }
    }

    private func applyPendingEdit(_ id: UUID?) {
        guard let id else { return }
        if let session = store.ledger.history.first(where: { $0.id == id }) {
            edit = session
        }
        Task { @MainActor in
            if state.pendingEditID == id {
                state.pendingEditID = nil
            }
        }
    }

    private func sidebar(_ totals: Totals) -> some View {
        let selection = Binding<HistoryScope?>(get: { state.scope }, set: { if let value = $0 { state.scope = value } })
        let archived = store.ledger.projects.filter(\.archived)
        return VStack(spacing: 0) {
            List(selection: selection) {
                Label(language.choose("All projects", "전체 프로젝트"), systemImage: "square.grid.2x2")
                    .tag(HistoryScope.all)
                Section(L10n.projects) {
                    ForEach(store.ledger.visible) { project in
                        projectRow(project.id, totals)
                    }
                    projectRow(nil, totals)
                }
                if !archived.isEmpty {
                    Section(L10n.archived) {
                        ForEach(archived) { project in projectRow(project.id, totals) }
                    }
                }
            }
            .listStyle(.sidebar)
            .tint(.orange)
            Divider()
            HStack {
                Button { store.reveal() } label: { Label(language.choose("Timer", "타이머"), systemImage: "timer") }
                Spacer()
                Button { store.settings(nil) } label: { Label(L10n.settings, systemImage: "gearshape").labelStyle(.iconOnly) }
                    .help(L10n.settings)
            }.buttonStyle(.borderless).foregroundStyle(.primary).padding(14)
        }
    }

    private func projectRow(_ id: UUID?, _ totals: Totals) -> some View {
        let title = store.ledger.name(id)
        let goalMinutes = id.flatMap { pid in store.ledger.projects.first { $0.id == pid }?.weeklyGoalMinutes }
        let seconds = totals.byProject[id] ?? 0
        let progress: WeeklyTargetProgress? = (state.period == .week ? goalMinutes : nil).map {
            WeeklyTargetProgress(trackedSeconds: seconds, goalMinutes: $0)
        }
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                if id == nil {
                    Image(systemName: "tray")
                        .foregroundStyle(.secondary).accessibilityHidden(true)
                } else {
                    Circle()
                        .fill(store.ledger.tintColor(for: id))
                        .frame(width: 8, height: 8)
                        .frame(width: 14)
                        .accessibilityHidden(true)
                }
                Text(title).lineLimit(1)
                Spacer(minLength: 0)
                if let progress {
                    Text(seconds > 0
                         ? "\(Clock.brief(seconds, language: language)) · \(progress.percent)%"
                         : "\(progress.percent)%")
                        .font(.caption).monospacedDigit().foregroundStyle(.secondary).fixedSize()
                } else if let tracked = totals.byProject[id] {
                    Text(Clock.brief(tracked, language: language))
                        .font(.caption).monospacedDigit().foregroundStyle(.secondary).fixedSize()
                }
            }
            if let progress {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.09))
                        if progress.clampedRatio > 0 {
                            Capsule()
                                .fill(store.ledger.tintColor(for: id).opacity(0.85))
                                .frame(width: max(3, geo.size.width * progress.clampedRatio))
                        }
                    }
                }
                .frame(height: 3)
                .padding(.leading, 20)
                .accessibilityHidden(true)
            }
        }
        .tag(HistoryScope.project(id))
        .help(progress.map { title + " · " + L10n.weeklyTargetProgress($0, language: language) } ?? title)
    }

    private func header(_ history: FocusHistory) -> some View {
        HStack(spacing: 18) {
            tab(language.choose("Summary", "요약"), review: false)
            tab(language.choose("Review", "회고"), review: true)
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                if state.period != .all {
                    HStack(spacing: 2) {
                        Button { shift(-1) } label: {
                            Label(L10n.previous, systemImage: "chevron.left").frame(width: 26, height: 30)
                        }.help(L10n.previous)
                        Text(state.period.title(anchor, language: language)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                        Button { shift(1) } label: {
                            Label(L10n.next, systemImage: "chevron.right").frame(width: 26, height: 30)
                        }.help(L10n.next).disabled(interval.end > store.now)
                    }.labelStyle(.iconOnly).pocketNavigation()
                    Button(L10n.today) { state.date = nil }.pocketAction().disabled(state.date == nil)
                }
                Button { addingSession = true } label: {
                    Label(L10n.addSession, systemImage: "plus.circle")
                }.pocketAction().disabled(store.recovery != nil)
                    .help(L10n.addSessionMenu).accessibilityIdentifier("history.addSession")
                Button { adjusting = true } label: {
                    Label(L10n.adjustTime, systemImage: "clock.badge.plus")
                }.pocketAction().disabled(store.recovery != nil)
                    .help(L10n.adjustTime).accessibilityIdentifier("history.adjustTime")
                Menu {
                    Button {
                        copySummaryToClipboard(history)
                    } label: {
                        Label(L10n.copySummary, systemImage: "doc.on.doc")
                    }
                    Button {
                        exportCSV(history)
                    } label: {
                        Label(L10n.exportCSV, systemImage: "tablecells")
                    }
                } label: {
                    Label(copiedSummary ? L10n.summaryCopied : L10n.exportReport,
                          systemImage: copiedSummary ? "checkmark" : "square.and.arrow.up")
                }
                .menuIndicator(.hidden)
                .fixedSize()
                .help(L10n.exportReport)
                .accessibilityIdentifier("history.export")
            }.pocketActionGroup()
        }.frame(maxWidth: 1360).padding(.horizontal, 22).padding(.top, 6).padding(.bottom, 14)
    }

    private func copySummaryToClipboard(_ history: FocusHistory) {
        let text = ReportExporter.summary(
            history: history,
            ledger: store.ledger,
            period: state.period,
            anchor: anchor,
            scope: state.scope,
            language: language
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copiedSummary = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            copiedSummary = false
        }
    }

    private func exportCSV(_ history: FocusHistory) {
        let panel = NSSavePanel()
        let stamp = anchor.ISO8601Format().prefix(10)
        panel.nameFieldStringValue = "TimePocket-\(state.period.rawValue)-\(stamp).csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let csv = ReportExporter.csv(history: history, ledger: store.ledger, now: store.time, language: language)
                try Data(csv.utf8).write(to: url, options: .atomic)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func tab(_ name: String, review: Bool) -> some View {
        let selected = state.reviewing == review
        return Button { state.reviewing = review } label: {
            Text(name).font(.system(size: 16, weight: .semibold))
                .foregroundStyle(selected ? Color.primary : Color.secondary)
                .padding(.vertical, 7)
                .overlay(alignment: .bottom) {
                    if selected { Capsule().fill(Color.orange).frame(height: 2) }
                }
                .contentShape(Rectangle())
        }.buttonStyle(.plain).fixedSize().accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func shift(_ step: Int) {
        guard let next = Calendar.current.date(byAdding: state.period.unit, value: step, to: interval.start) else { return }
        state.date = next >= state.period.range(store.now).start ? nil : next
    }

    private func selectDay(_ day: Date) {
        state.date = Calendar.current.isDate(day, inSameDayAs: store.now) ? nil : day
        state.period = .day
    }

    private func liveControls(_ timer: ProjectTimer, session: Session) -> some View {
        HStack(spacing: 12) {
            Image(systemName: session.running ? "flame.fill" : "pause.fill")
                .foregroundStyle(session.running ? store.ledger.tintColor(for: session.project) : Color.secondary)
            if store.ledger.timers.count > 1 {
                Button { store.reveal() } label: {
                    Label(L10n.timers + " (\(store.ledger.timers.count))", systemImage: "list.bullet")
                }.fixedSize()
                Divider().frame(height: 15)
            }
            Text(store.ledger.name(session.project)).lineLimit(1)
            Text(timer.clock(at: store.time, plan: store.ledger.plan)).font(.headline).monospacedDigit().fixedSize()
            Divider().frame(height: 15)
            Button { store.perform { try store.toggle(session.project) } } label: {
                Label(session.running ? L10n.pause : L10n.resume, systemImage: session.running ? "pause.fill" : "play.fill")
            }
            Button { store.perform { try store.finish(session.project) } } label: {
                Label(L10n.finish, systemImage: "checkmark")
            }
        }
        .padding(.horizontal, 12).frame(height: 38).pocketNavigation()
        .padding(.horizontal, 20).padding(.bottom, 10)
    }

    @ViewBuilder private func review(_ rows: [Session], adjustments: [TimeAdjustment]) -> some View {
        if rows.isEmpty && adjustments.isEmpty {
            ContentUnavailableView { Label(L10n.noRecords, systemImage: "clock") }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List {
                if !rows.isEmpty {
                    Section {
                        ForEach(rows) { record in entry(record).padding(.vertical, 6) }
                    } header: {
                        HStack {
                            Text(selectionName).font(.headline).lineLimit(1)
                            Spacer()
                            Text(language.sessions(rows.count)).foregroundStyle(.secondary).fixedSize()
                        }.padding(.vertical, 6)
                    }
                }
                if !adjustments.isEmpty {
                    Section {
                        ForEach(adjustments) { item in adjustmentEntry(item).padding(.vertical, 6) }
                    } header: {
                        HStack {
                            Text(L10n.manualAdjustments).font(.headline).lineLimit(1)
                            Spacer()
                            Text(L10n.adjustmentCount(adjustments.count)).foregroundStyle(.secondary).fixedSize()
                        }.padding(.vertical, 6)
                    }
                }
            }.listStyle(.inset)
        }
    }

    @ViewBuilder private func projectBadge(_ id: UUID?) -> some View {
        if id == nil {
            Image(systemName: "tray")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 12)
                .accessibilityHidden(true)
        } else {
            Circle()
                .fill(store.ledger.tintColor(for: id))
                .frame(width: 8, height: 8)
                .frame(width: 12)
                .accessibilityHidden(true)
        }
    }

    private func adjustmentEntry(_ item: TimeAdjustment) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    projectBadge(item.project)
                    Text(store.ledger.name(item.project)).lineLimit(1).fontWeight(.medium)
                }
                Text(item.date.formatted(.dateTime.year().month().day().locale(language.locale)))
                    .font(.caption).foregroundStyle(.secondary)
                if !item.note.isEmpty {
                    Text(item.note).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
            Spacer(minLength: 8)
            Text(L10n.signedDuration(item.seconds, language: language))
                .fontWeight(.medium)
                .foregroundStyle(item.seconds > 0 ? Color.orange : Color.secondary)
                .monospacedDigit()
                .fixedSize()
            Button(L10n.delete, role: .destructive) {
                deleteAdjustment = item
            }
            .buttonStyle(.bordered)
            .disabled(store.recovery != nil)
        }
    }

    private func entry(_ session: Session) -> some View {
        let active = store.ledger.activeSessions.contains { $0.id == session.id }
        let isExpanded = Binding(get: { state.expanded.contains(session.id) }, set: { open in
            if open { state.expanded.insert(session.id) } else { state.expanded.remove(session.id) }
        })
        return DisclosureGroup(isExpanded: isExpanded) {
            VStack(alignment:.leading,spacing:8) {
                ForEach(session.spans) { span in
                    Text(stamp(span.start) + "  –  " + (span.end.map(stamp) ?? L10n.ongoing)).font(.callout).monospacedDigit()
                }
                if !session.note.isEmpty { Text(session.note).textSelection(.enabled) }
                if !active {
                    HStack {
                        Button(L10n.editRecord) { edit = session }
                        Button(L10n.delete,role:.destructive) { delete = session }
                    }.buttonStyle(.bordered).disabled(store.recovery != nil)
                }
            }.frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,7)
        } label: {
            HStack {
                VStack(alignment:.leading,spacing:4) {
                    HStack(spacing: 6) {
                        projectBadge(session.project)
                        Text(store.ledger.name(session.project)).lineLimit(1).fontWeight(.medium)
                    }
                    Text(stamp(session.spans[0].start)).font(.caption).foregroundStyle(.secondary)
                    if !isExpanded.wrappedValue && !session.note.isEmpty { Text(session.note).lineLimit(1).foregroundStyle(.secondary) }
                }
                Spacer()
                if active { Text(session.pause?.label ?? (store.recovery == nil ? L10n.running : L10n.review)).font(.caption) }
                Text(Clock.full(session.seconds(at:store.time,in:interval))).fontWeight(.medium).monospacedDigit()
            }
        }
    }
    private func stamp(_ date:Date) -> String { date.formatted(.dateTime.month().day().hour().minute().second().locale(store.language.locale)) }
}
