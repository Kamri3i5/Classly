import SwiftUI
import ClasslyCore

struct TodayView: View {
    @Environment(ScheduleStore.self) private var store
    @Environment(AppRouter.self) private var router

    var body: some View {
        NavigationStack {
            // Re-evaluates the schedule at every minute boundary; class times are
            // whole minutes, so status changes appear exactly on time. Seconds in
            // the countdown are drawn by the system timer text.
            TimelineView(.everyMinute) { context in
                let now = max(context.date, Date())
                let snapshot = store.snapshot(at: now)
                let summary = store.summary(for: snapshot)

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        TodayHeader(snapshot: snapshot, calendar: store.calendar)

                        if store.sessions.isEmpty {
                            EmptyScheduleView(
                                onAdd: { router.present(.editor(.add(nil))) },
                                onSample: { withAnimation(.smooth) { store.loadSampleWeek() } }
                            )
                        } else {
                            StatusHeroCard(summary: summary, now: now, formatter: store.formatter) { id in
                                router.present(.detail(id))
                            }

                            if snapshot.totalCount > 0 {
                                DayStatsRow(snapshot: snapshot)
                            }

                            todaySchedule(snapshot: snapshot, now: now)

                            if snapshot.remainingCount == 0, let later = snapshot.nextClassDay {
                                laterSchedule(day: later.day, classes: later.classes, snapshot: snapshot, now: now)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 32)
                    .animation(.smooth, value: snapshot.classes.map(\.id))
                }
                .scrollIndicators(.hidden)
                .background(Color(.systemGroupedBackground).ignoresSafeArea())
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        router.present(.editor(.add(Weekday(date: Date(), calendar: store.calendar))))
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title2)
                            .symbolRenderingMode(.hierarchical)
                    }
                    .accessibilityLabel("Add class")
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
    }

    @ViewBuilder
    private func todaySchedule(snapshot: DaySnapshot, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Today's schedule", trailing: snapshot.totalCount == 0 ? nil : "\(snapshot.totalCount) classes")

            if snapshot.classes.isEmpty {
                Text("No classes today.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18)
                    .card(radius: Metrics.rowRadius)
            } else {
                ForEach(snapshot.classes) { occurrence in
                    OccurrenceCard(
                        occurrence: occurrence,
                        phase: snapshot.phase(of: occurrence),
                        now: now,
                        formatter: store.formatter
                    )
                    .onTapGesture { router.present(.detail(occurrence.session.id)) }
                    .contextMenu { classMenu(for: occurrence.session) }
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
        }
    }

    @ViewBuilder
    private func laterSchedule(day: LocalDate, classes: [Occurrence], snapshot: DaySnapshot, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(
                title: StatusSummary.dayLabel(for: day, today: snapshot.day, calendar: store.calendar, locale: .current),
                trailing: "\(classes.count) classes"
            )
            ForEach(classes) { occurrence in
                OccurrenceCard(occurrence: occurrence, phase: .upcoming, now: now, formatter: store.formatter)
                    .onTapGesture { router.present(.detail(occurrence.session.id)) }
                    .contextMenu { classMenu(for: occurrence.session) }
            }
        }
    }

    @ViewBuilder
    private func classMenu(for session: ClassSession) -> some View {
        Button { router.present(.editor(.edit(session))) } label: { Label("Edit", systemImage: "pencil") }
        Button { router.present(.editor(.duplicate(session.duplicate()))) } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
        Button(role: .destructive) { withAnimation { store.delete(id: session.id) } } label: { Label("Delete", systemImage: "trash") }
    }
}

// MARK: - Pieces

private struct TodayHeader: View {
    let snapshot: DaySnapshot
    let calendar: Calendar

    var body: some View {
        let date = snapshot.day.noon(in: calendar)
        VStack(alignment: .leading, spacing: 2) {
            Text(date.formatted(.dateTime.weekday(.wide).locale(.current)))
                .font(.largeTitle.weight(.bold))
            Text(date.formatted(.dateTime.month(.wide).day().year().locale(.current)))
                .font(.title3)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 4)
        .accessibilityElement(children: .combine)
        .environment(\.timeZone, calendar.timeZone)
    }
}

private struct DayStatsRow: View {
    let snapshot: DaySnapshot

    var body: some View {
        HStack(spacing: 12) {
            StatTile(value: snapshot.totalCount, label: "Classes", symbol: "books.vertical")
            StatTile(value: snapshot.remainingCount, label: "Remaining", symbol: "hourglass")
            StatTile(value: snapshot.completedCount, label: "Done", symbol: "checkmark.circle")
        }
    }
}

private struct StatTile: View {
    let value: Int
    let label: String
    let symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text("\(value)")
                .font(.system(.title, design: .rounded).weight(.semibold))
                .contentTransition(.numericText(value: Double(value)))
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .card(radius: Metrics.rowRadius)
        .accessibilityElement(children: .combine)
    }
}

struct SectionHeader: View {
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.headline)
            Spacer()
            if let trailing {
                Text(trailing).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.top, 4)
    }
}

/// One class on the Today screen, styled by whether it is done, now, or later.
struct OccurrenceCard: View {
    let occurrence: Occurrence
    let phase: OccurrencePhase
    let now: Date
    let formatter: TimeFormatter

    var body: some View {
        let session = occurrence.session
        let tint = session.color.color
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .trailing, spacing: 2) {
                Text(formatter.startTime(of: session))
                    .font(.subheadline.weight(.semibold))
                Text(formatter.endTime(of: session))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .monospacedDigit()
            .frame(minWidth: 52, alignment: .trailing)

            ColorBar(color: tint, faded: phase == .completed)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(session.trimmedTitle)
                        .font(.body.weight(.semibold))
                        .strikethrough(phase == .completed, color: .secondary)
                        .lineLimit(2)
                    Spacer(minLength: 8)
                    phaseBadge(tint: tint)
                }

                HStack(spacing: 12) {
                    InfoChip(symbol: "hourglass", text: TimeFormatter.duration(minutes: session.durationMinutes))
                    if let room = session.room.nonEmpty {
                        InfoChip(symbol: "mappin.and.ellipse", text: room)
                    }
                }
                if let professor = session.professor.nonEmpty {
                    InfoChip(symbol: "person", text: professor)
                }

                if phase == .current {
                    ProgressView(timerInterval: occurrence.start...occurrence.end, countsDown: false) {
                        EmptyView()
                    } currentValueLabel: {
                        EmptyView()
                    }
                    .tint(tint)
                    .padding(.top, 2)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(tint: phase == .current ? tint : nil, radius: Metrics.rowRadius)
        .opacity(phase == .completed ? 0.55 : 1)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows class details")
    }

    @ViewBuilder
    private func phaseBadge(tint: Color) -> some View {
        switch phase {
        case .completed:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.secondary)
                .accessibilityLabel("Finished")
        case .current:
            Badge(text: "NOW", tint: tint, filled: true)
        case .upcoming:
            if occurrence.start > now, occurrence.start.timeIntervalSince(now) < 24 * 3600 {
                Text("in \(TimeFormatter.countdown(seconds: occurrence.start.timeIntervalSince(now)))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct EmptyScheduleView: View {
    let onAdd: () -> Void
    let onSample: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "calendar.badge.plus")
                .font(.system(size: 52, weight: .light))
                .foregroundStyle(.tint)
                .symbolRenderingMode(.hierarchical)
            VStack(spacing: 6) {
                Text("Build your timetable")
                    .font(.title3.weight(.semibold))
                Text("Add your classes once. Classly works out what's next, counts down to it, and keeps your widgets up to date.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            Button(action: onAdd) {
                Label("Add a class", systemImage: "plus")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            Button("Try a sample week", action: onSample)
                .font(.callout)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .card()
        .padding(.top, 12)
    }
}
