import AppKit
import SwiftUI

/// Window controller managing the primary user interface window.
/// Guarantees that the main window is always properly constructed, visible on launch,
/// and easily restored whenever the user clicks the Dock icon or Menu Bar extra.
@MainActor
public final class MainWindowController: NSWindowController, NSWindowDelegate {
    public static let shared = MainWindowController()

    public init() {
        let contentView = MainContentView(
            wallpaperManager: WallpaperManager.shared,
            settingsManager: SettingsManager.shared,
            wallpaperEngine: WallpaperEngine.shared,
            displayManager: DisplayManager.shared
        )
        .preferredColorScheme(.dark)

        let hostingView = NSHostingView(rootView: contentView)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 980, height: 640),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        window.center()
        window.title = "Arth Live Wallpaper"
        window.contentView = hostingView
        window.minSize = NSSize(width: 840, height: 560)
        window.isReleasedWhenClosed = false
        window.isOpaque = true
        window.backgroundColor = NSColor.windowBackgroundColor
        window.titlebarAppearsTransparent = false
        window.titleVisibility = .visible
        window.toolbarStyle = .unified

        super.init(window: window)
        window.delegate = self
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Brings the application and main window immediately to the front.
    public func showWindow() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        if let window = self.window {
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
            window.deminiaturize(nil)
        }
    }

    // MARK: - NSWindowDelegate

    public func windowShouldClose(_ sender: NSWindow) -> Bool {
        // Allow the main control window to close cleanly.
        // With isReleasedWhenClosed = false, the window instance is retained
        // and can be re-opened whenever requested.
        return true
    }

    public func windowWillClose(_ notification: Notification) {
        // Main window closed. The live wallpaper engine runs independently in the background.
    }
}
