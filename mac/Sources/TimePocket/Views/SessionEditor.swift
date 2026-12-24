import SwiftUI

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
            if store.ledger.orphanedSubtractionCount(replacing: original, with: draft, at: store.time) > 0 {
                Text(L10n.trimOrphanNotice)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 18)
            }
            if let problem { Text(problem).foregroundStyle(.red).padding(.horizontal,18) }
            HStack {
                Spacer()
                Button(L10n.cancel) { dismiss() }.pocketAction().keyboardShortcut(.cancelAction)
                Button(L10n.save) {
                    do {
                        guard store.ledger.history.contains(original) else { throw Problem(L10n.sessionChanged) }
                        try store.replace(draft)
                        save()
                    } catch { problem = error.localizedDescription }
                }.pocketAction(prominent: true).keyboardShortcut(.defaultAction)
            }.pocketActionGroup().padding(16)
        }.frame(width:470,height:475)
    }
}
