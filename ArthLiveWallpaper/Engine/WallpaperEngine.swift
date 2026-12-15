import Foundation
import AppKit
import AVFoundation
import Combine

/// Core wallpaper playback orchestration engine.
/// Maintains desktop windows and synchronized AVQueuePlayer/AVPlayerLooper instances per display.
///
/// Architecturally split between:
/// 1. UI Client Mode (Control App): Pure IPC client that dispatches commands and reflects status.
///    Under NO circumstances does the Control App create desktop wallpaper windows or players.
/// 2. Background Service Mode (Wallpaper Runtime): Owns desktop windows at kCGDesktopWindowLevel,
///    rendering loops, display change handlers, and video playback.
@MainActor
public final class WallpaperEngine: ObservableObject {
    public static let shared = WallpaperEngine()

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

    // MARK: - Internal Unit (Service Mode Only)

    @MainActor
    private final class PlaybackUnit {
        let window: DesktopWallpaperWindow
        var player: AVQueuePlayer?
        var looper: AVPlayerLooper?
        var item: AVPlayerItem?
        var layeredSpec: LayeredWallpaperSpec?

        init(window: DesktopWallpaperWindow, player: AVQueuePlayer? = nil, layeredSpec: LayeredWallpaperSpec? = nil) {
            self.window = window
            self.player = player
            self.layeredSpec = layeredSpec
        }

        func tearDown() {
            looper?.disableLooping()
            looper = nil
            player?.pause()
            player?.removeAllItems()
            player = nil
            item = nil
            layeredSpec = nil
            window.detachAll()
        }
    }

    // MARK: - State

    @Published public private(set) var isPlaying: Bool = false
    @Published public private(set) var isUserPaused: Bool = false
    @Published public private(set) var isSystemPaused: Bool = false
    @Published public private(set) var systemPauseReason: String? = nil
    @Published public private(set) var isEngineActive: Bool = false
    @Published public private(set) var activeError: String? = nil
    @Published public private(set) var activeLayeredSpec: LayeredWallpaperSpec? = nil
    @Published public private(set) var activeWallpaper: Wallpaper?

    private var playbackUnits: [CGDirectDisplayID: PlaybackUnit] = [:]

    // MARK: - Dependencies

    private let wallpaperManager: WallpaperManager
    private let displayManager: DisplayManager
    private let settingsManager: SettingsManager
    private let powerService: PowerService

    private var cancellables = Set<AnyCancellable>()
    private var fullscreenTimer: Timer?
    private var isScreenLocked: Bool = false
    private var isScreenAsleep: Bool = false

    private var clientIPCObservers: [IPCObserverToken] = []

    // MARK: - Initialization

    public init(
        wallpaperManager: WallpaperManager? = nil,
        displayManager: DisplayManager? = nil,
        settingsManager: SettingsManager? = nil,
        powerService: PowerService = .shared
    ) {
        self.wallpaperManager = wallpaperManager ?? .shared
        self.displayManager = displayManager ?? .shared
        self.settingsManager = settingsManager ?? .shared
        self.powerService = powerService

        if !Self.isServiceProcess {
            // UI Client Mode: Do NOT own desktop windows. Observe IPC and dispatch commands.
            NSLog("[WallpaperEngine] Initializing in UI Client Mode (NO desktop windows created).")
            setupClientIPCObservers()
            WallpaperIPC.post(WallpaperIPC.ping)
            return
        }

        // Service Mode: Own desktop windows, playback units, and display link
        NSLog("[WallpaperEngine] Initializing in Background Service Mode (Desktop Window Owner).")
        setupBindings()
        setupSystemObservers()
        startFullscreenMonitor()

        // Sync with initial manager state
        if self.activeLayeredSpec == nil && self.activeWallpaper == nil {
            if let currentLayered = self.wallpaperManager.activeLayeredSpec {
                applyLayeredWallpaper(currentLayered)
            } else if let current = self.wallpaperManager.activeWallpaper {
                applyWallpaper(current)
            }
        }
    }

    deinit {
        fullscreenTimer?.invalidate()
    }

    // MARK: - Client Mode IPC Observers

    private func setupClientIPCObservers() {
        let obs1 = WallpaperIPC.observe(WallpaperIPC.pong) { [weak self] notif in
            Task { @MainActor in
                self?.handleStatusNotification(notif)
            }
        }
        let obs2 = WallpaperIPC.observe(WallpaperIPC.statusChanged) { [weak self] notif in
            Task { @MainActor in
                self?.handleStatusNotification(notif)
            }
        }
        clientIPCObservers.append(contentsOf: [obs1, obs2])
    }

    private func handleStatusNotification(_ notif: Notification) {
        guard let userInfo = notif.userInfo else { return }
        let payload = WallpaperStatusPayload(dictionary: userInfo)

        self.isPlaying = payload.isPlaying
        self.isEngineActive = payload.isEngineActive
        self.isUserPaused = payload.isUserPaused
        self.isSystemPaused = payload.isSystemPaused
        self.systemPauseReason = payload.systemPauseReason
        self.activeError = payload.activeError

        if let wid = payload.wallpaperID, let uuid = UUID(uuidString: wid) {
            if let found = wallpaperManager.wallpapers.first(where: { $0.id == uuid }) {
                self.activeWallpaper = found
                self.activeLayeredSpec = nil
                wallpaperManager.activeWallpaper = found
                wallpaperManager.activeLayeredSpec = nil
            }
        } else if let lid = payload.layeredID, let uuid = UUID(uuidString: lid) {
            if let found = wallpaperManager.allLayeredWallpapers.first(where: { $0.id == uuid }) {
                self.activeLayeredSpec = found
                self.activeWallpaper = nil
                wallpaperManager.activeLayeredSpec = found
                wallpaperManager.activeWallpaper = nil
            }
        } else if !payload.isEngineActive {
            self.activeWallpaper = nil
            self.activeLayeredSpec = nil
            wallpaperManager.activeWallpaper = nil
            wallpaperManager.activeLayeredSpec = nil
        }
    }

    // MARK: - Service Mode Bindings & System Observers

    private func setupBindings() {
        wallpaperManager.$activeLayeredSpec
            .receive(on: DispatchQueue.main)
            .sink { [weak self] spec in
                guard let self = self, Self.isServiceProcess else { return }
                if let spec = spec {
                    if self.activeLayeredSpec?.id != spec.id {
                        self.applyLayeredWallpaper(spec)
                    }
                } else if self.wallpaperManager.activeWallpaper == nil, self.activeLayeredSpec != nil {
                    self.applyWallpaper(nil)
                }
            }
            .store(in: &cancellables)

        wallpaperManager.$activeWallpaper
            .receive(on: DispatchQueue.main)
            .sink { [weak self] wallpaper in
                guard let self = self, Self.isServiceProcess else { return }
                if let wallpaper = wallpaper {
                    if self.activeWallpaper?.id != wallpaper.id {
                        self.applyWallpaper(wallpaper)
                    }
                } else if self.wallpaperManager.activeLayeredSpec == nil, self.activeWallpaper != nil {
                    self.applyWallpaper(nil)
                }
            }
            .store(in: &cancellables)

        displayManager.displayChanges
            .receive(on: DispatchQueue.main)
            .sink { [weak self] changes in
                guard let self = self, Self.isServiceProcess else { return }
                self.handleDisplayChanges(changes)
            }
            .store(in: &cancellables)

        settingsManager.$scalingMode
            .receive(on: DispatchQueue.main)
            .sink { [weak self] mode in
                guard let self = self, Self.isServiceProcess else { return }
                self.updateScalingMode(mode)
            }
            .store(in: &cancellables)

        settingsManager.$muteByDefault
            .receive(on: DispatchQueue.main)
            .sink { [weak self] muted in
                guard let self = self, Self.isServiceProcess else { return }
                self.updateMuteState(muted)
            }
            .store(in: &cancellables)

        settingsManager.$performanceMode
            .receive(on: DispatchQueue.main)
            .sink { [weak self] mode in
                guard let self = self, Self.isServiceProcess else { return }
                self.updatePerformanceLimits(mode)
            }
            .store(in: &cancellables)

        powerService.powerStateDidChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in
                guard let self = self, Self.isServiceProcess else { return }
                self.evaluateSystemConditions()
            }
            .store(in: &cancellables)

        settingsManager.$batterySaver
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self, Self.isServiceProcess else { return }
                self.evaluateSystemConditions()
            }
            .store(in: &cancellables)

        settingsManager.$pauseOnFullscreen
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self, Self.isServiceProcess else { return }
                self.evaluateSystemConditions()
            }
            .store(in: &cancellables)
    }

    private func setupSystemObservers() {
        let wsCenter = NSWorkspace.shared.notificationCenter

        wsCenter.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.isScreenAsleep = true
                self?.evaluateSystemConditions()
            }
        }

        wsCenter.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.isScreenAsleep = false
                self?.evaluateSystemConditions()
            }
        }

        wsCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self = self, self.settingsManager.pauseOnFullscreen else { return }
                self.evaluateSystemConditions()
            }
        }

        wsCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self = self, self.settingsManager.pauseOnFullscreen else { return }
                self.evaluateSystemConditions()
            }
        }

        let distCenter = DistributedNotificationCenter.default()
        distCenter.addObserver(forName: NSNotification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.isScreenLocked = true
                self?.evaluateSystemConditions()
            }
        }

        distCenter.addObserver(forName: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.isScreenLocked = false
                self?.evaluateSystemConditions()
            }
        }
    }

    private func startFullscreenMonitor() {
        fullscreenTimer = Timer.scheduledTimer(withTimeInterval: 4.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self = self, self.settingsManager.pauseOnFullscreen else { return }
                self.evaluateSystemConditions()
            }
        }
    }

    // MARK: - Playback Control Commands

    public func pause() {
        if !Self.isServiceProcess {
            WallpaperIPC.post(WallpaperIPC.pause)
            self.isUserPaused = true
            self.isPlaying = false
            return
        }
        isUserPaused = true
        pauseAllPlayers()
    }

    public func resume() {
        if !Self.isServiceProcess {
            WallpaperIPC.post(WallpaperIPC.resume)
            self.isUserPaused = false
            self.isSystemPaused = false
            self.systemPauseReason = nil
            self.isPlaying = true
            return
        }
        isUserPaused = false
        isSystemPaused = false
        systemPauseReason = nil
        resumeAllPlayers()
    }

    public func togglePlayPause() {
        if !Self.isServiceProcess {
            WallpaperIPC.post(WallpaperIPC.toggle)
            self.isPlaying.toggle()
            return
        }
        if isPlaying {
            pause()
        } else {
            resume()
        }
    }

    private func pauseAllPlayers() {
        for unit in playbackUnits.values {
            unit.player?.pause()
            unit.window.pause()
        }
        self.isPlaying = false
    }

    private func resumeAllPlayers() {
        guard activeWallpaper != nil || activeLayeredSpec != nil else { return }
        for unit in playbackUnits.values {
            unit.window.showWallpaper()
            unit.player?.playImmediately(atRate: 1.0)
            unit.window.resume()
        }
        self.isPlaying = true
    }

    // MARK: - Dynamic State Evaluation

    private func evaluateSystemConditions() {
        if isUserPaused { return }

        if isScreenAsleep {
            applySystemPause(reason: "Display is asleep")
            return
        }
        if isScreenLocked {
            applySystemPause(reason: "Screen is locked")
            return
        }
        if powerService.shouldPauseForBattery(batterySaverEnabled: settingsManager.batterySaver) {
            applySystemPause(reason: "Battery Saver mode active")
            return
        }
        if settingsManager.pauseOnFullscreen && isAnyAppFullscreen() {
            applySystemPause(reason: "Another app is full screen")
            return
        }

        if isSystemPaused {
            self.isSystemPaused = false
            self.systemPauseReason = nil
            resumeAllPlayers()
        }
    }

    private func applySystemPause(reason: String) {
        self.isSystemPaused = true
        self.systemPauseReason = reason
        pauseAllPlayers()
    }

    private func isAnyAppFullscreen() -> Bool {
        if NSMenu.menuBarVisible() { return false }
        guard let frontmostApp = NSWorkspace.shared.frontmostApplication,
              frontmostApp.bundleIdentifier != Bundle.main.bundleIdentifier,
              frontmostApp.bundleIdentifier != "com.apple.finder" else {
            return false
        }

        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let windowInfoList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return false
        }

        let screens = NSScreen.screens
        for info in windowInfoList {
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid == frontmostApp.processIdentifier,
                  let boundsDict = info[kCGWindowBounds as String] as? [String: Any],
                  let windowBounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) else {
                continue
            }

            for screen in screens {
                let screenFrame = screen.frame
                if abs(windowBounds.width - screenFrame.width) < 2 && abs(windowBounds.height - screenFrame.height) < 2 {
                    return true
                }
            }
        }
        return false
    }

    // MARK: - Apply Layered Wallpaper

    /// Applies a multi-layered procedural animated wallpaper across all active displays.
    public func applyLayeredWallpaper(_ spec: LayeredWallpaperSpec) {
        if !Self.isServiceProcess {
            NSLog("[WallpaperEngine-Client] Dispatching applyLayered: %@", spec.name)
            var userInfo: [String: Any] = ["id": spec.id.uuidString]
            if let data = try? JSONEncoder().encode(spec),
               let jsonString = String(data: data, encoding: .utf8) {
                userInfo["specJSON"] = jsonString
            }
            WallpaperIPC.post(WallpaperIPC.applyLayered, userInfo: userInfo)
            self.activeLayeredSpec = spec
            self.activeWallpaper = nil
            self.isPlaying = true
            self.isEngineActive = true
            return
        }

        NSLog("[WallpaperEngine-Service] Applying layered wallpaper: %@", spec.name)
        self.activeLayeredSpec = spec
        self.activeWallpaper = nil
        self.isUserPaused = false
        self.isSystemPaused = false
        self.systemPauseReason = nil
        self.activeError = nil

        if displayManager.displays.isEmpty {
            displayManager.refreshDisplays(notifyChanges: false)
        }

        for (id, displayInfo) in displayManager.displays {
            configureLayeredUnit(for: id, displayInfo: displayInfo, spec: spec)
        }

        resumeAllPlayers()
        self.isEngineActive = true
    }

    private func configureLayeredUnit(for id: CGDirectDisplayID, displayInfo: DisplayInfo, spec: LayeredWallpaperSpec) {
        let window: DesktopWallpaperWindow
        if let existing = playbackUnits[id] {
            existing.looper?.disableLooping()
            existing.looper = nil
            existing.player?.pause()
            existing.player?.removeAllItems()
            existing.player = nil
            existing.item = nil
            existing.window.updateFrame(displayInfo.frame)
            window = existing.window
        } else {
            window = DesktopWallpaperWindow(screen: displayInfo.screen, displayID: id)
        }

        let unit = PlaybackUnit(window: window, layeredSpec: spec)
        playbackUnits[id] = unit

        window.attachLayeredWallpaper(spec)
        window.showWallpaper()
    }

    // MARK: - Apply Video Wallpaper

    /// Applies a newly selected video/GIF wallpaper across all active displays.
    public func applyWallpaper(_ wallpaper: Wallpaper?) {
        if !Self.isServiceProcess {
            if let wallpaper = wallpaper {
                NSLog("[WallpaperEngine-Client] Dispatching applyWallpaper: %@", wallpaper.name)
                WallpaperIPC.post(WallpaperIPC.applyWallpaper, userInfo: ["id": wallpaper.id.uuidString])
                self.activeWallpaper = wallpaper
                self.activeLayeredSpec = nil
                self.isPlaying = true
                self.isEngineActive = true
            } else {
                NSLog("[WallpaperEngine-Client] Dispatching stop wallpaper.")
                WallpaperIPC.post(WallpaperIPC.stop)
                self.activeWallpaper = nil
                self.activeLayeredSpec = nil
                self.isPlaying = false
                self.isEngineActive = false
            }
            return
        }

        NSLog("[WallpaperEngine-Service] Applying video wallpaper: %@", wallpaper?.name ?? "nil")
        self.activeWallpaper = wallpaper
        self.activeLayeredSpec = nil

        guard let wallpaper = wallpaper else {
            stopAll()
            self.isEngineActive = false
            self.activeError = nil
            return
        }

        let mediaURL = wallpaperManager.fileURL(for: wallpaper)
        guard FileManager.default.fileExists(atPath: mediaURL.path) else {
            stopAll()
            self.isEngineActive = false
            self.activeError = "Unable to set live wallpaper: Media file not found at \(mediaURL.lastPathComponent)"
            return
        }

        self.isUserPaused = false
        self.isSystemPaused = false
        self.systemPauseReason = nil
        self.activeError = nil

        if displayManager.displays.isEmpty {
            displayManager.refreshDisplays(notifyChanges: false)
        }

        for (id, displayInfo) in displayManager.displays {
            configurePlaybackUnit(for: id, displayInfo: displayInfo, mediaURL: mediaURL)
        }

        resumeAllPlayers()
        self.isEngineActive = true
    }

    /// Completely removes live desktop wallpaper and returns to the normal static macOS background.
    public func removeWallpaper() {
        if !Self.isServiceProcess {
            NSLog("[WallpaperEngine-Client] Requesting removeWallpaper via IPC.")
            WallpaperIPC.post(WallpaperIPC.stop)
            self.activeWallpaper = nil
            self.activeLayeredSpec = nil
            self.isPlaying = false
            self.isEngineActive = false
            self.wallpaperManager.setActiveWallpaper(nil)
            self.wallpaperManager.setActiveLayeredWallpaper(nil)
            return
        }

        NSLog("[WallpaperEngine-Service] Removing wallpaper windows and restoring macOS desktop.")
        stopAll()
        self.activeWallpaper = nil
        self.activeLayeredSpec = nil
        self.isEngineActive = false
        self.activeError = nil
        self.wallpaperManager.setActiveWallpaper(nil)
        self.wallpaperManager.setActiveLayeredWallpaper(nil)
    }

    private func configurePlaybackUnit(for id: CGDirectDisplayID, displayInfo: DisplayInfo, mediaURL: URL) {
        let window: DesktopWallpaperWindow
        if let existing = playbackUnits[id] {
            existing.looper?.disableLooping()
            existing.looper = nil
            existing.player?.pause()
            existing.player?.removeAllItems()
            existing.layeredSpec = nil
            existing.window.updateFrame(displayInfo.frame)
            window = existing.window
        } else {
            window = DesktopWallpaperWindow(screen: displayInfo.screen, displayID: id)
        }

        let player = AVQueuePlayer()
        player.actionAtItemEnd = .none
        player.isMuted = settingsManager.muteByDefault
        player.volume = settingsManager.muteByDefault ? 0.0 : 1.0
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.automaticallyWaitsToMinimizeStalling = false

        let unit = PlaybackUnit(window: window, player: player)
        playbackUnits[id] = unit

        window.attachPlayer(player, gravity: settingsManager.scalingMode.videoGravity)
        window.showWallpaper()

        let asset = AVURLAsset(url: mediaURL)
        let item = AVPlayerItem(asset: asset)
        unit.item = item

        if let maxRes = settingsManager.performanceMode.preferredMaximumResolution {
            item.preferredMaximumResolution = maxRes
        }
        if let maxBitrate = settingsManager.performanceMode.preferredPeakBitRate {
            item.preferredPeakBitRate = maxBitrate
        }

        let looper = AVPlayerLooper(player: player, templateItem: item)
        unit.looper = looper
    }

    // MARK: - Display Changes

    private func handleDisplayChanges(_ changes: [DisplayChange]) {
        for change in changes {
            switch change {
            case .added(let info):
                if let layered = activeLayeredSpec {
                    configureLayeredUnit(for: info.id, displayInfo: info, spec: layered)
                } else if let wallpaper = activeWallpaper {
                    let mediaURL = wallpaperManager.fileURL(for: wallpaper)
                    if FileManager.default.fileExists(atPath: mediaURL.path) {
                        configurePlaybackUnit(for: info.id, displayInfo: info, mediaURL: mediaURL)
                    }
                }
            case .removed(let id):
                playbackUnits[id]?.tearDown()
                playbackUnits.removeValue(forKey: id)
            case .frameChanged(let info):
                playbackUnits[info.id]?.window.updateFrame(info.frame)
            }
        }
    }

    public func stopAll() {
        for (_, unit) in playbackUnits {
            unit.tearDown()
        }
        playbackUnits.removeAll()
        self.isPlaying = false
        self.isEngineActive = false
    }

    // MARK: - Setting Propagation

    private func updateScalingMode(_ mode: WallpaperScalingMode) {
        for unit in playbackUnits.values {
            unit.window.updateGravity(mode.videoGravity)
        }
    }

    private func updateMuteState(_ muted: Bool) {
        for unit in playbackUnits.values {
            unit.player?.isMuted = muted
        }
    }

    private func updatePerformanceLimits(_ mode: PerformanceMode) {
        for unit in playbackUnits.values {
            if let maxRes = mode.preferredMaximumResolution {
                unit.item?.preferredMaximumResolution = maxRes
            }
            if let maxBitrate = mode.preferredPeakBitRate {
                unit.item?.preferredPeakBitRate = maxBitrate
            }
        }
    }
}
