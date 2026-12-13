import SwiftUI

@main
struct NeonMarbleApp: App {
    @StateObject private var viewModel = GameViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView(viewModel: viewModel)
                .preferredColorScheme(.dark)
                .statusBarHidden()
        }
    }
}
