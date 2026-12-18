import SwiftUI
import UIKit

final class TrashNowAppDelegate: NSObject, UIApplicationDelegate {
    func applicationWillTerminate(_ application: UIApplication) {
        LiveActivityManager.endAllActivitiesSynchronously()
    }

    func application(
        _ application: UIApplication,
        didDiscardSceneSessions sceneSessions: Set<UISceneSession>
    ) {
        LiveActivityManager.endAllActivitiesSynchronously()
        Task { @MainActor in
            LiveActivityManager.shared.restoreExistingActivityIfAny()
        }
    }
}

@main
struct TrashNowApp: App {
    @UIApplicationDelegateAdaptor(TrashNowAppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var viewModel = AppViewModel()

    var body: some Scene {
        WindowGroup {
            MapHomeView(viewModel: viewModel)
                .task {
                    await viewModel.bootstrap()
                }
                .onChange(of: scenePhase) { _, newPhase in
                    viewModel.handleScenePhaseChange(newPhase)
                }
        }
    }
}
