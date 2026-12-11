import SwiftUI
import UIKit
import UserNotifications
import UniformTypeIdentifiers
import ClasslyCore

struct SettingsView: View {
    @Environment(ScheduleStore.self) private var store
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    @State private var authorization: UNAuthorizationStatus = .notDetermined
    @State private var exportDocument: BackupDocument?
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var pendingImport: ScheduleBackup?
    @State private var showDeleteAll = false
    @State private var message: String?
    @State private var widgetsReloaded = 0

    var body: some View {
        NavigationStack {
            Form {
                appearanceSection
                scheduleSection
                notificationSection
                widgetSection
                dataSection
                aboutSection
            }
            .navigationTitle("Settings")
            .task { authorization = await NotificationManager.shared.authorizationStatus() }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                Task { authorization = await NotificationManager.shared.authorizationStatus() }
            }
            .fileExporter(
                isPresented: $showExporter,
                document: exportDocument,
                contentType: .json,
                defaultFilename: "Classly Backup \(Date().formatted(.iso8601.year().month().day()))"
            ) { result in
                if case .failure(let error) = result { message = "Export failed: \(error.localizedDescription)" }
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
                handleImport(result)
            }
            .confirmationDialog(
                "Import \(pendingImport?.sessions.count ?? 0) classes",
                isPresented: Binding(get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } }),
                titleVisibility: .visible
            ) {
                Button("Add to My Timetable") {
                    if let backup = pendingImport {
                        let result = store.merge(backup.sessions)
                        message = "Added \(result.added) and updated \(result.updated) classes."
                    }
                    pendingImport = nil
                }
                Button("Replace My Timetable", role: .destructive) {
                    if let backup = pendingImport {
                        store.replaceAll(with: backup.sessions)
                        if let settings = backup.settings {
                            store.updateSettings { current in
                                // Keep this device's notification permission choice.
                                let enabled = current.notificationsEnabled
                                current = settings
                                current.notificationsEnabled = enabled
                            }
                        }
                        message = "Imported \(backup.sessions.count) classes."
                    }
                    pendingImport = nil
                }
            } message: {
                Text("Add them to your current classes, or replace everything with the backup.")
            }
            .confirmationDialog("Delete all classes?", isPresented: $showDeleteAll, titleVisibility: .visible) {
                Button("Delete All Classes", role: .destructive) { store.replaceAll(with: []) }
            } message: {
                Text("This can't be undone. Export a backup first if you might need them.")
            }
            .alert("Classly", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(message ?? "")
            }
            .sensoryFeedback(.success, trigger: widgetsReloaded)
        }
    }

    // MARK: Sections

    private var appearanceSection: some View {
        Section("Appearance") {
            Picker("Theme", selection: store.binding(\.appearance)) {
                ForEach(AppSettings.Appearance.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)

            Picker("Time format", selection: store.binding(\.timeFormat)) {
                ForEach(AppSettings.TimeFormat.allCases) { Text($0.title).tag($0) }
            }
        }
    }

    private var scheduleSection: some View {
        Section {
            Picker("First day of week", selection: store.binding(\.firstWeekday)) {
                Text("System (\(Weekday(rawValue: Calendar.autoupdatingCurrent.firstWeekday)?.name() ?? "Monday"))")
                    .tag(Int?.none)
                ForEach([Weekday.sunday, .monday, .saturday]) { day in
                    Text(day.name()).tag(Int?.some(day.rawValue))
                }
            }

            Toggle("Lock time zone", isOn: Binding(
                get: { store.settings.scheduleTimeZoneID != nil },
                set: { locked in
                    store.updateSettings { $0.scheduleTimeZoneID = locked ? TimeZone.current.identifier : nil }
                }
            ))
        } header: {
            Text("Schedule")
        } footer: {
            if let id = store.settings.scheduleTimeZoneID {
                Text("Class times stay in \(id) even when you travel. Countdowns and reminders adjust to your local clock.")
            } else {
                Text("Class times follow your device's time zone (\(TimeZone.current.identifier)). Lock it to keep times fixed while travelling.")
            }
        }
    }

    private var notificationSection: some View {
        Section {
            Toggle("Class reminders", isOn: Binding(
                get: { store.settings.notificationsEnabled },
                set: { enabled in
                    if enabled {
                        Task {
                            let granted = await NotificationManager.shared.requestAuthorization()
                            authorization = await NotificationManager.shared.authorizationStatus()
                            store.updateSettings { $0.notificationsEnabled = granted }
                            if !granted { message = "Notifications are turned off for Classly. You can allow them in the Settings app." }
                        }
                    } else {
                        store.updateSettings { $0.notificationsEnabled = false }
                    }
                }
            ))

            if store.settings.notificationsEnabled {
                ForEach(AppSettings.leadTimeOptions, id: \.self) { minutes in
                    let selected = store.settings.notificationLeadTimes.contains(minutes)
                    Button {
                        toggleLeadTime(minutes)
                    } label: {
                        HStack {
                            Text(minutes == 60 ? "1 hour before" : "\(minutes) minutes before")
                                .foregroundStyle(.primary)
                            Spacer()
                            if selected {
                                Image(systemName: "checkmark").foregroundStyle(.tint).fontWeight(.semibold)
                            }
                        }
                    }
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }

            if authorization == .denied {
                Button("Open iPhone Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
        } header: {
            Text("Notifications")
        } footer: {
            if authorization == .denied {
                Text("Notifications are blocked for Classly in iPhone Settings.")
            } else {
                Text("Choose one or more reminders. They are rescheduled automatically whenever your timetable changes.")
            }
        }
    }

    private var widgetSection: some View {
        Section {
            Toggle("Show classroom", isOn: store.binding(\.widgetShowsRoom))
            Toggle("Show professor", isOn: store.binding(\.widgetShowsProfessor))
            Toggle("Use class colors", isOn: store.binding(\.widgetUsesClassColors))
            Toggle("Show next day when done", isOn: store.binding(\.widgetShowsTomorrow))
            Button("Refresh Widgets Now") {
                store.reloadWidgets()
                widgetsReloaded += 1
            }
        } header: {
            Text("Widgets")
        } footer: {
            Text(store.isUsingSharedStorage
                 ? "Add Classly from the Home Screen's widget gallery: touch and hold the Home Screen, tap Edit, then Add Widget."
                 : "Widgets can't read your timetable: the App Group isn't available in this build. See the README for signing setup.")
        }
    }

    private var dataSection: some View {
        Section {
            Button {
                do {
                    exportDocument = try BackupDocument(backup: store.makeBackup())
                    showExporter = true
                } catch {
                    message = "Couldn't create the backup: \(error.localizedDescription)"
                }
            } label: {
                Label("Export Backup", systemImage: "square.and.arrow.up")
            }
            .disabled(store.sessions.isEmpty)

            Button {
                showImporter = true
            } label: {
                Label("Import Backup", systemImage: "square.and.arrow.down")
            }

            if store.sessions.isEmpty {
                Button {
                    store.loadSampleWeek()
                } label: {
                    Label("Load Sample Week", systemImage: "wand.and.stars")
                }
            }

            Button(role: .destructive) {
                showDeleteAll = true
            } label: {
                Label("Delete All Classes", systemImage: "trash")
            }
            .disabled(store.sessions.isEmpty)
        } header: {
            Text("Data")
        } footer: {
            Text("Everything stays on this iPhone. Backups are plain JSON files you can keep in Files or iCloud Drive.")
        }
    }

    private var aboutSection: some View {
        Section("About") {
            LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
            LabeledContent("Classes", value: "\(store.sessions.count)")
            LabeledContent("Storage") {
                Text(store.storageDescription)
                    .font(.footnote)
                    .multilineTextAlignment(.trailing)
                    .foregroundStyle(store.isUsingSharedStorage ? Color.secondary : Color.orange)
            }
        }
    }

    // MARK: Actions

    private func toggleLeadTime(_ minutes: Int) {
        store.updateSettings { settings in
            var set = Set(settings.notificationLeadTimes)
            if set.contains(minutes) {
                guard set.count > 1 else { return }   // keep at least one reminder
                set.remove(minutes)
            } else {
                set.insert(minutes)
            }
            settings.notificationLeadTimes = set.sorted(by: >)
        }
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            message = "Import failed: \(error.localizedDescription)"
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                pendingImport = try ScheduleBackup.decode(data)
            } catch {
                message = (error as? LocalizedError)?.errorDescription ?? "Import failed: \(error.localizedDescription)"
            }
        }
    }
}
