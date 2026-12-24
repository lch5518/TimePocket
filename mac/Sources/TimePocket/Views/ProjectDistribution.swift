import SwiftUI
import Charts

struct ProjectDistribution: View {
    let ledger: Ledger
    let totals: Totals
    let language: AppLanguage
    @Binding var scope: HistoryScope

    private struct Share: Identifiable {
        let id: UUID?
        let name: String
        let seconds: TimeInterval
        let color: Color
    }

    private var shares: [Share] {
        totals.byProject.sorted { a, b in
            if a.value != b.value { return a.value > b.value }
            return ledger.name(a.key) < ledger.name(b.key)
        }.map { pair in
            Share(id: pair.key, name: ledger.name(pair.key), seconds: pair.value, color: ledger.tintColor(for: pair.key))
        }
    }

    var body: some View {
        let projects = shares
        GeometryReader { card in
            let maxLegendRows = max(3, Int((card.size.height - 152) / 22))
            let legendHeight = CGFloat(min(projects.count, maxLegendRows)) * 22
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(language.choose("Project share", "프로젝트 비중")).font(.headline)
                    if totals.projectSeconds > totals.seconds + 0.01 {
                        Image(systemName: "info.circle").foregroundStyle(.secondary).help(L10n.overlapHint)
                    }
                }
                GeometryReader { proxy in
                    let diameter = min(proxy.size.width, proxy.size.height)
                    ZStack {
                        if projects.isEmpty {
                            Circle().strokeBorder(Color.primary.opacity(0.10), lineWidth: 16)
                        } else {
                            Chart(projects) { item in
                                SectorMark(angle: .value(L10n.byProject, item.seconds),
                                           innerRadius: .ratio(0.76), angularInset: projects.count == 1 ? 0 : 1.2)
                                    .cornerRadius(3)
                                    .foregroundStyle(item.color)
                                    .opacity(scope.includes(item.id) ? 1 : 0.24)
                                    .accessibilityLabel(item.name)
                                    .accessibilityValue(percentage(item.seconds))
                            }.chartLegend(.hidden)
                        }
                        center.frame(width: diameter * 0.64).allowsHitTesting(false)
                    }.frame(width: proxy.size.width, height: proxy.size.height)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                if !projects.isEmpty {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(projects) { item in
                                Button {
                                    let project = HistoryScope.project(item.id)
                                    scope = scope == project ? .all : project
                                } label: {
                                    HStack(spacing: 6) {
                                        Circle().fill(item.color).frame(width: 8, height: 8)
                                        Text(item.name).lineLimit(1)
                                        if scope == .project(item.id) {
                                            Image(systemName: "checkmark").font(.caption)
                                        }
                                        Spacer(minLength: 0)
                                        Text(Clock.brief(item.seconds, language: language))
                                            .foregroundStyle(.secondary).fixedSize()
                                        Text(percentage(item.seconds)).fontWeight(.medium).frame(width: 40, alignment: .trailing)
                                    }.font(.callout).monospacedDigit().frame(height: 22).contentShape(Rectangle())
                                }.buttonStyle(.plain).help(item.name + " · " + Clock.full(item.seconds))
                                    .accessibilityAddTraits(scope == .project(item.id) ? .isSelected : [])
                            }
                        }
                    }.frame(height: legendHeight).scrollBounceBehavior(.basedOnSize)
                }
            }
            .frame(width: card.size.width, height: card.size.height, alignment: .topLeading)
        }
    }

    @ViewBuilder private var center: some View {
        VStack(spacing: 2) {
            switch scope {
            case .all:
                Text(Clock.brief(totals.projectSeconds, language: language))
                Text(totals.projectSeconds > totals.seconds + 0.01 ? L10n.projectHours : L10n.all).font(.caption).foregroundStyle(.secondary)
            case .project(let id):
                Text(percentage(totals.byProject[id] ?? 0))
                Text(ledger.name(id)).font(.caption).foregroundStyle(.secondary)
            }
        }.font(.system(size: 18, weight: .semibold, design: .rounded))
            .lineLimit(1).minimumScaleFactor(0.48)
    }

    private func percentage(_ seconds: TimeInterval) -> String {
        let fraction = totals.projectSeconds > 0 ? seconds / totals.projectSeconds : 0
        return fraction.formatted(.percent.precision(.fractionLength(0)).locale(language.locale))
    }
}
