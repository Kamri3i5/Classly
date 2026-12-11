import WidgetKit
import SwiftUI
import ClasslyCore

@main
struct ClasslyWidgetBundle: WidgetBundle {
    var body: some Widget {
        ClasslyWidget()
    }
}

struct ClasslyWidget: Widget {
    static let kind = "ClasslyNextClass"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: ClasslyTimelineProvider()) { entry in
            ClasslyWidgetView(entry: entry)
        }
        .configurationDisplayName("Next Class")
        .description("Your current or next class, with a live countdown.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
    }
}

/// Picks the layout for the widget family.
struct ClasslyWidgetView: View {
    let entry: ClasslyEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch family {
            case .systemSmall: SmallWidgetView(entry: entry)
            case .systemMedium: MediumWidgetView(entry: entry)
            case .systemLarge: LargeWidgetView(entry: entry)
            case .accessoryRectangular: RectangularAccessoryView(entry: entry)
            case .accessoryInline: InlineAccessoryView(entry: entry)
            default: SmallWidgetView(entry: entry)
            }
        }
        .widgetURL(entry.deepLink)
        .containerBackground(for: .widget) {
            WidgetBackground(entry: entry, family: family)
        }
    }
}

private struct WidgetBackground: View {
    let entry: ClasslyEntry
    let family: WidgetFamily

    var body: some View {
        switch family {
        case .accessoryRectangular, .accessoryInline, .accessoryCircular:
            Color.clear
        default:
            let tint = entry.summary.tint(useClassColors: entry.settings.widgetUsesClassColors)
            ZStack {
                Color(.systemBackground)
                LinearGradient(
                    colors: [tint.opacity(0.22), tint.opacity(0.04)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
    }
}
