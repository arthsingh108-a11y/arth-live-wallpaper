import SwiftUI

/// Main application entry point conforming to SwiftUI App protocol.
@main
struct ArthLiveWallpaperApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}
