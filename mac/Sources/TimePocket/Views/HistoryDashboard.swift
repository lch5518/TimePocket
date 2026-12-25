import SwiftUI

struct HistoryDashboard: View {
    let data: FocusHistory
    let language: AppLanguage
    let period: Period
    @Binding var scope: HistoryScope
    let ledger: Ledger
    let time: Date
    let canEdit: Bool
    var accentColor: Color = .orange
    let selectDay: (Date) -> Void
    let review: () -> Void
    let edit: (Session) -> Void

    private var projectName: String {
        if case .project(let id) = scope { return ledger.name(id) }
        return language.choose("Focus time", "몰입 시간")
    }

    private var weeklyTargetProgress: WeeklyTargetProgress? {
        guard period == .week,
              case .project(let id?) = scope,
              let goalMinutes = ledger.projects.first(where: { $0.id == id })?.weeklyGoalMinutes else {
            return nil
        }
        return WeeklyTargetProgress(trackedSeconds: data.totals.seconds, goalMinutes: goalMinutes)
    }

    var body: some View {
        GeometryReader { proxy in
            let width = min(1360, proxy.size.width - 40)
            let upper = max(300, (proxy.size.height - 32) * 0.54)
            let lower = max(248, proxy.size.height - 32 - upper)
            let side = min(450, max(222, width * 0.35))
            ScrollView {
                VStack(spacing: 12) {
                    if width >= 542 {
                        HStack(spacing: 12) {
                            overview.frame(width: side)
                            charts
                        }.frame(height: upper)
                        HStack(spacing: 12) {
                            distribution.frame(width: side)
                            recentSessions
                        }.frame(height: lower)
                    } else {
                        overview.frame(height: weeklyTargetProgress == nil ? 280 : 316)
                        charts.frame(height: 340)
                        distribution.frame(height: 282)
                        recentSessions.frame(height: 270)
                    }
                }
                .frame(maxWidth: 1360).frame(maxWidth: .infinity)
                .padding(.horizontal, 20).padding(.bottom, 20)
            }.scrollBounceBehavior(.basedOnSize)
        }
    }

    private var overview: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "flame.fill").foregroundStyle(accentColor)
                Text(projectName).lineLimit(1).help(projectName)
                Spacer(minLength: 0)
            }.font(.headline)
            Spacer(minLength: 8)
            Text(brief(data.totals.seconds))
                .font(.system(size: 44, weight: .bold, design: .rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.54).help(Clock.full(data.totals.seconds))
            if data.hasPriorHistory, let baseline = data.isPartialPeriod ? data.previousPace : data.previous {
                comparison(baseline, partial: data.isPartialPeriod).padding(.top, 6)
            }
            if let target = weeklyTargetProgress {
                weeklyTargetRow(target).padding(.top, 10)
            }
            Spacer(minLength: 10)
            Divider()
            HStack(spacing: 6) {
                metric(language.choose("Sessions", "몰입 횟수"),
                       language.choose("\(data.totals.count)", "\(data.totals.count)회"))
                Divider().frame(height: 28)
                metric(language.choose("Avg. session", "평균 몰입 시간"), brief(data.average))
            }.padding(.vertical, 14)
            Divider()
            HStack {
                Text(language.choose("All time", "전체 누적")).foregroundStyle(.secondary)
                Spacer()
                Text(brief(data.lifetime)).fontWeight(.semibold).monospacedDigit().help(Clock.full(data.lifetime))
            }.lineLimit(1).minimumScaleFactor(0.8).padding(.top, 12)
        }.historyCard()
    }

    private func weeklyTargetRow(_ progress: WeeklyTargetProgress) -> some View {
        VStack(spacing: 5) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.09))
                    if progress.clampedRatio > 0 {
                        Capsule()
                            .fill(accentColor)
                            .frame(width: max(4, geo.size.width * progress.clampedRatio))
                    }
                }
            }
            .frame(height: 5)
            Text(L10n.weeklyTargetProgress(progress, language: language))
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L10n.weeklyTarget + ", " + L10n.weeklyTargetProgress(progress, language: language))
    }

    private func metric(_ label: String, _ value: String) -> some View {
        VStack(spacing: 5) {
            Text(label).font(.callout).foregroundStyle(.secondary)
            Text(value).font(.system(size: 17, weight: .semibold, design: .rounded)).monospacedDigit()
        }.lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
    }

    private func comparison(_ previous: TimeInterval, partial: Bool) -> some View {
        let difference = Int(data.totals.seconds) - Int(previous)
        let label: String
        switch period {
        case .day:
            label = partial
                ? language.choose("vs. yesterday to now", "어제 동시간 대비")
                : language.choose("vs. previous day", "전날 대비")
        case .week:
            label = partial
                ? language.choose("vs. last week to now", "지난주 동시간 대비")
                : language.choose("vs. previous week", "지난주 대비")
        case .month:
            label = partial
                ? language.choose("vs. last month to now", "지난달 동시간 대비")
                : language.choose("vs. previous month", "지난달 대비")
        case .all:
            label = ""
        }
        let delta = (difference > 0 ? "+" : difference < 0 ? "−" : "") + brief(Double(abs(difference)))
        return HStack(spacing: 6) {
            if language == .korean { Text(label) }
            Text(delta).fontWeight(.semibold)
                .foregroundStyle(difference > 0 ? accentColor : Color.secondary)
            if language == .english { Text(label) }
        }.foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.78)
            .help(label + " · " + Clock.full(previous))
    }

    private var charts: some View {
        VStack(spacing: 12) {
            ActivityCalendar(days: data.days, language: language,
                             selected: period == .day ? data.range.start : nil, tint: accentColor, select: selectDay)
                .historyCard(padding: 14)
            FocusTrend(days: Array(data.days.suffix(FocusHistory.trendDays)), language: language,
                       range: data.range, tint: accentColor, select: selectDay)
                .historyCard(padding: 14)
        }
    }

    private var distribution: some View {
        ProjectDistribution(ledger: ledger, totals: data.allProjects, language: language, scope: $scope)
            .historyCard()
    }

    private var recentSessions: some View {
        let hasActivity = !data.rows.isEmpty || !data.adjustmentRows.isEmpty
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(data.rows.isEmpty && !data.adjustmentRows.isEmpty
                     ? L10n.manualAdjustments
                     : language.choose("Recent sessions", "최근 몰입")).font(.headline)
                Spacer()
                Button(action: review) {
                    HStack(spacing: 4) {
                        Text(language.choose("See all", "전체 보기"))
                        Image(systemName: "chevron.right").font(.caption)
                    }
                }.buttonStyle(.plain).foregroundStyle(.secondary).disabled(!hasActivity)
            }.padding(.bottom, 8)
            if !hasActivity {
                VStack(spacing: 10) {
                    Image(systemName: "clock").font(.system(size: 28, weight: .light))
                    Text(L10n.noRecords).font(.body)
                }.foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if !data.rows.isEmpty {
                GeometryReader { proxy in
                    let count = max(1, Int(proxy.size.height / 48))
                    VStack(spacing: 0) {
                        ForEach(data.rows.prefix(count)) { row in
                            if row.id != data.rows.first?.id { Divider() }
                            recent(row).frame(height: min(64, proxy.size.height / CGFloat(count) - 1))
                        }
                    }
                }
            } else {
                GeometryReader { proxy in
                    let count = max(1, Int(proxy.size.height / 48))
                    VStack(spacing: 0) {
                        ForEach(data.adjustmentRows.prefix(count)) { item in
                            if item.id != data.adjustmentRows.first?.id { Divider() }
                            recentAdjustment(item).frame(height: min(64, proxy.size.height / CGFloat(count) - 1))
                        }
                    }
                }
            }
        }.historyCard()
    }

    private func recentAdjustment(_ item: TimeAdjustment) -> some View {
        let date = item.date.formatted(.dateTime.month(.abbreviated).day().locale(language.locale))
        let signed = L10n.signedDuration(item.seconds, language: language)
        return Button(action: review) {
            HStack(spacing: 10) {
                Image(systemName: "clock.badge.plus")
                    .foregroundStyle(item.project == nil ? Color.secondary : ledger.tintColor(for: item.project))
                    .frame(width: 16)
                VStack(alignment: .leading, spacing: 3) {
                    Text(ledger.name(item.project)).lineLimit(1).fontWeight(.medium)
                    Text(date).lineLimit(1).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if !item.note.isEmpty { Image(systemName: "note.text").foregroundStyle(.secondary).help(item.note) }
                Text(signed)
                    .fontWeight(.medium)
                    .foregroundStyle(item.seconds > 0 ? Color.orange : Color.secondary)
                    .monospacedDigit()
                    .fixedSize()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }.frame(maxHeight: .infinity).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(ledger.name(item.project) + " · " + date + " · " + signed)
            .help(L10n.viewHistory)
    }

    private func recent(_ row: Session) -> some View {
        let active = ledger.activeSessions.contains { $0.id == row.id }
        let date = row.spans[0].start.formatted(.dateTime.month(.abbreviated).day().hour().minute().locale(language.locale))
        let duration = Clock.full(row.seconds(at: time, in: data.range))
        return Button {
            if active { review() } else { edit(row) }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: active ? (row.running ? "waveform" : "pause.fill") : "clock")
                    .foregroundStyle(active && row.running ? ledger.tintColor(for: row.project) : Color.secondary).frame(width: 16)
                VStack(alignment: .leading, spacing: 3) {
                    Text(ledger.name(row.project)).lineLimit(1).fontWeight(.medium)
                    Text(date).lineLimit(1).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if !row.note.isEmpty { Image(systemName: "note.text").foregroundStyle(.secondary).help(row.note) }
                Text(duration).fontWeight(.medium).monospacedDigit().fixedSize()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }.frame(maxHeight: .infinity).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(ledger.name(row.project) + " · " + date + " · " + duration)
            .help(active ? L10n.viewHistory : L10n.editRecord)
            .disabled(!active && !canEdit)
    }

    private func brief(_ value: TimeInterval) -> String { Clock.brief(value, language: language) }
}

private extension View {
    func historyCard(padding: CGFloat = 18) -> some View {
        modifier(HistoryCard(padding: padding))
    }
}

private struct HistoryCard: ViewModifier {
    @Environment(\.colorScheme) private var appearance
    @Environment(\.colorSchemeContrast) private var contrast
    let padding: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(padding)
            .background(appearance == .dark ? Color.primary.opacity(0.042) : Color(nsColor: .controlBackgroundColor), in: shape)
            .overlay { shape.strokeBorder(Color.primary.opacity(contrast == .increased ? 0.38 : 0.07)).allowsHitTesting(false) }
    }
}
