import SwiftUI
import ClasslyCore

struct WeekView: View {
    @Environment(ScheduleStore.self) private var store
    @Environment(AppRouter.self) private var router
    @State private var selectedDay: Weekday = .monday
    @State private var pendingDeletion: ClassSession?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                DayStrip(
                    days: store.orderedWeekdays,
                    dates: store.engine.week(containing: Date()),
                    today: Weekday(date: Date(), calendar: store.calendar),
                    counts: Dictionary(uniqueKeysWithValues: Weekday.allCases.map { ($0, store.sessions(on: $0).count) }),
                    selection: $selectedDay
                )
                .padding(.horizontal, 12)
                .padding(.bottom, 8)

                TabView(selection: $selectedDay) {
                    ForEach(store.orderedWeekdays) { day in
                        DayScheduleList(
                            day: day,
                            onDelete: { pendingDeletion = $0 }
                        )
                        .tag(day)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("Week")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        router.present(.editor(.add(selectedDay)))
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title2)
                            .symbolRenderingMode(.hierarchical)
                    }
                    .accessibilityLabel("Add class on \(selectedDay.name())")
                }
            }
            .confirmationDialog(
                "Delete \(pendingDeletion?.trimmedTitle ?? "class")?",
                isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }),
                titleVisibility: .visible
            ) {
                Button("Delete Class", role: .destructive) {
                    if let id = pendingDeletion?.id {
                        withAnimation { store.delete(id: id) }
                    }
                    pendingDeletion = nil
                }
            } message: {
                Text("This removes it from every week. Reminders for it are cancelled.")
            }
            .onAppear {
                selectedDay = router.selectedWeekday ?? Weekday(date: Date(), calendar: store.calendar)
                router.selectedWeekday = nil
            }
            .onChange(of: router.selectedWeekday) { _, day in
                guard let day else { return }
                withAnimation { selectedDay = day }
                router.selectedWeekday = nil
            }
            .sensoryFeedback(.selection, trigger: selectedDay)
        }
    }
}

/// Seven day chips with the date of this week and a dot per class.
private struct DayStrip: View {
    let days: [Weekday]
    let dates: [LocalDate]
    let today: Weekday
    let counts: [Weekday: Int]
    @Binding var selection: Weekday

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(days.enumerated()), id: \.element) { index, day in
                let isSelected = day == selection
                Button {
                    withAnimation(.snappy) { selection = day }
                } label: {
                    VStack(spacing: 4) {
                        Text(day.shortName().uppercased())
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(isSelected ? Color.white.opacity(0.85) : .secondary)
                        Text(index < dates.count ? "\(dates[index].day)" : "")
                            .font(.system(.body, design: .rounded).weight(.semibold))
                            .foregroundStyle(isSelected ? Color.white : (day == today ? Color.accentColor : .primary))
                        HStack(spacing: 2) {
                            ForEach(0..<min(counts[day] ?? 0, 3), id: \.self) { _ in
                                Circle().frame(width: 4, height: 4)
                            }
                        }
                        .frame(height: 4)
                        .foregroundStyle(isSelected ? Color.white : Color.secondary.opacity(0.7))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(isSelected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)))
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(day.name()), \(counts[day] ?? 0) classes")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}

/// All classes on one weekday.
private struct DayScheduleList: View {
    let day: Weekday
    let onDelete: (ClassSession) -> Void
    @Environment(ScheduleStore.self) private var store
    @Environment(AppRouter.self) private var router

    var body: some View {
        let sessions = store.sessions(on: day)
        Group {
            if sessions.isEmpty {
                ContentUnavailableView {
                    Label("No classes on \(day.name())", systemImage: "calendar")
                } description: {
                    Text("Enjoy the free day, or add a class.")
                } actions: {
                    Button("Add Class") { router.present(.editor(.add(day))) }
                        .buttonStyle(.bordered)
                }
            } else {
                List {
                    ForEach(sessions) { session in
                        SessionRow(session: session, hasConflict: !store.conflicts(for: session).isEmpty)
                            .contentShape(Rectangle())
                            .onTapGesture { router.present(.detail(session.id)) }
                            .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    withAnimation { store.delete(id: session.id) }
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .swipeActions(edge: .leading) {
                                Button {
                                    router.present(.editor(.duplicate(session.duplicate())))
                                } label: {
                                    Label("Duplicate", systemImage: "plus.square.on.square")
                                }
                                .tint(.indigo)
                            }
                            .contextMenu { menu(for: session) }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
    }

    @ViewBuilder
    private func menu(for session: ClassSession) -> some View {
        Button { router.present(.editor(.edit(session))) } label: { Label("Edit", systemImage: "pencil") }
        Menu {
            ForEach(store.orderedWeekdays) { target in
                Button(target.name()) { duplicate(session, to: target) }
            }
        } label: {
            Label("Duplicate to…", systemImage: "plus.square.on.square")
        }
        Button(role: .destructive) { onDelete(session) } label: { Label("Delete", systemImage: "trash") }
    }

    /// Copies straight to `target` when that does not clash; otherwise opens the
    /// copy in the editor so the conflict is shown before anything is saved.
    private func duplicate(_ session: ClassSession, to target: Weekday) {
        let copy = session.duplicate(to: target)
        if store.conflicts(for: copy).isEmpty {
            withAnimation { store.save(copy) }
        } else {
            router.present(.editor(.duplicate(copy)))
        }
    }
}

/// A class row in the week list.
struct SessionRow: View {
    let session: ClassSession
    var hasConflict = false
    @Environment(ScheduleStore.self) private var store

    var body: some View {
        let formatter = store.formatter
        HStack(alignment: .top, spacing: 14) {
            ColorBar(color: session.color.color)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(session.trimmedTitle)
                        .font(.body.weight(.semibold))
                        .lineLimit(2)
                    Spacer(minLength: 8)
                    if hasConflict {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                            .accessibilityLabel("Overlaps another class")
                    }
                }
                Text(formatter.range(of: session) + (session.crossesMidnight ? "  (+1 day)" : ""))
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                HStack(spacing: 12) {
                    InfoChip(symbol: "hourglass", text: TimeFormatter.duration(minutes: session.durationMinutes))
                    if let room = session.room.nonEmpty {
                        InfoChip(symbol: "mappin.and.ellipse", text: room)
                    }
                }
                HStack(spacing: 8) {
                    if let professor = session.professor.nonEmpty {
                        InfoChip(symbol: "person", text: professor)
                    }
                    Spacer(minLength: 0)
                    Badge(text: session.recurrence.label(calendar: store.calendar))
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: Metrics.rowRadius)
        .accessibilityElement(children: .combine)
    }
}
