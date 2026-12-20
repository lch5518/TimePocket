import SwiftUI

struct PocketView: View {
    @ObservedObject var store: FocusStore
    @State private var adding = false
    @State private var title = ""
    @State private var selected: UUID?
    @GestureState private var dragging: UUID?
    @State private var destination: Int?
    @State private var problem: String?
    @FocusState private var field: Bool
    @FocusState private var keyboard: Bool
    private var items: [Project] { store.ledger.visible }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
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
                timer
                if let undo = store.pending {
                    let left = max(1,Int(ceil(10 - store.now.timeIntervalSince(undo.date))))
                    Button {
                        store.perform { try store.undo() }
                    } label: {
                        HStack {
                            Image(systemName:"arrow.uturn.backward")
                            Text(store.ledger.name(undo.before.project) + " → " + store.ledger.name(store.ledger.current?.project))
                                .lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text(L10n.undo(left)).monospacedDigit().fixedSize()
                        }.font(.callout).padding(8).contentShape(Rectangle())
                    }.buttonStyle(.plain).background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius:8))
                    .padding(.bottom,8)
                } else if let id = store.justSaved {
                    HStack {
                        Label(L10n.saved,systemImage:"checkmark.circle").foregroundStyle(.secondary)
                        Spacer()
                        Button(L10n.editRecord) { store.records(id) }
                    }.font(.callout).padding(.bottom,8)
                }
                Divider()
                HStack {
                    Text(L10n.projects).font(.headline)
                    Spacer()
                    if !adding && !items.isEmpty {
                        Button { begin() } label: { Label(L10n.add,systemImage:"plus") }
                            .buttonStyle(.borderless).keyboardShortcut("n").help(L10n.addProject)
                    }
                }.frame(height:36)
                if adding { creation }
                if items.isEmpty && !adding {
                    Button { begin() } label: {
                        Label(L10n.newProject,systemImage:"plus").fontWeight(.medium)
                            .frame(maxWidth:.infinity,minHeight:38)
                    }.buttonStyle(.borderedProminent)
                }
                if !items.isEmpty { projectList }
                Divider().padding(.top,6)
                Button {
                    store.perform { try store.select(nil) }
                } label: {
                    HStack {
                        Text(store.ledger.current != nil && store.ledger.current?.project == nil ? L10n.unassigned : L10n.withoutProject)
                        if let n = store.today.byProject[nil] { Text(Clock.brief(n)).monospacedDigit() }
                    }.foregroundStyle(.secondary).frame(maxWidth:.infinity,minHeight:30).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal,16).padding(.top,12).padding(.bottom,7)
        .frame(width:348)
        .tint(.orange)
        .onAppear { if !adding { keyboard = true } }
        .onExitCommand { if adding { cancel() } else { store.hide() } }
    }

    private var header: some View {
        HStack(spacing: 13) {
            Text("Time Pocket").font(.system(size:15, weight:.semibold))
            Spacer()
            Button { store.records(nil) } label: { Label(L10n.history, systemImage:"chart.bar") }.help(L10n.viewHistory)
            Button { store.settings(nil) } label: { Label(L10n.settings,systemImage:"gearshape") }
                .labelStyle(.iconOnly).help(L10n.settings).keyboardShortcut(",")
        }.buttonStyle(.plain).foregroundStyle(.primary).frame(height:24).padding(.bottom,10)
    }

    @ViewBuilder private var timer: some View {
        let plan = store.ledger.plan
        if let active = store.ledger.current {
            VStack(spacing: 3) {
                HStack(spacing:6) {
                    Image(systemName:active.running ? "circle.fill" : "pause.fill").font(.system(size:8))
                        .foregroundStyle(active.running ? Color.orange : Color.secondary)
                    Text(store.ledger.name(active.project)).lineLimit(1).fontWeight(.semibold)
                    Text(active.pause?.label ?? (plan.enabled ? L10n.focus : L10n.running)).foregroundStyle(.secondary).fixedSize()
                    if plan.enabled { Text(plan.roundLabel).monospacedDigit().fixedSize() }
                }.padding(.horizontal,4)
                timerDigits(store.countdown ?? Clock.full(store.elapsed),
                            label:plan.enabled ? L10n.remaining : L10n.focusSession)
                HStack(spacing:8) {
                    if plan.enabled {
                        Text(L10n.elapsed + " " + Clock.full(store.elapsed))
                        Text("·")
                    }
                    Text(L10n.todayTotal + " " + Clock.full(store.today.seconds))
                }.font(.system(size:plan.enabled ? 12 : 14)).monospacedDigit().foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.85)
                HStack(spacing:10) {
                    Button { store.perform { try store.toggle() } } label: {
                        Text(active.running ? L10n.pause : L10n.resume).frame(maxWidth:.infinity)
                    }
                    Button { store.perform { try store.finish() } } label: {
                        Text(L10n.finish).frame(maxWidth:.infinity)
                    }.buttonStyle(.borderedProminent)
                }.controlSize(.large).padding(.top,10)
            }.frame(maxWidth:.infinity).padding(.vertical,12)
        } else if let rest = plan.rest {
            VStack(spacing:3) {
                Label(store.ready ? L10n.restOver : (rest.isLong ? L10n.longBreak : L10n.shortBreak),
                      systemImage:store.ready ? "checkmark.circle" : "cup.and.saucer.fill").font(.headline)
                if store.ready {
                    Text(L10n.focus + " " + plan.roundLabel + "  ·  " + L10n.length(plan.focusMinutes))
                        .font(.title2).fontWeight(.medium).padding(.vertical,10)
                } else if let remaining = store.countdown {
                    timerDigits(remaining, label:L10n.remaining)
                }
                HStack(spacing:8) {
                    Text(store.ledger.name(rest.project)).lineLimit(1)
                    Text("·")
                    Text(L10n.todayTotal + " " + Clock.full(store.today.seconds)).monospacedDigit().fixedSize()
                }.foregroundStyle(.secondary)
                HStack(spacing:10) {
                    Button { store.perform { try store.finish() } } label: {
                        Text(L10n.endCycle).frame(maxWidth:.infinity)
                    }
                    Button { store.perform { try store.select(rest.project) } } label: {
                        Text(store.ready ? L10n.nextFocus : L10n.skipBreak).frame(maxWidth:.infinity)
                    }.buttonStyle(.borderedProminent)
                }.controlSize(.large).padding(.top,10)
            }.frame(maxWidth:.infinity).padding(.vertical,12)
        } else {
            VStack(alignment:.leading,spacing:3) {
                Text(L10n.todayTotal).font(.callout).foregroundStyle(.secondary)
                Text(Clock.full(store.today.seconds))
                    .font(.system(size:34,weight:.medium,design:.rounded)).monospacedDigit()
                Picker(L10n.timerMode, selection:Binding(get:{ store.ledger.plan.enabled }, set:{ enabled in
                    store.perform {
                        try store.change {
                            guard !$0.timerInUse else { throw Problem(L10n.finishFirst) }
                            $0.plan.enabled = enabled
                        }
                    }
                })) {
                    Text(L10n.stopwatch).tag(false)
                    Text(L10n.pomodoro + " · " + L10n.length(plan.focusMinutes)).tag(true)
                }.pickerStyle(.segmented).labelsHidden().padding(.top,7)
                    .accessibilityLabel(L10n.timerMode).help(L10n.pomoHint)
            }.padding(.top,4).padding(.bottom,12)
        }
    }

    private func timerDigits(_ value: String, label: String) -> some View {
        Text(value)
            .font(.system(size:42,weight:.medium,design:.rounded)).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.7).accessibilityLabel(label + value)
    }

    private var creation: some View {
        VStack(spacing:8) {
            TextField(L10n.projectName,text:$title).textFieldStyle(.roundedBorder).controlSize(.large)
                .onChange(of:title) { _,_ in problem = nil }
                .focused($field).onSubmit { add(true) }
            HStack {
                Button(L10n.cancel) { cancel() }.buttonStyle(.plain)
                Spacer()
                Button(L10n.addOnly) { add(false) }
                Button(L10n.addAndStart) { add(true) }.buttonStyle(.borderedProminent)
            }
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
        let limit = (store.ledger.timerInUse ? 5 : 7) - (adding ? 2 : 0) - (store.pending == nil ? 0 : 1)
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing:0) {
                ForEach(Array(items.enumerated()),id:\.element.id) { index,p in
                    ProjectRow(p:p, active:store.ledger.current, seconds:totals.byProject[p.id] ?? 0,
                               selected:keyboard && selected == p.id) {
                        store.perform { try store.select(p.id) }
                    }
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
                        .exclusively(before:TapGesture().onEnded { store.perform { try store.select(p.id) } }))
                    .contextMenu {
                        Button(L10n.editNameKey) { store.settings(p.id) }
                        Button(L10n.moveUp) { move(p,-1) }.disabled(items.first?.id == p.id)
                        Button(L10n.moveDown) { move(p,1) }.disabled(items.last?.id == p.id)
                        Divider()
                        Button(L10n.archive) { store.perform { try store.change { try $0.archive(p.id) } } }
                            .disabled(store.ledger.current?.project == p.id)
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
    private func move(_ p: Project, _ delta: Int) {
        guard let i = items.firstIndex(of:p) else { return }
        store.perform { try store.change { $0.reorder(IndexSet(integer:i),to:i+(delta < 0 ? -1:2)) } }
    }
}

private struct ProjectRow: View {
    @Environment(\.locale) private var locale
    let p: Project
    let active: Session?
    let seconds: TimeInterval
    let selected: Bool
    let choose: () -> Void
    @State private var over = false
    var body: some View {
        let live = p.id == active?.project
        HStack(spacing:8) {
            Text(p.name).fontWeight(live ? .semibold : .regular).lineLimit(1)
            if live { Text(active?.running == true ? L10n.running : L10n.paused).font(.caption).fixedSize() }
            Spacer(minLength:0)
            Text(Clock.brief(seconds,language:locale.language.languageCode?.identifier == "ko" ? .korean : .english)).foregroundStyle(.secondary).monospacedDigit().fixedSize()
        }.padding(.horizontal,10).frame(height:38)
        .background(live ? Color.orange.opacity(0.16) : Color.primary.opacity(over ? 0.09 : 0.035),
                    in: RoundedRectangle(cornerRadius:8))
        .overlay { if selected { RoundedRectangle(cornerRadius:8).stroke(.orange,lineWidth:1.5) } }
        .frame(height:40).contentShape(Rectangle()).onHover { over = $0 }
        .help(p.name)
        .accessibilityElement(children:.combine).accessibilityAddTraits(.isButton)
        .accessibilityAction { choose() }
    }
}

private struct RecoveryView: View {
    @ObservedObject var store: FocusStore
    @State var end: Date
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            Label(L10n.confirmTime,systemImage:"clock.badge.exclamationmark").font(.headline)
            Text(store.ledger.name(store.ledger.current?.project) + " · " + Clock.full(store.elapsed)).font(.title2).monospacedDigit()
            Text(L10n.lastKnown)
                .fixedSize(horizontal:false,vertical:true).foregroundStyle(.secondary)
            DateTimeField(L10n.end,selection:$end)
            Button(L10n.saveThrough) { store.perform { try store.resolve(end) } }
                .buttonStyle(.borderedProminent)
        }.padding(.vertical,12)
    }
}
