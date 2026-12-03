import SwiftUI

@main
struct MyApp: App {
    @StateObject private var manager = ClipboardManager.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(manager)
        }
    }
}
