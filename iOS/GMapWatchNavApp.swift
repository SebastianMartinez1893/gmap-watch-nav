import SwiftUI

@main
struct GMapWatchNavApp: App {
    @State private var store = NavigationStore.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
        }
    }
}
