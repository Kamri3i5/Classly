import SwiftUI
import ClasslyCore

struct RootView: View {
    @Bindable var router: AppRouter
    @Environment(ScheduleStore.self) private var store

    var body: some View {
        TabView(selection: $router.selectedTab) {
            TodayView()
                .tabItem { Label("Today", systemImage: "sun.max") }
                .tag(AppRouter.Tab.today)

            WeekView()
                .tabItem { Label("Week", systemImage: "calendar") }
                .tag(AppRouter.Tab.week)

            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(AppRouter.Tab.settings)
        }
        .sheet(item: $router.sheet) { sheet in
            switch sheet {
            case .detail(let id):
                ClassDetailView(sessionID: id)
            case .editor(let mode):
                ClassEditorView(mode: mode, calendar: store.calendar, existingCount: store.sessions.count)
            }
        }
        .alert("Something went wrong", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.errorMessage ?? "")
        }
    }
}
