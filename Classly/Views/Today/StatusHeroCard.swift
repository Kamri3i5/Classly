import SwiftUI
import ClasslyCore

/// The large card at the top of Today: what is happening now and what comes next.
struct StatusHeroCard: View {
    let summary: StatusSummary
    let now: Date
    let formatter: TimeFormatter
    var onTapClass: (UUID) -> Void = { _ in }

    var body: some View {
        let tint = summary.tint()
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                KickerLabel(text: summary.kicker, symbol: summary.kind.symbol, tint: tint)
                Spacer()
                if let room = summary.room, summary.kind != .done, summary.kind != .freeDay {
                    InfoChip(symbol: "mappin.and.ellipse", text: room)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(summary.title)
                    .font(.title2.weight(.bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text(summary.subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            if let label = summary.countdownLabel, let target = summary.countdownTarget, target > now {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label.uppercased())
                        .font(.caption2.weight(.semibold))
                        .tracking(0.5)
                        .foregroundStyle(.secondary)
                    LiveCountdown(target: target)
                        .foregroundStyle(tint)
                }
            }

            if let current = summary.current {
                ProgressView(timerInterval: current.start...current.end, countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .tint(tint)
            }

            footer
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(tint: tint)
        .contentShape(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
        .onTapGesture {
            if let id = summary.focus?.session.id { onTapClass(id) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(summary.sentence(at: now))
        .animation(.smooth, value: summary.kind)
    }

    private struct FooterItem: Identifiable {
        let symbol: String
        let text: String
        var id: String { symbol }
    }

    private var footerItems: [FooterItem] {
        var result: [FooterItem] = []
        let showsClassDetails = summary.kind == .beforeClass || summary.kind == .inClass || summary.kind == .freeTime
        if let duration = summary.durationText, showsClassDetails {
            result.append(FooterItem(symbol: "hourglass", text: duration))
        }
        if let professor = summary.focus?.session.professor.nonEmpty, showsClassDetails {
            result.append(FooterItem(symbol: "person", text: professor))
        }
        return result
    }

    @ViewBuilder
    private var footer: some View {
        let items = footerItems

        if !items.isEmpty || summary.footnote != nil {
            Divider().opacity(0.5)
            VStack(alignment: .leading, spacing: 6) {
                if !items.isEmpty {
                    HStack(spacing: 16) {
                        ForEach(items) { item in InfoChip(symbol: item.symbol, text: item.text) }
                    }
                }
                if let footnote = summary.footnote {
                    InfoChip(symbol: "arrow.turn.down.right", text: footnote)
                }
            }
        }
    }
}
