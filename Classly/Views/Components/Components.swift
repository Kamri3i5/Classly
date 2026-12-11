import SwiftUI
import ClasslyCore

/// Rounded card surface used across the app.
struct CardBackground: ViewModifier {
    var tint: Color? = nil
    var radius: CGFloat = Metrics.cardRadius

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
                    .overlay {
                        if let tint {
                            RoundedRectangle(cornerRadius: radius, style: .continuous)
                                .fill(LinearGradient(
                                    colors: [tint.opacity(0.20), tint.opacity(0.05)],
                                    startPoint: .topLeading, endPoint: .bottomTrailing
                                ))
                        }
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .strokeBorder((tint ?? .primary).opacity(tint == nil ? 0.06 : 0.22), lineWidth: 1)
                    }
            }
    }
}

extension View {
    func card(tint: Color? = nil, radius: CGFloat = Metrics.cardRadius) -> some View {
        modifier(CardBackground(tint: tint, radius: radius))
    }
}

/// Small all-caps status label: "NEXT CLASS".
struct KickerLabel: View {
    let text: String
    let symbol: String?
    let tint: Color

    var body: some View {
        HStack(spacing: 5) {
            if let symbol { Image(systemName: symbol).imageScale(.small) }
            Text(text)
        }
        .font(.caption.weight(.bold))
        .tracking(0.6)
        .foregroundStyle(tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(tint.opacity(0.14), in: Capsule())
    }
}

/// An SF Symbol with a short text.
struct InfoChip: View {
    let symbol: String
    let text: String

    var body: some View {
        Label {
            Text(text).lineLimit(1)
        } icon: {
            Image(systemName: symbol)
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }
}

/// A countdown the system redraws every second without recomputing the view.
struct LiveCountdown: View {
    let target: Date
    var font: Font = .system(size: 44, weight: .semibold, design: .rounded)

    var body: some View {
        let now = Date()
        Text(timerInterval: min(now, target)...max(now, target), countsDown: true)
            .font(font)
            .monospacedDigit()
            .contentTransition(.numericText(countsDown: true))
    }
}

/// Small rounded label, e.g. "Every 2 weeks" or "NOW".
struct Badge: View {
    let text: String
    var tint: Color = .secondary
    var filled = false

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .foregroundStyle(filled ? Color.white : tint)
            .background(filled ? AnyShapeStyle(tint) : AnyShapeStyle(tint.opacity(0.14)), in: Capsule())
    }
}

/// Vertical color bar at the leading edge of class rows.
struct ColorBar: View {
    let color: Color
    var faded = false

    var body: some View {
        Capsule()
            .fill(color.opacity(faded ? 0.35 : 1))
            .frame(width: 4)
    }
}
