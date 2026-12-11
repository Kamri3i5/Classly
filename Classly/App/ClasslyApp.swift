import SwiftUI
import UIKit
import ClasslyCore

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // The delegate must be set before launch finishes to receive the tap that launched the app.
        MainActor.assumeIsolated { NotificationManager.shared.activate() }
        return true
    }
}

@main
struct ClasslyApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = ScheduleStore()
    @State private var router = AppRouter()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView(router: router)
                .environment(store)
                .environment(router)
                .preferredColorScheme(store.settings.appearance.colorScheme)
                .onOpenURL { router.open($0) }
                .onAppear {
                    NotificationManager.shared.onOpenURL = { url in router.open(url) }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                    store.handleSignificantTimeChange()
                }
                .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
                    store.handleSignificantTimeChange()
                }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.refreshOnForeground() }
        }
    }
}
