import CloudKit
import SwiftUI
import UIKit

@main
struct MXTrainingApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = Store()
    @State private var live = LiveSync.shared
    @State private var planner = PlannerSync()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(store)
                .onAppear { store.onDeleteLive = { live.removeShare($0) } }
                .environment(live)
                .environment(planner)
                .preferredColorScheme(.dark)
                .tint(Color.brand)
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { live.removePendingShares() }
        }
    }
}

/// Only here to hand iCloud share links (a live session) to the app.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    /// The app was opened from a share link.
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let metadata = connectionOptions.cloudKitShareMetadata {
            LiveSync.shared.pendingInvite = metadata
        }
    }

    /// A share link was opened while the app was running.
    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata) {
        LiveSync.shared.pendingInvite = cloudKitShareMetadata
    }
}
