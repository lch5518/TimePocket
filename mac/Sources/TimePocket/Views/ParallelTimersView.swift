import SwiftUI

struct ParallelTimersView: View {
    @ObservedObject var store: FocusStore

    var body: some View {
        let ledger = store.ledger
        // Keep controls stationary when pausing or promoting a different timer.
        let positions = Dictionary(uniqueKeysWithValues: ledger.projects.enumerated().map { ($1.id, $0) })
        let timers = ledger.timers.sorted {
            ($0.project.flatMap { positions[$0] } ?? Int.max) < ($1.project.flatMap { positions[$0] } ?? Int.max)
        }
        VStack(spacing: 8) {
            HStack {
                Text(L10n.runningCount(ledger.runningCount)).font(.headline)
                Spacer()
                Text(L10n.todayTotal + " " + Clock.full(store.today.seconds))
                    .font(.callout).monospacedDigit().foregroundStyle(.secondary).help(L10n.overlapHint)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(timers) { timer in
                            row(timer).id(HistoryScope.project(timer.project))
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: CGFloat(min(3, timers.count)) * 80 - 4)
                .onChange(of: timers.map(\.project)) { before, after in
                    if let new = after.first(where: { !before.contains($0) }) {
                        proxy.scrollTo(HistoryScope.project(new))
                    }
                }
            }
        }
    }

    private func row(_ timer: ProjectTimer) -> some View {
        let name = store.ledger.name(timer.project)
        let plan = store.ledger.plan
        let resting = timer.rest != nil
        let restReady = timer.rest.map { store.now >= $0.end } ?? false
        let resume = timer.rest.map { $0.end > store.now ? L10n.skipBreak : L10n.nextFocus } ?? L10n.resume
        let toggleTitle = timer.running ? L10n.pause : resume
        let finishTitle = resting ? L10n.endCycle : L10n.finish
        let symbol = resting ? (restReady ? "checkmark.circle.fill" : "cup.and.saucer.fill") : (timer.running ? "flame.fill" : "pause.fill")
        let tint = store.ledger.tintColor(for: timer.project)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 7) {
                Image(systemName: symbol).foregroundStyle(timer.running ? tint : Color.secondary)
                    .frame(width: 16).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text(name).lineLimit(1).help(name)
                        if plan.enabled {
                            Text("\(timer.completed + 1)/\(plan.rounds)").font(.caption2).foregroundStyle(.secondary).fixedSize()
                        }
                    }.font(.callout)
                    Text(timer.clock(at: store.time, plan: plan))
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
                        .foregroundStyle(timer.running ? Color.primary : Color.secondary)
                }
                Spacer(minLength: 0)
                if plan.enabled && timer.session != nil {
                    Button {
                        store.perform { try store.extendPomodoro(for: timer.project) }
                    } label: {
                        Text(L10n.extendFiveMinutes)
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                    }
                    .controlSize(.small)
                    .panelAction()
                    .accessibilityLabel(name + " · " + L10n.extendFiveMinutesHelp)
                    .help(L10n.extendFiveMinutesHelp)
                }
                HStack(spacing: 0) {
                    if timer.running {
                        ShiftStartMenu(store: store, project: timer.project, compact: true)
                        Divider().frame(height: 14)
                    }
                    Button { store.perform { try store.toggle(timer.project) } } label: {
                        Label(toggleTitle, systemImage: timer.running ? "pause.fill" : "play.fill")
                            .frame(width: 34, height: 32).contentShape(Rectangle())
                    }.accessibilityLabel(name + " · " + toggleTitle).help(toggleTitle)
                    Divider().frame(height: 14)
                    Button { store.perform { try store.finish(timer.project) } } label: {
                        Label(finishTitle, systemImage: "checkmark")
                            .frame(width: 34, height: 32).contentShape(Rectangle())
                    }.accessibilityLabel(name + " · " + finishTitle).help(finishTitle)
                }.labelStyle(.iconOnly).pocketNavigation()
            }
            if let session = timer.session {
                ActiveSessionNoteField(store: store, session: session, compact: true)
            } else if plan.enabled && timer.rest != nil {
                Button {
                    store.perform { try store.absorbBreakIntoFocus(for: timer.project) }
                } label: {
                    Label(L10n.absorbBreakContinue, systemImage: "clock.arrow.circlepath")
                        .font(.caption.weight(.medium))
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.small)
                .panelAction()
                .accessibilityLabel(name + " · " + L10n.absorbBreakContinue)
                .help(L10n.absorbBreakHelp)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .frame(minHeight: 76)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 9))
        .contextMenu {
            if plan.enabled && timer.session != nil {
                Button(L10n.extendFiveMinutesHelp, systemImage: "clock.badge.plus") {
                    store.perform { try store.extendPomodoro(for: timer.project) }
                }
            }
            if plan.enabled && timer.rest != nil {
                Button(L10n.absorbBreakContinue, systemImage: "clock.arrow.circlepath") {
                    store.perform { try store.absorbBreakIntoFocus(for: timer.project) }
                }
            }
        }
    }
}
