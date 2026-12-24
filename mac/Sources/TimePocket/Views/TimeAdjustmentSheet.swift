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
    @State private var hoursText = "0"
    @State private var minutesText = "30"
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

    private var dayLength: TimeInterval {
        Calendar.current.dateInterval(of: .day, for: date)?.duration ?? TimeAdjustment.maxDuration
    }

    private var parsedDuration: TimeAdjustment.DurationParseResult {
        TimeAdjustment.parseDuration(hoursText: hoursText, minutesText: minutesText)
    }

    private var magnitude: TimeInterval? {
        if case .valid(let seconds) = parsedDuration { return seconds }
        return nil
    }

    private var signedSeconds: TimeInterval? {
        guard let magnitude else { return nil }
        return mode == .add ? magnitude : -magnitude
    }

    private var currentDayTotal: TimeInterval {
        store.ledger.projectDayTotal(project, on: date, at: store.time)
    }

    private var previewDayTotal: TimeInterval {
        guard let signedSeconds else { return currentDayTotal }
        if mode == .subtract && currentDayTotal < abs(signedSeconds) {
            return currentDayTotal + signedSeconds
        }
        return store.ledger.previewProjectDayTotal(project, on: date, adding: signedSeconds, at: store.time)
    }

    private var validationError: String? {
        if store.recovery != nil { return L10n.needsReview }
        switch parsedDuration {
        case .invalid:
            return L10n.invalidAdjustmentInput
        case .zero:
            return L10n.adjustmentZeroDuration
        case .exceedsLimit:
            return L10n.invalidAdjustmentDuration
        case .valid(let seconds):
            if mode == .subtract && currentDayTotal < seconds {
                return L10n.subtractExceedsTotal
            }
            if mode == .add && currentDayTotal + seconds > dayLength {
                return L10n.addExceedsDayLength
            }
            return nil
        }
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
                            durationField(text: $hoursText, step: 60, unit: store.language.choose("h", "시간"), label: L10n.hours)
                            durationField(text: $minutesText, step: 1, unit: store.language.choose("m", "분"), label: L10n.minutes)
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
                            .foregroundStyle(previewDayTotal < 0 || (mode == .add && previewDayTotal > dayLength) ? Color.red : (mode == .add && magnitude != nil ? Color.orange : Color.primary))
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
        .frame(width: 450, height: 460)
        .onChange(of: mode) { _, _ in problem = nil }
        .onChange(of: project) { _, _ in problem = nil }
        .onChange(of: date) { _, _ in problem = nil }
        .onChange(of: hoursText) { _, _ in problem = nil }
        .onChange(of: minutesText) { _, _ in problem = nil }
    }

    @ViewBuilder private func presetButton(_ totalMinutes: Int) -> some View {
        let active = magnitude == TimeInterval(totalMinutes * 60)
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

    private func durationField(text: Binding<String>, step: Int, unit: String, label: String) -> some View {
        HStack(spacing: 4) {
            TextField(label, text: text)
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(width: 48)
                .accessibilityLabel(label)
            Text(unit)
                .foregroundStyle(.secondary)
            Stepper(label) {
                stepDuration(by: step)
            } onDecrement: {
                stepDuration(by: -step)
            }
            .labelsHidden()
        }
    }

    private func stepDuration(by deltaMinutes: Int) {
        let currentMinutes: Int
        switch parsedDuration {
        case .valid(let seconds): currentMinutes = Int(seconds / 60)
        case .zero: currentMinutes = 0
        case .invalid, .exceedsLimit: currentMinutes = 0
        }
        let next = min(max(0, currentMinutes + deltaMinutes), 24 * 60)
        setDuration(next)
    }

    private func setDuration(_ totalMinutes: Int) {
        hoursText = String(totalMinutes / 60)
        minutesText = String(totalMinutes % 60)
    }

    private func apply() {
        guard let signedSeconds else { return }
        do {
            try store.addAdjustment(project: project, date: date, seconds: signedSeconds, note: note)
            onDone()
        } catch {
            problem = error.localizedDescription
        }
    }
}
