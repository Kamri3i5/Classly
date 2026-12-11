import SwiftUI
import ClasslyCore

/// Read-only class page, opened from Today, Week, widgets and reminders.
struct ClassDetailView: View {
    let sessionID: UUID
    @Environment(ScheduleStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var editorMode: EditorMode?
    @State private var showDeleteConfirmation = false

    var body: some View {
        NavigationStack {
            Group {
                if let session = store.session(id: sessionID) {
                    content(for: session)
                } else {
                    ContentUnavailableView(
                        "Class not found",
                        systemImage: "questionmark.folder",
                        description: Text("It may have been deleted.")
                    )
                }
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                if let session = store.session(id: sessionID) {
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
                            Button { editorMode = .edit(session) } label: { Label("Edit", systemImage: "pencil") }
                            Button { editorMode = .duplicate(session.duplicate()) } label: {
                                Label("Duplicate", systemImage: "plus.square.on.square")
                            }
                            Divider()
                            Button(role: .destructive) { showDeleteConfirmation = true } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .accessibilityLabel("More")
                    }
                }
            }
            .sheet(item: $editorMode) { mode in
                ClassEditorView(mode: mode, calendar: store.calendar, existingCount: store.sessions.count)
            }
            .confirmationDialog("Delete this class?", isPresented: $showDeleteConfirmation, titleVisibility: .visible) {
                Button("Delete Class", role: .destructive) {
                    store.delete(id: sessionID)
                    dismiss()
                }
            } message: {
                Text("It will be removed from every week, and its reminders cancelled.")
            }
        }
    }

    private func content(for session: ClassSession) -> some View {
        let tint = session.color.color
        let formatter = store.formatter
        let next = store.engine.nextOccurrence(of: session, after: Date())
        let current = store.engine.occurrences(of: [session], onDayContaining: Date()).first { $0.contains(Date()) }

        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Badge(text: session.recurrence.label(calendar: store.calendar), tint: tint)
                    Text(session.trimmedTitle)
                        .font(.largeTitle.weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(session.weekday.name()) · \(formatter.range(of: session))\(session.crossesMidnight ? " (+1 day)" : "")")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card(tint: tint)

                if let current {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("IN PROGRESS · ENDS IN").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        LiveCountdown(target: current.end, font: .system(size: 34, weight: .semibold, design: .rounded))
                            .foregroundStyle(tint)
                        ProgressView(timerInterval: current.start...current.end, countsDown: false) {
                            EmptyView()
                        } currentValueLabel: {
                            EmptyView()
                        }
                        .tint(tint)
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
                } else if let next {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("NEXT CLASS").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text(next.start.formatted(.dateTime.weekday(.wide).month().day()))
                            .font(.headline)
                        Text("Starts in \(TimeFormatter.countdown(seconds: next.start.timeIntervalSinceNow))")
                            .foregroundStyle(tint)
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
                }

                VStack(spacing: 0) {
                    DetailRow(symbol: "hourglass", title: "Duration", value: TimeFormatter.duration(minutes: session.durationMinutes))
                    Divider().padding(.leading, 52)
                    DetailRow(symbol: "mappin.and.ellipse", title: "Classroom", value: session.room.nonEmpty ?? "Not set")
                    Divider().padding(.leading, 52)
                    DetailRow(symbol: "person", title: "Professor", value: session.professor.nonEmpty ?? "Not set")
                }
                .card()

                if let notes = session.notes.nonEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Notes").font(.headline)
                        Text(notes).foregroundStyle(.secondary)
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
                }

                Button {
                    editorMode = .edit(session)
                } label: {
                    Label("Edit Class", systemImage: "pencil")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .tint(tint)
            }
            .padding(20)
        }
    }
}

private struct DetailRow: View {
    let symbol: String
    let title: String
    let value: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .foregroundStyle(.secondary)
                .frame(width: 22)
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}

extension EditorMode: Identifiable {
    var id: String {
        switch self {
        case .add(let day): return "add-\(day?.rawValue ?? 0)"
        case .edit(let session): return "edit-\(session.id.uuidString)"
        case .duplicate(let session): return "duplicate-\(session.id.uuidString)"
        }
    }
}
