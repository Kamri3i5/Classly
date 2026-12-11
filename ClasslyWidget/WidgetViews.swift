import WidgetKit
import SwiftUI
import ClasslyCore

// MARK: - Shared pieces

private extension ClasslyEntry {
    var tint: Color { summary.tint(useClassColors: settings.widgetUsesClassColors) }

    /// The live countdown target, if it is still ahead of this entry.
    var countdown: (label: String, target: Date)? {
        guard let label = summary.countdownLabel, let target = summary.countdownTarget, target > date else { return nil }
        return (label, target)
    }

    var room: String? { settings.widgetShowsRoom ? summary.room : nil }

    var professor: String? {
        guard settings.widgetShowsProfessor, summary.kind == .beforeClass || summary.kind == .inClass else { return nil }
        return summary.focus?.session.professor.nonEmpty
    }

    /// One line describing the rest of the day.
    var statusLine: String? {
        switch summary.kind {
        case .beforeClass:
            return snapshot.totalCount == 1 ? "Only class today" : "\(snapshot.totalCount) classes today"
        case .inClass:
            return summary.footnote
        case .freeTime:
            return "\(snapshot.remainingCount) left today"
        case .done, .freeDay:
            return settings.widgetShowsTomorrow ? summary.footnote : nil
        case .noSchedule:
            return nil
        }
    }
}

/// System-animated countdown; no timeline reload needed while it ticks.
private struct WidgetCountdown: View {
    let from: Date
    let to: Date

    var body: some View {
        Text(timerInterval: from...max(from, to), countsDown: true)
            .monospacedDigit()
            .multilineTextAlignment(.leading)
    }
}

private struct WidgetKicker: View {
    let summary: StatusSummary
    let tint: Color

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: summary.kind.symbol)
            Text(summary.kicker)
        }
        .font(.caption2.weight(.bold))
        .tracking(0.4)
        .foregroundStyle(tint)
        .lineLimit(1)
        .widgetAccentable()
    }
}

private struct DetailLine: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .frame(width: 14)
            Text(text)
                .font(.caption)
                .lineLimit(1)
        }
    }
}

private struct LiveProgress: View {
    let occurrence: Occurrence
    let tint: Color

    var body: some View {
        ProgressView(timerInterval: occurrence.start...occurrence.end, countsDown: false) {
            EmptyView()
        } currentValueLabel: {
            EmptyView()
        }
        .progressViewStyle(.linear)
        .tint(tint)
    }
}

/// Shown when there is nothing to display.
private struct EmptyWidgetContent: View {
    let entry: ClasslyEntry
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: entry.storageUnavailable ? "exclamationmark.triangle" : "calendar.badge.plus")
                .font(compact ? .title3 : .title2)
                .foregroundStyle(entry.storageUnavailable ? Color.orange : Color.accentColor)
            Spacer(minLength: 0)
            Text(entry.storageUnavailable ? "Can't read timetable" : "No classes yet")
                .font(.headline)
            Text(entry.storageUnavailable ? "Open Classly. The App Group may not be set up." : "Tap to add your timetable.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - Small

struct SmallWidgetView: View {
    let entry: ClasslyEntry

    var body: some View {
        if entry.isEmpty {
            EmptyWidgetContent(entry: entry, compact: true)
        } else {
            let summary = entry.summary
            VStack(alignment: .leading, spacing: 2) {
                WidgetKicker(summary: summary, tint: entry.tint)
                Spacer(minLength: 6)
                Text(summary.title)
                    .font(.headline)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text(summary.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 6)
                if let countdown = entry.countdown {
                    Text(countdown.label)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                    WidgetCountdown(from: entry.date, to: countdown.target)
                        .font(.system(size: 26, weight: .semibold, design: .rounded))
                        .foregroundStyle(entry.tint)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                } else if let line = entry.statusLine {
                    Text(line)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                if let current = summary.current {
                    LiveProgress(occurrence: current, tint: entry.tint)
                        .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

// MARK: - Medium

struct MediumWidgetView: View {
    let entry: ClasslyEntry

    var body: some View {
        if entry.isEmpty {
            EmptyWidgetContent(entry: entry)
        } else {
            let summary = entry.summary
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    WidgetKicker(summary: summary, tint: entry.tint)
                    Spacer(minLength: 4)
                    Text(summary.title)
                        .font(.headline)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    Text(summary.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if let countdown = entry.countdown {
                        Text(countdown.label)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                        WidgetCountdown(from: entry.date, to: countdown.target)
                            .font(.system(size: 28, weight: .semibold, design: .rounded))
                            .foregroundStyle(entry.tint)
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                VStack(alignment: .leading, spacing: 8) {
                    if let room = entry.room {
                        DetailLine(symbol: "mappin.and.ellipse", text: room)
                    }
                    if let duration = summary.durationText, summary.kind != .done, summary.kind != .freeDay {
                        DetailLine(symbol: "hourglass", text: duration)
                    }
                    if let professor = entry.professor {
                        DetailLine(symbol: "person", text: professor)
                    }
                    Spacer(minLength: 0)
                    if let current = summary.current {
                        LiveProgress(occurrence: current, tint: entry.tint)
                    }
                    if let line = entry.statusLine {
                        Text(line)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.top, 2)
            }
        }
    }
}

// MARK: - Large

struct LargeWidgetView: View {
    let entry: ClasslyEntry

    var body: some View {
        if entry.isEmpty {
            EmptyWidgetContent(entry: entry)
        } else {
            let summary = entry.summary
            let list = listContent
            VStack(alignment: .leading, spacing: 10) {
                header

                VStack(alignment: .leading, spacing: 4) {
                    WidgetKicker(summary: summary, tint: entry.tint)
                    Text(summary.title)
                        .font(.title3.weight(.bold))
                        .lineLimit(2)
                    Text(summary.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline) {
                        if let countdown = entry.countdown {
                            Text(countdown.label)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                            WidgetCountdown(from: entry.date, to: countdown.target)
                                .font(.system(size: 26, weight: .semibold, design: .rounded))
                                .foregroundStyle(entry.tint)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        if let room = entry.room, summary.kind != .done, summary.kind != .freeDay {
                            DetailLine(symbol: "mappin.and.ellipse", text: room)
                                .fixedSize()
                        }
                    }
                    if let current = summary.current {
                        LiveProgress(occurrence: current, tint: entry.tint)
                    }
                }

                Divider()

                Text(list.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                if list.rows.isEmpty {
                    Text("No upcoming classes")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 6) {
                        ForEach(list.rows.prefix(5)) { occurrence in
                            Link(destination: DeepLink.classDetail(occurrence.session.id).url) {
                                ClassRow(entry: entry, occurrence: occurrence)
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var header: some View {
        let day = entry.snapshot.day.noon(in: entry.calendar)
        return HStack(alignment: .firstTextBaseline) {
            Text(day.formatted(.dateTime.weekday(.wide)))
                .font(.headline)
            Text(day.formatted(.dateTime.month(.abbreviated).day()))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            if entry.snapshot.totalCount > 0 {
                Text("\(entry.snapshot.remainingCount) of \(entry.snapshot.totalCount) left")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Today's unfinished classes, or the next class day once today is over.
    private var listContent: (title: String, rows: [Occurrence]) {
        let remaining = entry.snapshot.remainingClasses
        if !remaining.isEmpty {
            return ("REMAINING TODAY", remaining)
        }
        if entry.settings.widgetShowsTomorrow, let later = entry.snapshot.nextClassDay {
            let label = StatusSummary.dayLabel(
                for: later.day, today: entry.snapshot.day, calendar: entry.calendar, locale: entry.formatter.locale
            )
            return (label.uppercased(), later.classes)
        }
        return ("UPCOMING", [])
    }
}

private struct ClassRow: View {
    let entry: ClasslyEntry
    let occurrence: Occurrence

    var body: some View {
        let session = occurrence.session
        let isCurrent = occurrence.contains(entry.date)
        let color = entry.settings.widgetUsesClassColors ? session.color.color : Color.accentColor
        HStack(spacing: 10) {
            Capsule()
                .fill(color)
                .frame(width: 4, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(session.trimmedTitle)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(entry.formatter.range(of: session))
                        .monospacedDigit()
                    if entry.settings.widgetShowsRoom, let room = session.room.nonEmpty {
                        Text("·")
                        Text(room).lineLimit(1)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            if isCurrent {
                Text("NOW")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(color, in: Capsule())
            } else {
                Text(TimeFormatter.duration(minutes: session.durationMinutes))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Lock Screen

struct RectangularAccessoryView: View {
    let entry: ClasslyEntry

    var body: some View {
        let summary = entry.summary
        VStack(alignment: .leading, spacing: 1) {
            Text(summary.kicker)
                .font(.caption2.weight(.bold))
                .widgetAccentable()
            Text(entry.isEmpty ? "Add your classes" : summary.title)
                .font(.headline)
                .lineLimit(1)
            if let countdown = entry.countdown {
                HStack(spacing: 4) {
                    Text(countdown.label)
                    WidgetCountdown(from: entry.date, to: countdown.target)
                }
                .font(.caption)
                .lineLimit(1)
            } else {
                Text(summary.subtitle)
                    .font(.caption)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct InlineAccessoryView: View {
    let entry: ClasslyEntry

    var body: some View {
        let summary = entry.summary
        let session = summary.focus?.session
        let text: String = {
            switch summary.kind {
            case .noSchedule: return "Add classes in Classly"
            case .beforeClass: return "\(session?.trimmedTitle ?? "Class") at \(session.map(entry.formatter.startTime(of:)) ?? "")"
            case .inClass: return "\(session?.trimmedTitle ?? "Class") until \(session.map(entry.formatter.endTime(of:)) ?? "")"
            case .freeTime: return "Free · next at \(session.map(entry.formatter.startTime(of:)) ?? "")"
            case .done: return "Done for today"
            case .freeDay: return "No classes today"
            }
        }()
        Label(text, systemImage: summary.kind.symbol)
    }
}
