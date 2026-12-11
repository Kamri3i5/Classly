import SwiftUI
import ClasslyCore

struct ClassEditorView: View {
    @Environment(ScheduleStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var model: ClassEditorViewModel
    @State private var showConflictAlert = false
    @State private var showDeleteConfirmation = false
    @State private var savedCount = 0
    @FocusState private var titleFocused: Bool

    init(mode: EditorMode, calendar: Calendar, existingCount: Int) {
        _model = State(initialValue: ClassEditorViewModel(mode: mode, calendar: calendar, existingCount: existingCount))
    }

    var body: some View {
        NavigationStack {
            Form {
                nameSection
                timeSection
                placeSection
                notesSection
                warningsSection
                if model.isEditingExisting { deleteSection }
            }
            .navigationTitle(model.navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { attemptSave() }
                        .fontWeight(.semibold)
                        .disabled(!model.validationErrors.isEmpty)
                }
            }
            .interactiveDismissDisabled(model.hasChanges)
            .alert("Time conflict", isPresented: $showConflictAlert) {
                Button("Save Anyway") { commit() }
                Button("Keep Editing", role: .cancel) {}
            } message: {
                Text(conflictMessage)
            }
            .confirmationDialog("Delete this class?", isPresented: $showDeleteConfirmation, titleVisibility: .visible) {
                Button("Delete Class", role: .destructive) {
                    store.delete(id: model.id)
                    dismiss()
                }
            } message: {
                Text("It will be removed from every week, and its reminders cancelled.")
            }
            .sensoryFeedback(.success, trigger: savedCount)
            .onAppear {
                if case .add = model.mode { titleFocused = true }
            }
        }
    }

    // MARK: Sections

    private var nameSection: some View {
        Section {
            TextField("Subject", text: $model.title)
                .font(.title3.weight(.semibold))
                .focused($titleFocused)
                .submitLabel(.done)
                .textInputAutocapitalization(.words)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(ClassColor.allCases) { option in
                        Button {
                            withAnimation(.snappy) { model.color = option }
                        } label: {
                            Circle()
                                .fill(option.color.gradient)
                                .frame(width: 30, height: 30)
                                .overlay {
                                    if option == model.color {
                                        Image(systemName: "checkmark")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(.white)
                                    }
                                }
                                .padding(3)
                                .overlay {
                                    Circle().strokeBorder(option == model.color ? option.color : .clear, lineWidth: 2)
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(option.displayName)
                        .accessibilityAddTraits(option == model.color ? .isSelected : [])
                    }
                }
                .padding(.vertical, 4)
            }
        } header: {
            Text("Class")
        }
    }

    private var timeSection: some View {
        Section {
            Picker("Repeats", selection: $model.repeatKind.animation(.snappy)) {
                ForEach(ClassEditorViewModel.RepeatKind.allCases) { kind in
                    Text(kind.title).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            .listRowSeparator(.hidden)

            if model.repeatKind == .once {
                DatePicker("Date", selection: $model.onceDate, displayedComponents: .date)
            } else {
                Picker("Day", selection: $model.weekday) {
                    ForEach(store.orderedWeekdays) { day in
                        Text(day.name()).tag(day)
                    }
                }
                if model.repeatKind == .biweekly {
                    Picker("First class", selection: $model.biweeklyStartsThisWeek) {
                        Text("This week").tag(true)
                        Text("Next week").tag(false)
                    }
                }
            }

            DatePicker("Starts", selection: $model.startTime, displayedComponents: .hourAndMinute)
            DatePicker("Ends", selection: $model.endTime, displayedComponents: .hourAndMinute)

            HStack {
                Text("Duration")
                Spacer()
                if model.endsNextDay {
                    Badge(text: "Ends next day", tint: .orange)
                }
                Text(model.durationText)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        } header: {
            Text("When")
        } footer: {
            if model.repeatKind == .biweekly, let first = model.biweeklyFirstDate() {
                Text("Meets every other week, starting \(first.formatted(.dateTime.weekday(.wide).month().day())).")
            } else if model.repeatKind == .once {
                Text("A one-off class, such as an exam or a make-up lecture.")
            }
        }
    }

    private var placeSection: some View {
        Section("Where & who") {
            LabeledTextField(symbol: "mappin.and.ellipse", placeholder: "Classroom", text: $model.room)
            LabeledTextField(symbol: "person", placeholder: "Professor (optional)", text: $model.professor)
        }
    }

    private var notesSection: some View {
        Section("Notes") {
            TextField("Optional notes", text: $model.notes, axis: .vertical)
                .lineLimit(3...8)
        }
    }

    @ViewBuilder
    private var warningsSection: some View {
        let session = model.makeSession()
        let conflicts = store.conflicts(for: session)
        let errors = model.validationErrors.filter { $0 != .emptyTitle }
        if !errors.isEmpty || !conflicts.isEmpty {
            Section {
                ForEach(errors, id: \.self) { error in
                    Label(error.localizedDescription, systemImage: "xmark.octagon.fill")
                        .foregroundStyle(.red)
                }
                ForEach(conflicts) { conflict in
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Overlaps \(conflict.existing.trimmedTitle)")
                            Text(conflictLine(conflict))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                }
            }
        }
    }

    private var deleteSection: some View {
        Section {
            Button("Delete Class", role: .destructive) { showDeleteConfirmation = true }
                .frame(maxWidth: .infinity)
        }
    }

    // MARK: Actions

    private func attemptSave() {
        let session = model.makeSession()
        // Save is disabled while there are validation errors; they are listed in the form.
        guard ClassValidator.validate(session).isEmpty else { return }
        if !store.conflicts(for: session).isEmpty {
            showConflictAlert = true
        } else {
            commit()
        }
    }

    private func commit() {
        store.save(model.makeSession())
        savedCount += 1
        dismiss()
    }

    private var conflictMessage: String {
        let names = store.conflicts(for: model.makeSession()).map { "\($0.existing.trimmedTitle) (\(conflictLine($0)))" }
        return "This class overlaps " + ListFormatter.localizedString(byJoining: names) + "."
    }

    private func conflictLine(_ conflict: ScheduleConflict) -> String {
        let day = conflict.day.weekday(in: store.calendar).shortName()
        return "\(day) \(store.formatter.range(of: conflict.existing))"
    }
}

private struct LabeledTextField: View {
    let symbol: String
    let placeholder: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(.secondary)
                .frame(width: 22)
            TextField(placeholder, text: $text)
        }
    }
}
