import SwiftUI

@main
struct MXTrainingApp: App {
    @State private var store = Store()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(store)
                .preferredColorScheme(.dark)
                .tint(Color.brand)
        }
    }
}
