import SwiftUI
import UIKit

@main
struct BitProwlerApp: App {
    @StateObject private var container = AppContainer.shared

    init() {
        // Keep the tab bar frosted on every tab (iOS 16 otherwise turns it fully
        // transparent when the Search list reaches the bottom edge).
        let appearance = UITabBarAppearance()
        appearance.configureWithDefaultBackground()
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(container)
                .environmentObject(container.prowlarrManager)
                .environmentObject(container.qbittorrentManager)
                .environmentObject(container.embyLibraryManager)
                .environmentObject(container.recentPathsManager)
                .environmentObject(container.searchHistoryManager)
                .environmentObject(container.filterViewModel)
        }
    }
}