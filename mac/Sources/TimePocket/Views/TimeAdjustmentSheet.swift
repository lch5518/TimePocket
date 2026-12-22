import SwiftUI

struct TimeAdjustmentSheet: View {
    private enum Mode: String, CaseIterable, Identifiable {
        case add, subtract
        var id: Self { self }
    }

    @ObservedObject var store: FocusStore
    let initialProject: UUID?
    let onDone: () -> Void

    @State private var mode: Mode = .add
    @State private var project: UUID?
    @State private var date: Date
    @State private var hours = 0
    @State private var minutes = 30
    @State private var note = ""
    @State private var problem: String?

    init(store: FocusStore, initialProject: UUID? = nil, initialDate: Date? = nil, onDone: @escaping () -> Void) {
        self.store = store
        self.initialProject = initialProject
        self.onDone = onDone
        let now = Date()
        _project = State(initialValue: initialProject)
        _date = State(initialValue: initialDate.map { min($0, now) } ?? now)
    }

    private var availableProjects: [Project] {
        store.ledger.projects.filter { !$0.archived || $0.id == initialProject }
    }

    private var magnitude: TimeInterval {
        TimeInterval(hours * 3600 + minutes * 60)
    }

    private var signedSeconds: TimeInterval {
        mode == .add ? magnitude : -magnitude
    }

    private var currentDayTotal: TimeInterval {
        store.ledger.projectDayTotal(project, on: date, at: store.time)
    }

    private var previewDayTotal: TimeInterval {
        currentDayTotal + signedSeconds
    }

    private var validationError: String? {
        if store.recovery != nil { return L10n.needsReview }
        if magnitude == 0 { return L10n.adjustmentZeroDuration }
        if mode == .subtract && currentDayTotal < magnitude {
            return L10n.subtractExceedsTotal
        }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L10n.adjustTime)
                .font(.title2.bold())
                .padding(.horizontal, 18)
                .padding(.top, 14)

            Form {
                Picker(L10n.adjustmentMode, selection: $mode) {
                    Text(L10n.addTime).tag(Mode.add)
                    Text(L10n.subtractTime).tag(Mode.subtract)
                }
                .pickerStyle(.segmented)

                Picker(L10n.project, selection: $project) {
                    Text(L10n.unassigned).tag(nil as UUID?)
                    ForEach(availableProjects) { item in
                        Text(item.name).tag(Optional(item.id))
                    }
                }

                DatePicker(L10n.date, selection: $date, in: ...Date(), displayedComponents: .date)

                LabeledContent(L10n.duration) {
                    VStack(alignment: .trailing, spacing: 8) {
                        HStack(spacing: 6) {
                            presetButton(15)
                            presetButton(30)
                            presetButton(60)
                            presetButton(120)
                        }
                        HStack(spacing: 12) {
                            durationField(value: $hours, range: 0...23, unit: store.language.choose("h", "시간"), label: L10n.hours)
                            durationField(value: $minutes, range: 0...59, unit: store.language.choose("m", "분"), label: L10n.minutes)
                        }
                    }
                }

                TextField(L10n.note, text: $note, axis: .vertical)
                    .lineLimit(2...4)

                LabeledContent(L10n.dayTotalPreview) {
                    HStack(spacing: 6) {
                        Text(Clock.brief(currentDayTotal, language: store.language))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        Image(systemName: "arrow.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                        Text(Clock.brief(max(0, previewDayTotal), language: store.language))
                            .fontWeight(.semibold)
                            .foregroundStyle(previewDayTotal < 0 ? Color.red : (mode == .add && magnitude > 0 ? Color.orange : Color.primary))
                            .monospacedDigit()
                    }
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
                Button(L10n.apply) { apply() }
                    .pocketAction(prominent: true)
                    .keyboardShortcut(.defaultAction)
                    .disabled(validationError != nil)
            }
            .pocketActionGroup()
            .padding(16)
        }
        .frame(width: 450, height: 450)
        .onChange(of: mode) { _, _ in problem = nil }
        .onChange(of: project) { _, _ in problem = nil }
        .onChange(of: date) { _, _ in problem = nil }
        .onChange(of: hours) { _, _ in problem = nil }
        .onChange(of: minutes) { _, _ in problem = nil }
    }

    @ViewBuilder private func presetButton(_ totalMinutes: Int) -> some View {
        let active = hours * 60 + minutes == totalMinutes
        let label = Clock.brief(TimeInterval(totalMinutes * 60), language: store.language)
        if active {
            Button(label) { setDuration(totalMinutes) }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .controlSize(.small)
        } else {
            Button(label) { setDuration(totalMinutes) }
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
    }

    private func durationField(value: Binding<Int>, range: ClosedRange<Int>, unit: String, label: String) -> some View {
        let clamped = Binding<Int>(
            get: { value.wrappedValue },
            set: { value.wrappedValue = min(max($0, range.lowerBound), range.upperBound) }
        )
        return HStack(spacing: 4) {
            TextField(label, value: clamped, format: .number)
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 44)
                .accessibilityLabel(label)
            Text(unit)
                .foregroundStyle(.secondary)
            Stepper(label, value: clamped, in: range)
                .labelsHidden()
        }
    }

    private func setDuration(_ totalMinutes: Int) {
        hours = totalMinutes / 60
        minutes = totalMinutes % 60
    }

    private func apply() {
        do {
            try store.addAdjustment(project: project, date: date, seconds: signedSeconds, note: note)
            onDone()
        } catch {
            problem = error.localizedDescription
        }
    }
}
