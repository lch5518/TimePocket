import SwiftUI

struct FocusControls: View {
    @ObservedObject var store: FocusStore
    private var plan: Pomodoro { store.ledger.plan }

    var body: some View {
        VStack(spacing: 4) {
            if store.ledger.timers.count > 1 {
                ParallelTimersView(store: store)
            } else if let session = store.ledger.current {
                sessionHeader(session)
                digits(store.countdown ?? Clock.full(store.elapsed),
                       label: plan.enabled ? L10n.remaining : L10n.focusSession)
                HStack(spacing: 7) {
                    if plan.enabled {
                        Text(L10n.elapsed + " " + Clock.full(store.elapsed))
                        Text("·")
                    }
                    today
                }
                .font(plan.enabled ? .callout : .body)
                .foregroundStyle(.secondary).monospacedDigit().lineLimit(1).minimumScaleFactor(0.85)
                if plan.enabled {
                    HStack(spacing: 8) {
                        ProgressView(value: min(store.elapsed / plan.effectiveDuration, 1))
                            .progressViewStyle(.linear).controlSize(.small)
                            .tint(session.running ? store.ledger.tintColor(for: session.project) : Color.secondary)
                            .accessibilityLabel(L10n.focus)
                        Button {
                            store.perform { try store.extendPomodoro(for: session.project) }
                        } label: {
                            Text(L10n.extendFiveMinutes)
                                .font(.caption.weight(.medium))
                                .monospacedDigit()
                        }
                        .controlSize(.small)
                        .panelAction()
                        .help(L10n.extendFiveMinutesHelp)
                        .accessibilityIdentifier("pomodoro.extend5m")
                    }
                    .padding(.top, 4)
                }
                ActiveSessionNoteField(store: store, session: session)
                    .padding(.top, 6)
                actions {
                    Button {
                        store.perform { try store.toggle(session.project) }
                    } label: {
                        Label(session.running ? L10n.pause : L10n.resume,
                              systemImage: session.running ? "pause.fill" : "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .panelAction(prominent: !session.running)
                    .accessibilityIdentifier("session.toggle")
                    Button {
                        store.perform { try store.finish(session.project) }
                    } label: {
                        Label(L10n.finish, systemImage: "checkmark").frame(maxWidth: .infinity)
                    }
                    .panelAction(prominent: session.running)
                    .accessibilityIdentifier("session.finish")
                }
            } else if let rest = plan.rest {
                breakControls(rest)
            } else {
                Text(L10n.todayTotal).font(.subheadline).foregroundStyle(.secondary)
                digits(Clock.full(store.today.seconds), label: L10n.todayTotal, size: 36)
                Picker(L10n.timerMode, selection: Binding(get: { store.ledger.plan.enabled }, set: { enabled in
                    store.perform {
                        try store.change {
                            guard !$0.timerInUse else { throw Problem(L10n.finishFirst) }
                            $0.plan.enabled = enabled
                        }
                    }
                })) {
                    Text(L10n.stopwatch).tag(false)
                    Text(L10n.pomodoro + " · " + L10n.length(plan.focusMinutes)).tag(true)
                }
                .pickerStyle(.segmented).labelsHidden().id(store.language).padding(.top, 8)
                .accessibilityLabel(L10n.timerMode).accessibilityIdentifier("timer.mode").help(L10n.pomoHint)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4).padding(.bottom, 14)
    }

    private var today: some View {
        Text(L10n.todayTotal + " " + Clock.full(store.today.seconds)).monospacedDigit()
    }

    private func sessionHeader(_ session: Session) -> some View {
        HStack(spacing: 6) {
            Image(systemName: session.running ? "circle.fill" : "pause.fill")
                .font(.system(size: 8))
                .foregroundStyle(session.running ? store.ledger.tintColor(for: session.project) : Color.secondary)
                .accessibilityHidden(true)
            Text(store.ledger.name(session.project)).lineLimit(1).fontWeight(.semibold)
            Text(session.pause?.label ?? (plan.enabled ? L10n.focus : L10n.running))
                .foregroundStyle(.secondary).fixedSize()
            if plan.enabled { Text(plan.roundLabel).monospacedDigit().fixedSize() }
            if session.running {
                ShiftStartMenu(store: store, project: session.project)
            }
        }
    }

    private func digits(_ value: String, label: String, size: CGFloat = 46) -> some View {
        Text(value).font(.system(size: size, weight: .semibold, design: .rounded))
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            .accessibilityLabel(label).accessibilityValue(value)
    }

    @ViewBuilder private func breakControls(_ rest: Pomodoro.Rest) -> some View {
        Label(store.ready ? L10n.restOver : (rest.isLong ? L10n.longBreak : L10n.shortBreak),
              systemImage: store.ready ? "checkmark.circle" : "cup.and.saucer.fill").font(.headline)
        if store.ready {
            Text(L10n.focus + " " + plan.roundLabel + "  ·  " + L10n.length(plan.focusMinutes))
                .font(.title2).fontWeight(.medium).padding(.vertical, 10)
        } else if let remaining = store.countdown {
            digits(remaining, label: L10n.remaining)
        }
        HStack(spacing: 8) {
            Text(store.ledger.name(rest.project)).lineLimit(1)
            Text("·")
            today.fixedSize()
        }.foregroundStyle(.secondary)
        actions {
            Button { store.perform { try store.finish(rest.project) } } label: {
                Text(L10n.endCycle).frame(maxWidth: .infinity)
            }.panelAction()
            Button { store.perform { try store.select(rest.project) } } label: {
                Text(store.ready ? L10n.nextFocus : L10n.skipBreak).frame(maxWidth: .infinity)
            }.panelAction(prominent: true)
        }
        Button {
            store.perform { try store.absorbBreakIntoFocus(for: rest.project) }
        } label: {
            Label(L10n.absorbBreakContinue, systemImage: "clock.arrow.circlepath")
                .font(.callout.weight(.medium))
                .frame(maxWidth: .infinity)
        }
        .controlSize(.regular)
        .panelAction()
        .padding(.top, 4)
        .help(L10n.absorbBreakHelp)
        .accessibilityIdentifier("pomodoro.absorbBreak")
    }

    private func actions<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 10, content: content)
            .font(.body.weight(.medium)).lineLimit(1).minimumScaleFactor(0.85)
            .controlSize(.large).buttonBorderShape(.capsule)
            .pocketActionGroup().padding(.top, 10)
    }
}

struct ShiftStartMenu: View {
    @ObservedObject var store: FocusStore
    let project: UUID?
    var compact: Bool = false

    private static let presets = [5, 10, 15, 30]

    var body: some View {
        Menu {
            Section(L10n.startedEarlier) {
                ForEach(Self.presets, id: \.self) { minutes in
                    Button(L10n.minutesEarlier(minutes)) {
                        store.perform {
                            try store.shiftRunningStart(for: project, by: TimeInterval(minutes * 60))
                        }
                    }
                }
            }
        } label: {
            Label(L10n.startedEarlier, systemImage: "clock.arrow.circlepath")
                .labelStyle(.iconOnly)
                .font(compact ? .body : .callout)
                .foregroundStyle(.secondary)
                .frame(width: compact ? 30 : 24, height: compact ? 32 : 24)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(L10n.startedEarlier)
        .accessibilityLabel(L10n.startedEarlier)
        .accessibilityIdentifier("session.shiftStart")
    }
}

struct ActiveSessionNoteField: View {
    @ObservedObject var store: FocusStore
    let session: Session
    var compact: Bool = false
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "note.text")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(
                L10n.activeNotePlaceholder,
                text: Binding(
                    get: { store.draftNote(for: session) },
                    set: { store.stageNote($0, for: session) }
                )
            )
            .textFieldStyle(.plain)
            .font(compact ? .caption : .callout)
            .focused($focused)
            .onSubmit {
                store.flushStagedNote(for: session)
                focused = false
            }
            .onChange(of: focused) { _, isFocused in
                if !isFocused {
                    store.flushStagedNote(for: session)
                }
            }
            .accessibilityLabel(L10n.note)
        }
        .padding(.horizontal, compact ? 6 : 8)
        .padding(.vertical, compact ? 3 : 5)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}
