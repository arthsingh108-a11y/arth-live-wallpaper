import AppKit

/// Application delegate managing Control App lifecycle, dock clicks,
/// and communicating with the independent background wallpaper service.
///
/// Quitting the Control App does NOT stop or interrupt the live wallpaper.
@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private var quitObserver: IPCObserverToken?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        // Enforce single instance of Main Control App
        let currentPID = getpid()
        let runningApps = NSRunningApplication.runningApplications(withBundleIdentifier: "com.arth.livewallpaper")
        if let existing = runningApps.first(where: { $0.processIdentifier != currentPID && !$0.isTerminated }) {
            NSLog("[AppDelegate] Another instance of Control App is already running (PID: %d). Bringing to front.", existing.processIdentifier)
            existing.activate(options: [.activateAllWindows])
            NSApp.terminate(nil)
            return
        }

        NSLog("[AppDelegate] Running as Main Control UI Application.")
        NSApp.setActivationPolicy(.regular)

        // Observe Quit All command from Menu Bar Extra
        quitObserver = WallpaperIPC.observe(WallpaperIPC.quitAll) { _ in
            Task { @MainActor in
                NSLog("[AppDelegate] Received quitAll IPC from menu bar. Terminating Control UI.")
                NSApp.terminate(nil)
            }
        }

        // 1. Ensure background wallpaper service is active
        WallpaperServiceAgent.shared.ensureServiceRunning()

        // 2. Request current wallpaper state from background service
        WallpaperIPC.post(WallpaperIPC.ping)

        // 3. Show main control user interface
        MainWindowController.shared.showWindow()
    }

    /// Keep application alive when the control window is closed.
    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    /// Re-open main window when clicking the Dock icon.
    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        MainWindowController.shared.showWindow()
        return true
    }

    public func applicationWillTerminate(_ notification: Notification) {
        NSLog("[AppDelegate] Control App quitting completely. Live wallpaper runtime MUST continue running.")
        // Strictly DO NOT send stop to the wallpaper service here.
        // Quitting the Control App leaves the live wallpaper running uninterrupted.
    }
}
