import SwiftUI

@main
struct TrashNowApp: App {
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
