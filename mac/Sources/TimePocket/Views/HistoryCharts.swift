import SwiftUI

private extension FocusDay {
    func label(_ language: AppLanguage) -> String {
        let stamp = date.formatted(.dateTime.month(.abbreviated).day().locale(language.locale))
        return stamp + "  ·  " + Clock.brief(seconds, language: language)
    }
}

struct ActivityCalendar: View {
    let days: [FocusDay]
    let language: AppLanguage
    let selected: Date?
    var tint: Color = .orange
    let select: (Date) -> Void
    @State private var hovered: Date?

    var body: some View {
        let peak = max(days.map(\.seconds).max() ?? 0, 1)
        VStack(spacing: 5) {
            HStack {
                Text(language.choose("Activity", "몰입 캘린더")).font(.headline).foregroundStyle(.primary)
                Spacer(minLength: 0)
                if let day = days.first(where: { $0.date == hovered }) {
                    Text(day.label(language))
                } else {
                    Text(language.choose("26 weeks", "최근 26주"))
                    HStack(spacing: 3) {
                        ForEach(0..<5) { n in
                            RoundedRectangle(cornerRadius: 2)
                                .fill(tone(n)).frame(width: 9, height: 9)
                        }
                    }.accessibilityHidden(true)
                }
            }.font(.caption).foregroundStyle(.secondary)
                .frame(height: 16)
            HStack(alignment: .bottom, spacing: 6) {
                VStack(spacing: 2) {
                    ForEach(0..<7) { index in
                        Text(weekday(index)).frame(maxHeight: .infinity)
                    }
                }.font(.system(size: 9)).foregroundStyle(.secondary).frame(width: 21)
                    .padding(.top, 15).accessibilityHidden(true)
                HStack(spacing: 3) {
                    ForEach(0..<FocusHistory.weekCount, id: \.self) { week in
                        VStack(spacing: 2) {
                            Color.clear.frame(height: 13)
                                .overlay(alignment: .leading) { monthLabel(week) }
                            ForEach(0..<7) { weekday in
                                let index = 7 * week + weekday
                                if index < days.count {
                                    cell(days[index], peak: peak)
                                } else {
                                    Color.clear
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func weekday(_ index: Int) -> String {
        guard index % 2 == 0 else { return "" }
        return language == .english ? ["Mon","Wed","Fri","Sun"][index/2] : ["월","수","금","일"][index/2]
    }

    @ViewBuilder private func monthLabel(_ week: Int) -> some View {
        let day = days[week * 7].date
        if week < FocusHistory.weekCount - 1 && Calendar.current.component(.day, from: day) <= 7 {
            Text(day.formatted(.dateTime.month(.abbreviated).locale(language.locale)))
                .font(.system(size: 10)).foregroundStyle(.secondary).fixedSize()
        }
    }

    private func tone(_ level: Int) -> Color {
        level == 0 ? Color.primary.opacity(0.085) : tint.opacity(0.1 + Double(level) * 0.225)
    }

    private func cell(_ day: FocusDay, peak: TimeInterval) -> some View {
        let level = day.seconds == 0 ? 0 : max(1, Int(ceil(4 * day.seconds / peak)))
        let shape = RoundedRectangle(cornerRadius: 2.5, style: .continuous)
        return Button { select(day.date) } label: {
            shape.fill(tone(level))
                .overlay {
                    if selected == day.date || hovered == day.date {
                        shape.strokeBorder(Color.primary, lineWidth: 1.5)
                    }
                }.contentShape(Rectangle())
        }.buttonStyle(.plain).focusable(false)
            .accessibilityLabel(day.label(language))
            .onHover { over in
                if over { hovered = day.date } else if hovered == day.date { hovered = nil }
            }
    }
}

struct FocusTrend: View {
    let days: [FocusDay]
    let language: AppLanguage
    let range: DateInterval
    var tint: Color = .orange
    let select: (Date) -> Void
    @State private var hovered: Date?

    private var upperBound: Double {
        let peak = days.map(\.seconds).max() ?? 0
        let step: Double = peak > 7200 ? 3600 : peak > 600 ? 600 : peak > 60 ? 60 : 10
        return peak == 0 ? 3600 : ceil(peak / step) * step
    }

    var body: some View {
        let limit = upperBound
        VStack(spacing: 9) {
            HStack {
                Text(language.choose("Daily focus", "일별 몰입 시간")).font(.headline)
                Spacer(minLength: 0)
                Text(days.first { $0.date == hovered }?.label(language) ?? language.choose("Last 28 days", "최근 28일"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 7) {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(Clock.brief(limit, language: language))
                    Spacer()
                    Text(Clock.brief(limit / 2, language: language))
                    Spacer()
                    Text("0")
                }.font(.system(size: 10)).foregroundStyle(.secondary).fixedSize(horizontal: true, vertical: false)
                    .padding(.bottom, 16).accessibilityHidden(true)
                VStack(spacing: 4) {
                    GeometryReader { geo in
                        ZStack(alignment: .bottom) {
                            VStack {
                                Divider()
                                Spacer()
                                Divider()
                                Spacer()
                                Divider()
                            }.opacity(0.75)
                            HStack(alignment: .bottom, spacing: 3) {
                                ForEach(days) { day in
                                    bar(day, height: geo.size.height * day.seconds / limit)
                                }
                            }
                        }
                    }
                    HStack(spacing: 0) {
                        ForEach([0, 7, 14, 21, 27], id: \.self) { index in
                            if index > 0 { Spacer(minLength: 0) }
                            Text(days[index].date.formatted(.dateTime.month(.abbreviated).day().locale(language.locale)))
                        }
                    }.font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                        .frame(height: 12).accessibilityHidden(true)
                }
            }
        }
    }

    private func bar(_ day: FocusDay, height: CGFloat) -> some View {
        let selected = day.date >= range.start && day.date < range.end
        let over = day.date == hovered
        return Button { select(day.date) } label: {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(tint.opacity(over || selected ? 1 : 0.48))
                .frame(height: day.seconds > 0 ? max(2, height) : 0)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .background(Color.primary.opacity(over ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 3))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).focusable(false)
            .accessibilityLabel(day.label(language))
            .onHover { over in
                if over { hovered = day.date } else if hovered == day.date { hovered = nil }
            }
    }
}
