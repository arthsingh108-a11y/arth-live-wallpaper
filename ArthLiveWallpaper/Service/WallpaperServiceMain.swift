import AppKit

/// Application delegate for the dedicated Background Wallpaper Runtime Service.
/// Owns the desktop wallpaper windows and video renderers at kCGDesktopWindowLevel.
@MainActor
final class WallpaperServiceDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSLog("[WallpaperServiceDelegate] ArthLiveWallpaperService launched.")
        WallpaperServiceAgent.shared.runAsService()
    }

    func applicationWillTerminate(_ notification: Notification) {
        NSLog("[WallpaperServiceDelegate] ArthLiveWallpaperService terminating.")
        WallpaperEngine.shared.stopAll()
        WallpaperServiceAgent.shared.removeServicePID()
    }
}

/// Standalone entry point for ArthLiveWallpaperService.
@main
struct WallpaperServiceMain {
    static func main() {
        // 1. Detach from parent session to guarantee independent process lifecycle
        setsid()
        signal(SIGHUP, SIG_IGN)

        // 2. Initialize AppKit in accessory mode (no Dock icon, persistent background runtime)
        let app = NSApplication.shared
        let delegate = WallpaperServiceDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
