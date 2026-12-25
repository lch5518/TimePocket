import SwiftUI

struct AddSessionSheet: View {
    @ObservedObject var store: FocusStore
    let initialProject: UUID?
    let onDone: () -> Void

    @State private var project: UUID?
    @State private var start: Date
    @State private var end: Date
    @State private var note = ""
    @State private var problem: String?

    init(store: FocusStore, initialProject: UUID? = nil, initialDate: Date? = nil, onDone: @escaping () -> Void) {
        self.store = store
        self.initialProject = initialProject
        self.onDone = onDone
        let now = Date()
        let defaultEnd: Date
        let defaultStart: Date
        if let initialDate, !Calendar.current.isDate(initialDate, inSameDayAs: now), initialDate < now {
            let dayStart = Calendar.current.startOfDay(for: initialDate)
            let nineAM = Calendar.current.date(byAdding: .hour, value: 9, to: dayStart) ?? dayStart
            defaultEnd = min(now, nineAM.addingTimeInterval(1800))
            defaultStart = max(Date(timeIntervalSince1970: 0), defaultEnd.addingTimeInterval(-1800))
        } else {
            defaultEnd = now
            defaultStart = max(Date(timeIntervalSince1970: 0), now.addingTimeInterval(-1800))
        }
        _project = State(initialValue: initialProject)
        _start = State(initialValue: defaultStart)
        _end = State(initialValue: defaultEnd)
    }

    private var availableProjects: [Project] {
        store.ledger.projects.filter { !$0.archived || $0.id == initialProject }
    }

    private var duration: TimeInterval {
        max(0, end.timeIntervalSince(start))
    }

    private var validationError: String? {
        if store.recovery != nil { return L10n.needsReview }
        if start < Date(timeIntervalSince1970: 0) { return L10n.checkTimes }
        if end <= start || end > max(store.now, Date()) { return L10n.invalidEnd }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L10n.addSession)
                .font(.title2.bold())
                .padding(.horizontal, 18)
                .padding(.top, 14)

            Form {
                Picker(L10n.project, selection: $project) {
                    Text(L10n.unassigned).tag(nil as UUID?)
                    ForEach(availableProjects) { item in
                        Text(item.name).tag(Optional(item.id))
                    }
                }

                Section {
                    DateTimeField(L10n.start, selection: $start)
                    DateTimeField(L10n.end, selection: $end)
                }

                TextField(L10n.note, text: $note, axis: .vertical)
                    .lineLimit(2...5)

                LabeledContent(L10n.duration) {
                    Text(Clock.full(duration))
                        .monospacedDigit()
                        .fontWeight(.medium)
                }
            }
            .formStyle(.grouped)

            if let warning = problem ?? validationError {
                Text(warning)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 18)
                    .padding(.top, 4)
            }

            HStack {
                Spacer()
                Button(L10n.cancel) { onDone() }
                    .pocketAction()
                    .keyboardShortcut(.cancelAction)
                Button(L10n.save) { save() }
                    .pocketAction(prominent: true)
                    .keyboardShortcut(.defaultAction)
                    .disabled(validationError != nil)
            }
            .pocketActionGroup()
            .padding(16)
        }
        .frame(width: 470, height: 430)
        .onChange(of: project) { _, _ in problem = nil }
        .onChange(of: start) { _, _ in problem = nil }
        .onChange(of: end) { _, _ in problem = nil }
    }

    private func save() {
        do {
            try store.addCompletedSession(project: project, start: start, end: end, note: note)
            onDone()
        } catch {
            problem = error.localizedDescription
        }
    }
}
