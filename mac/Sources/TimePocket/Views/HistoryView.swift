import SwiftUI

struct HistoryView: View {
    @ObservedObject var store: FocusStore
    @State private var period: Period = .day
    @State private var date = Date()
    @State private var filter: Bucket?
    @State private var edit: Session?
    @State private var today = true
    @State private var delete: Session?
    @State private var error: String?

    struct Bucket: Identifiable, Hashable {
        let project: UUID?
        var id: String { project?.uuidString ?? "unassigned" }
    }

    init(store: FocusStore, edit: UUID?) {
        self.store = store
        _edit = State(initialValue:store.ledger.history.first { $0.id == edit })
    }

    private var anchor: Date { today ? store.now : date }
    private var interval: DateInterval { period.range(anchor) }
    private var list: [Session] {
        store.ledger.sessions.filter { s in
            s.spans.contains { $0.start < interval.end && ($0.end ?? store.time) >= interval.start &&
                (($0.end ?? store.time) > interval.start || $0.start >= interval.start) }
        }.sorted { $0.spans[0].start > $1.spans[0].start }
    }

    var body: some View {
        let records = list
        let totals = Totals(records,now:store.time,range:interval)
        let rows = records.filter { filter == nil || filter?.project == $0.project }
        VStack(spacing:0) {
            toolbar
            Divider()
            if records.isEmpty {
                ContentUnavailableView {
                    Label(L10n.noRecords,systemImage:"clock")
                } actions: { Button(L10n.goToday) { period = .day; today = true } }
            } else {
                HSplitView {
                    summary(records,totals).frame(minWidth:250,idealWidth:285,maxWidth:380)
                    VStack(spacing:0) {
                        HStack {
                            Text(filter.map { store.ledger.name($0.project) } ?? L10n.allRecords)
                                .font(.headline).lineLimit(1)
                            Spacer()
                            Text(store.language.sessions(rows.count)).foregroundStyle(.secondary)
                        }.padding(16)
                        Divider()
                        List(rows) { record in
                            entry(record).padding(.vertical,6)
                        }.listStyle(.inset)
                    }.frame(minWidth:380)
                }
            }
        }.frame(minWidth:690,idealWidth:800,minHeight:420,idealHeight:550)
        .onChange(of:period) { _,_ in filter = nil }
        .onChange(of:records.map(\.project)) { _,ids in
            if let filter, !ids.contains(filter.project) { self.filter = nil }
        }
        .sheet(item:$edit) { session in
            SessionEditor(store:store,original:session,save:{ edit = nil })
        }
        .alert(L10n.deleteConfirm,isPresented:Binding(get:{delete != nil},set:{if !$0 { delete=nil }}),presenting:delete) { session in
            Button(L10n.cancel,role:.cancel) {}
            Button(L10n.delete,role:.destructive) {
                do { try store.change { $0.history.removeAll { $0.id == session.id } } }
                catch { self.error = error.localizedDescription }
            }
        } message: { session in
            Text(store.ledger.name(session.project) + " · " + Clock.full(session.seconds(at:store.time)) + "\n" + L10n.deleteDetail)
        }
        .alert(L10n.saveFailed,isPresented:Binding(get:{error != nil},set:{if !$0 {error=nil}})) {
            Button(L10n.ok) {}
        } message: { Text(error ?? "") }
    }
    private var toolbar: some View {
        HStack(spacing:12) {
            Picker(L10n.period,selection:$period) {
                ForEach(Period.allCases) { p in Text(p.label).tag(p) }
            }.pickerStyle(.segmented).labelsHidden().frame(width:222)
            Spacer()
            if period != .all {
                Button { shift(-1) } label: { Image(systemName:"chevron.left") }.help(L10n.previous)
                Text(period.title(anchor)).lineLimit(1).monospacedDigit()
                Button { shift(1) } label: { Image(systemName:"chevron.right") }.help(L10n.next)
                    .disabled(interval.end > store.now)
                Button(L10n.today) { today = true; filter = nil }
            }
        }.padding(14)
    }
    private func shift(_ value: Int) {
        date = Calendar.current.date(byAdding:period.unit,value:value,to:interval.start) ?? anchor
        today = period.range(date).start == period.range(store.now).start
        filter = nil
    }
    private func summary(_ records:[Session], _ totals: Totals) -> some View {
        let groups = Set(records.map { Bucket(project:$0.project) }).sorted { a,b in
            if a.project == nil { return false }
            if b.project == nil { return true }
            let x = totals.byProject[a.project] ?? 0
            let y = totals.byProject[b.project] ?? 0
            return x == y ? store.ledger.name(a.project) < store.ledger.name(b.project) : x > y
        }
        return VStack(alignment:.leading,spacing:10) {
            Text(L10n.totalFocus(records.count)).font(.subheadline).foregroundStyle(.secondary)
            Text(Clock.full(totals.seconds)).font(.system(size:32,weight:.medium,design:.rounded)).monospacedDigit()
            Divider()
            HStack {
                Text(L10n.byProject).font(.headline)
                Spacer()
                Button(L10n.showAll) { filter = nil }.buttonStyle(.borderless).disabled(filter == nil)
            }
            ScrollView {
                VStack(spacing:5) {
                    ForEach(groups) { group in
                        let n = totals.byProject[group.project] ?? 0
                        let ratio = totals.seconds > 0 ? n / totals.seconds : 0
                        let archived = store.ledger.projects.first { $0.id == group.project }?.archived == true
                        Button { filter = filter == group ? nil : group } label: {
                            VStack(alignment:.leading,spacing:7) {
                                HStack {
                                    Text(store.ledger.name(group.project)).lineLimit(1)
                                    if archived { Text(store.language.choose("Archived", "보관")).font(.caption).foregroundStyle(.secondary) }
                                    Spacer()
                                    Text(Clock.full(n)).monospacedDigit().fixedSize()
                                }
                                if totals.seconds > 0 {
                                    HStack {
                                        ProgressView(value:ratio).progressViewStyle(.linear)
                                        Text(ratio.formatted(.percent.precision(.fractionLength(0)).locale(store.language.locale))).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }.padding(10).background(filter == group ? Color.orange.opacity(0.16) : Color.primary.opacity(0.04),
                                                     in:RoundedRectangle(cornerRadius:8)).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
            }
        }.padding(16).background(.bar)
    }

    private func entry(_ session: Session) -> some View {
        let active = session.id == store.ledger.current?.id
        return DisclosureGroup {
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
                    Text(store.ledger.name(session.project)).lineLimit(1).fontWeight(.medium)
                    Text(stamp(session.spans[0].start)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if active { Text(session.pause?.label ?? (store.recovery == nil ? L10n.running : L10n.review)).font(.caption) }
                Text(Clock.full(session.seconds(at:store.time,in:interval))).fontWeight(.medium).monospacedDigit()
            }
        }
    }
    private func stamp(_ date:Date) -> String { date.formatted(.dateTime.month().day().hour().minute().second().locale(store.language.locale)) }
}

struct SessionEditor: View {
    @ObservedObject var store: FocusStore
    @State private var draft: Session
    @State private var problem: String?
    let original: Session
    let save: () -> Void
    @Environment(\.dismiss) private var dismiss

    init(store: FocusStore, original: Session, save: @escaping () -> Void) {
        self.store = store; self.original = original; self.save = save
        _draft = State(initialValue:original)
    }
    var body: some View {
        VStack(alignment:.leading) {
            Text(L10n.editSession).font(.title2.bold()).padding(.horizontal,18).padding(.top,14)
            Form {
                Picker(store.language.choose("Project", "프로젝트"),selection:$draft.project) {
                    Text(L10n.unassigned).tag(nil as UUID?)
                    ForEach(store.ledger.projects.filter { !$0.archived || $0.id == original.project }) { p in
                        Text(p.name).tag(Optional(p.id))
                    }
                }
                ForEach($draft.spans) { $span in
                    Section {
                        DateTimeField(L10n.start,selection:$span.start)
                        DateTimeField(L10n.end,selection:Binding(get:{span.end ?? span.start},set:{span.end = $0}))
                    }
                }
                TextField(L10n.note,text:$draft.note,axis:.vertical).lineLimit(2...5)
                LabeledContent(L10n.total,value:Clock.full(draft.seconds(at:store.now)))
            }.formStyle(.grouped)
            if let problem { Text(problem).foregroundStyle(.red).padding(.horizontal,18) }
            HStack {
                Spacer()
                Button(L10n.cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L10n.save) {
                    do {
                        guard store.ledger.history.contains(original) else { throw Problem(L10n.sessionChanged) }
                        try store.replace(draft)
                        save()
                    } catch { problem = error.localizedDescription }
                }.keyboardShortcut(.defaultAction)
            }.padding(16)
        }.frame(width:470,height:475)
    }
}
