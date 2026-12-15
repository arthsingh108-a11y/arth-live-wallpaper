import Foundation
import AppKit
import Combine

/// Independent Background Wallpaper Service Agent.
/// Manages the desktop wallpaper windows and rendering loops in a dedicated process lifecycle
/// completely separate from the Main Control UI window.
///
/// Ensures:
/// 1. Closing the main UI window NEVER stops the wallpaper.
/// 2. Quitting the main UI application leaves the live wallpaper playing smoothly.
/// 3. Re-opening the app reconnects to the running background service without creating duplicates.
/// 4. Explicit "Stop Live Wallpaper" cleanly clears desktop windows and restores normal desktop.
@MainActor
public final class WallpaperServiceAgent: ObservableObject {
    public static let shared = WallpaperServiceAgent()

    #if SERVICE_TARGET
    public static let isServiceTarget: Bool = true
    #else
    public static let isServiceTarget: Bool = false
    #endif

    public static var isServiceProcess: Bool {
        if isServiceTarget { return true }
        if let id = Bundle.main.bundleIdentifier, id == "com.arth.livewallpaper.service" {
            return true
        }
        return CommandLine.arguments.contains("--service")
    }

    private var observers: [IPCObserverToken] = []
    private let pidFileURL: URL

    public init() {
        let appSupport = StorageService.shared.applicationSupportDirectory
        self.pidFileURL = appSupport.appendingPathComponent("service.pid")
    }

    // MARK: - PID File Management

    public func readServicePID() -> pid_t? {
        guard let data = try? Data(contentsOf: pidFileURL),
              let str = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              let pid = pid_t(str) else {
            return nil
        }
        // Verify if process is actually running
        if kill(pid, 0) == 0 {
            return pid
        } else {
            // Stale PID file
            try? FileManager.default.removeItem(at: pidFileURL)
            return nil
        }
    }

    public func writeServicePID() {
        try? StorageService.shared.ensureDirectoriesExist()
        let pidStr = "\(getpid())"
        try? pidStr.write(to: pidFileURL, atomically: true, encoding: .utf8)
    }

    public func removeServicePID() {
        try? FileManager.default.removeItem(at: pidFileURL)
    }

    public var isServiceRunning: Bool {
        // 1. Check via NSRunningApplication bundle ID
        let runningApps = NSRunningApplication.runningApplications(withBundleIdentifier: "com.arth.livewallpaper.service")
        if runningApps.contains(where: { !$0.isTerminated }) {
            return true
        }

        // 2. Check via PID file
        if let pid = readServicePID() {
            if pid == getpid() {
                return Self.isServiceProcess
            }
            return true
        }
        return false
    }

    // MARK: - Launch & Service Control

    /// Ensures the background service agent process is running.
    /// If not running, launches the dedicated ArthLiveWallpaperService helper bundle.
    public func ensureServiceRunning() {
        if isServiceRunning {
            NSLog("[WallpaperServiceAgent] Service is already running.")
            return
        }

        let bundleURL = Bundle.main.bundleURL
        let candidates: [URL] = [
            bundleURL.appendingPathComponent("Contents/Helpers/ArthLiveWallpaperService.app"),
            URL(fileURLWithPath: "/Applications/Arth Live Wallpaper.app/Contents/Helpers/ArthLiveWallpaperService.app"),
            bundleURL.appendingPathComponent("Contents/MacOS/ArthLiveWallpaperService"),
            bundleURL.appendingPathComponent("Contents/Helpers/ArthLiveWallpaperService"),
            URL(fileURLWithPath: "/Applications/Arth Live Wallpaper.app/Contents/MacOS/ArthLiveWallpaperService")
        ]

        for candidate in candidates {
            if FileManager.default.fileExists(atPath: candidate.path) {
                if candidate.pathExtension == "app" {
                    launchHelperApp(at: candidate)
                    return
                } else {
                    launchHelperBinary(at: candidate)
                    return
                }
            }
        }

        // Fallback: spawn current executable with --service flag
        if let execURL = Bundle.main.executableURL {
            launchHelperBinary(at: execURL, arguments: ["--service"])
        } else {
            NSLog("[WallpaperServiceAgent] ERROR: Cannot locate wallpaper runtime executable.")
        }
    }

    private func launchHelperApp(at appURL: URL) {
        NSLog("[WallpaperServiceAgent] Launching helper app at %@", appURL.path)
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        config.createsNewApplicationInstance = false

        NSWorkspace.shared.openApplication(at: appURL, configuration: config) { app, error in
            if let error = error {
                NSLog("[WallpaperServiceAgent] NSWorkspace openApplication failed: %@, trying binary direct launch", error.localizedDescription)
                let binaryURL = appURL.appendingPathComponent("Contents/MacOS/ArthLiveWallpaperService")
                if FileManager.default.fileExists(atPath: binaryURL.path) {
                    Task { @MainActor in
                        self.launchHelperBinary(at: binaryURL)
                    }
                }
            } else {
                NSLog("[WallpaperServiceAgent] Launched service helper successfully. PID: %d", app?.processIdentifier ?? 0)
            }
        }
    }

    private func launchHelperBinary(at binaryURL: URL, arguments: [String] = []) {
        NSLog("[WallpaperServiceAgent] Spawning helper binary at %@", binaryURL.path)
        do {
            let process = Process()
            process.executableURL = binaryURL
            process.arguments = arguments
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice

            try process.run()
            NSLog("[WallpaperServiceAgent] Spawned detached wallpaper service agent with PID: %d", process.processIdentifier)
        } catch {
            NSLog("[WallpaperServiceAgent] Failed to spawn wallpaper service binary: %@", error.localizedDescription)
        }
    }

    // MARK: - Service Mode Execution

    /// Entry point when launched as the background agent (`ArthLiveWallpaperService`).
    public func runAsService() {
        // Detach process session to guarantee survival against any parent lifecycle
        setsid()
        signal(SIGHUP, SIG_IGN)

        writeServicePID()
        NSApp.setActivationPolicy(.accessory)

        // Setup menu bar extra inside the service agent so it's always accessible
        MenuBarManager.shared.setupStatusItem()

        // Initialize engine and managers
        let engine = WallpaperEngine.shared
        let manager = WallpaperManager.shared

        setupIPCObservers()

        // Restore active wallpaper from settings
        if manager.activeLayeredSpec == nil && manager.activeWallpaper == nil {
            if let firstLayered = manager.layeredPresets.first {
                NSLog("[WallpaperServiceAgent] Defaulting to first layered preset: %@", firstLayered.name)
                manager.setActiveLayeredWallpaper(firstLayered)
                engine.applyLayeredWallpaper(firstLayered)
            } else if let firstWallpaper = manager.wallpapers.first {
                NSLog("[WallpaperServiceAgent] Defaulting to first imported wallpaper: %@", firstWallpaper.name)
                manager.setActiveWallpaper(firstWallpaper)
                engine.applyWallpaper(firstWallpaper)
            }
        } else if let activeLayered = manager.activeLayeredSpec {
            engine.applyLayeredWallpaper(activeLayered)
        } else if let activeVideo = manager.activeWallpaper {
            engine.applyWallpaper(activeVideo)
        }

        broadcastCurrentStatus()
        NSLog("[WallpaperServiceAgent] Service agent running smoothly in background.")
    }

    public func currentStatusPayload() -> WallpaperStatusPayload {
        let engine = WallpaperEngine.shared
        let manager = WallpaperManager.shared
        return WallpaperStatusPayload(
            isPlaying: engine.isPlaying,
            isEngineActive: engine.isEngineActive,
            isUserPaused: engine.isUserPaused,
            isSystemPaused: engine.isSystemPaused,
            systemPauseReason: engine.systemPauseReason,
            activeError: engine.activeError,
            wallpaperID: manager.activeWallpaper?.id.uuidString,
            layeredID: manager.activeLayeredSpec?.id.uuidString,
            name: manager.activeLayeredSpec?.name ?? manager.activeWallpaper?.name
        )
    }

    public func broadcastCurrentStatus() {
        let payload = currentStatusPayload()
        WallpaperIPC.broadcastStatus(payload)
    }

    private func setupIPCObservers() {
        // 1. Apply Video Wallpaper
        let obs1 = WallpaperIPC.observe(WallpaperIPC.applyWallpaper) { [weak self] notification in
            Task { @MainActor in
                if let idString = notification.userInfo?["id"] as? String,
                   let id = UUID(uuidString: idString) {
                    WallpaperManager.shared.loadLibrary()
                    if let wallpaper = WallpaperManager.shared.wallpapers.first(where: { $0.id == id }) {
                        WallpaperManager.shared.setActiveWallpaper(wallpaper)
                        WallpaperEngine.shared.applyWallpaper(wallpaper)
                        self?.broadcastCurrentStatus()
                    }
                }
            }
        }
        observers.append(obs1)

        // 2. Apply Layered Wallpaper
        let obs2 = WallpaperIPC.observe(WallpaperIPC.applyLayered) { [weak self] notification in
            Task { @MainActor in
                var targetSpec: LayeredWallpaperSpec? = nil
                if let jsonString = notification.userInfo?["specJSON"] as? String,
                   let data = jsonString.data(using: .utf8),
                   let decoded = try? JSONDecoder().decode(LayeredWallpaperSpec.self, from: data) {
                    targetSpec = decoded
                } else if let idString = notification.userInfo?["id"] as? String,
                          let id = UUID(uuidString: idString) {
                    targetSpec = WallpaperManager.shared.allLayeredWallpapers.first(where: { $0.id == id })
                }
                if let spec = targetSpec {
                    WallpaperManager.shared.setActiveLayeredWallpaper(spec)
                    WallpaperEngine.shared.applyLayeredWallpaper(spec)
                    self?.broadcastCurrentStatus()
                }
            }
        }
        observers.append(obs2)

        // 3. Pause
        let obs3 = WallpaperIPC.observe(WallpaperIPC.pause) { [weak self] _ in
            Task { @MainActor in
                WallpaperEngine.shared.pause()
                self?.broadcastCurrentStatus()
            }
        }
        observers.append(obs3)

        // 4. Resume
        let obs4 = WallpaperIPC.observe(WallpaperIPC.resume) { [weak self] _ in
            Task { @MainActor in
                WallpaperEngine.shared.resume()
                self?.broadcastCurrentStatus()
            }
        }
        observers.append(obs4)

        // 5. Toggle Play/Pause
        let obs5 = WallpaperIPC.observe(WallpaperIPC.toggle) { [weak self] _ in
            Task { @MainActor in
                WallpaperEngine.shared.togglePlayPause()
                self?.broadcastCurrentStatus()
            }
        }
        observers.append(obs5)

        // 6. Stop Wallpaper
        let obs6 = WallpaperIPC.observe(WallpaperIPC.stop) { [weak self] _ in
            Task { @MainActor in
                NSLog("[WallpaperServiceAgent] IPC stop received: removing wallpaper windows and restoring macOS desktop.")
                WallpaperEngine.shared.removeWallpaper()
                self?.broadcastCurrentStatus()
            }
        }
        observers.append(obs6)

        // 7. Ping -> Pong
        let obs7 = WallpaperIPC.observe(WallpaperIPC.ping) { [weak self] _ in
            Task { @MainActor in
                guard let self = self else { return }
                let payload = self.currentStatusPayload()
                WallpaperIPC.post(WallpaperIPC.pong, userInfo: payload.dictionary)
            }
        }
        observers.append(obs7)

        // 8. Open UI
        let obs8 = WallpaperIPC.observe(WallpaperIPC.openUI) { _ in
            Task { @MainActor in
                let mainAppURL = URL(fileURLWithPath: "/Applications/Arth Live Wallpaper.app")
                if FileManager.default.fileExists(atPath: mainAppURL.path) {
                    NSWorkspace.shared.openApplication(at: mainAppURL, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
                }
            }
        }
        observers.append(obs8)

        // 9. Quit All
        let obs9 = WallpaperIPC.observe(WallpaperIPC.quitAll) { [weak self] _ in
            Task { @MainActor in
                WallpaperEngine.shared.stopAll()
                self?.removeServicePID()
                NSApp.terminate(nil)
            }
        }
        observers.append(obs9)

        // 10. Next Wallpaper
        let obs10 = WallpaperIPC.observe(WallpaperIPC.nextWallpaper) { [weak self] _ in
            Task { @MainActor in
                WallpaperManager.shared.switchToNextWallpaper()
                self?.broadcastCurrentStatus()
            }
        }
        observers.append(obs10)

        // 11. Toggle Desktop HUD
        let obs11 = WallpaperIPC.observe(WallpaperIPC.toggleHUD) { _ in
            Task { @MainActor in
                SettingsManager.shared.showDesktopHUD.toggle()
            }
        }
        observers.append(obs11)

        // 12. Toggle Desktop Clock
        let obs12 = WallpaperIPC.observe(WallpaperIPC.toggleClock) { _ in
            Task { @MainActor in
                SettingsManager.shared.hudShowClock.toggle()
            }
        }
        observers.append(obs12)

        // 13. Toggle Desktop Stats (All)
        let obs13 = WallpaperIPC.observe(WallpaperIPC.toggleStats) { _ in
            Task { @MainActor in
                SettingsManager.shared.hudShowSystemStats.toggle()
            }
        }
        observers.append(obs13)

        // 14. Toggle CPU Gauge
        let obs14 = WallpaperIPC.observe(WallpaperIPC.toggleCPU) { _ in
            Task { @MainActor in
                SettingsManager.shared.hudShowCPU.toggle()
            }
        }
        observers.append(obs14)

        // 15. Toggle RAM Gauge
        let obs15 = WallpaperIPC.observe(WallpaperIPC.toggleRAM) { _ in
            Task { @MainActor in
                SettingsManager.shared.hudShowRAM.toggle()
            }
        }
        observers.append(obs15)

        // 16. Toggle Battery Gauge
        let obs16 = WallpaperIPC.observe(WallpaperIPC.toggleBattery) { _ in
            Task { @MainActor in
                SettingsManager.shared.hudShowBattery.toggle()
            }
        }
        observers.append(obs16)

        // 17. Settings Changed Sync
        let obs17 = WallpaperIPC.observe(WallpaperIPC.settingsChanged) { _ in
            Task { @MainActor in
                SettingsManager.shared.reloadFromDefaults()
            }
        }
        observers.append(obs17)
    }

    // MARK: - UI Mode Command Dispatchers

    public func dispatchNextWallpaper() {
        if !Self.isServiceProcess {
            WallpaperIPC.post(WallpaperIPC.nextWallpaper)
        } else {
            WallpaperManager.shared.switchToNextWallpaper()
            broadcastCurrentStatus()
        }
    }

    public func dispatchToggleHUD() {
        if !Self.isServiceProcess {
            WallpaperIPC.post(WallpaperIPC.toggleHUD)
        } else {
            SettingsManager.shared.showDesktopHUD.toggle()
        }
    }

    public func dispatchToggleClock() {
        if !Self.isServiceProcess {
            WallpaperIPC.post(WallpaperIPC.toggleClock)
        } else {
            SettingsManager.shared.hudShowClock.toggle()
        }
    }

    public func dispatchToggleStats() {
        if !Self.isServiceProcess {
            WallpaperIPC.post(WallpaperIPC.toggleStats)
        } else {
            SettingsManager.shared.hudShowSystemStats.toggle()
        }
    }

    public func dispatchToggleCPU() {
        if !Self.isServiceProcess {
            WallpaperIPC.post(WallpaperIPC.toggleCPU)
        } else {
            SettingsManager.shared.hudShowCPU.toggle()
        }
    }

    public func dispatchToggleRAM() {
        if !Self.isServiceProcess {
            WallpaperIPC.post(WallpaperIPC.toggleRAM)
        } else {
            SettingsManager.shared.hudShowRAM.toggle()
        }
    }

    public func dispatchToggleBattery() {
        if !Self.isServiceProcess {
            WallpaperIPC.post(WallpaperIPC.toggleBattery)
        } else {
            SettingsManager.shared.hudShowBattery.toggle()
        }
    }

    public func dispatchApplyWallpaper(_ wallpaper: Wallpaper) {
        if !Self.isServiceProcess {
            WallpaperIPC.post(WallpaperIPC.applyWallpaper, userInfo: ["id": wallpaper.id.uuidString])
        } else {
            WallpaperEngine.shared.applyWallpaper(wallpaper)
            broadcastCurrentStatus()
        }
    }

    public func dispatchApplyLayered(_ spec: LayeredWallpaperSpec) {
        if !Self.isServiceProcess {
            WallpaperIPC.post(WallpaperIPC.applyLayered, userInfo: ["id": spec.id.uuidString])
        } else {
            WallpaperEngine.shared.applyLayeredWallpaper(spec)
            broadcastCurrentStatus()
        }
    }

    public func dispatchPause() {
        if !Self.isServiceProcess {
            WallpaperIPC.post(WallpaperIPC.pause)
        } else {
            WallpaperEngine.shared.pause()
            broadcastCurrentStatus()
        }
    }

    public func dispatchResume() {
        if !Self.isServiceProcess {
            WallpaperIPC.post(WallpaperIPC.resume)
        } else {
            WallpaperEngine.shared.resume()
            broadcastCurrentStatus()
        }
    }

    public func dispatchToggle() {
        if !Self.isServiceProcess {
            WallpaperIPC.post(WallpaperIPC.toggle)
        } else {
            WallpaperEngine.shared.togglePlayPause()
            broadcastCurrentStatus()
        }
    }

    public func dispatchStop() {
        if !Self.isServiceProcess {
            WallpaperIPC.post(WallpaperIPC.stop)
        } else {
            WallpaperEngine.shared.removeWallpaper()
            broadcastCurrentStatus()
        }
    }

    public func dispatchQuitAll() {
        if !Self.isServiceProcess {
            WallpaperIPC.post(WallpaperIPC.quitAll)
        }
        WallpaperEngine.shared.stopAll()
        removeServicePID()
    }
}
