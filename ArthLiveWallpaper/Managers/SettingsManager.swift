import Foundation
import ServiceManagement
import Combine

public enum DesktopHUDPosition: String, Codable, CaseIterable, Identifiable {
    case topRight = "Top Right"
    case topLeft = "Top Left"
    case center = "Center"
    case bottomCenter = "Bottom Center"
    case bottomRight = "Bottom Right"

    public var id: String { rawValue }
}

public enum DesktopHUDStyle: String, Codable, CaseIterable, Identifiable {
    case futuristicGlass = "Cyber Glass"
    case minimalClean = "Minimal Pure"
    case neonPulse = "Neon Glow"

    public var id: String { rawValue }
}

/// Manager responsible for persisting and publishing all user configuration options,
/// performance limits, scaling preferences, desktop HUD, and auto-rotation settings.
@MainActor
public final class SettingsManager: ObservableObject {
    public static let shared = SettingsManager()

    // MARK: - UserDefaults Keys

    private enum Keys {
        static let autoStartWallpaper = "Arth_autoStartWallpaper"
        static let batterySaver = "Arth_batterySaver"
        static let performanceMode = "Arth_performanceMode"
        static let pauseOnFullscreen = "Arth_pauseOnFullscreen"
        static let muteByDefault = "Arth_muteByDefault"
        static let scalingMode = "Arth_scalingMode"
        static let syncLockScreenWallpaper = "Arth_syncLockScreenWallpaper"
        static let lastActiveWallpaperID = "Arth_lastActiveWallpaperID"

        // Desktop HUD Widgets
        static let showDesktopHUD = "Arth_showDesktopHUD"
        static let hudPosition = "Arth_hudPosition"
        static let hudStyle = "Arth_hudStyle"
        static let hudShowSystemStats = "Arth_hudShowSystemStats"
        static let hudShowCPU = "Arth_hudShowCPU"
        static let hudShowRAM = "Arth_hudShowRAM"
        static let hudShowBattery = "Arth_hudShowBattery"
        static let hudShowClock = "Arth_hudShowClock"
        static let hudTimeFormat24H = "Arth_hudTimeFormat24H"

        // Auto-Rotation Playlist
        static let autoRotateEnabled = "Arth_autoRotateEnabled"
        static let rotateIntervalMinutes = "Arth_rotateIntervalMinutes"
        static let rotateFavoritesOnly = "Arth_rotateFavoritesOnly"

        // 3D Mouse Parallax
        static let mouseParallaxEnabled = "Arth_mouseParallaxEnabled"
        static let mouseParallaxIntensity = "Arth_mouseParallaxIntensity"

        // Autumn Leaves Simulation
        static let autumnLeavesEnabled = "Arth_autumnLeavesEnabled"
        static let leafDensity = "Arth_leafDensity"
        static let leafFallSpeed = "Arth_leafFallSpeed"
        static let leafWindIntensity = "Arth_leafWindIntensity"
    }

    private let defaults: UserDefaults
    private var isReloadingFromDefaults: Bool = false

    private func notifySettingsChanged() {
        guard !isReloadingFromDefaults else { return }
        WallpaperIPC.post(WallpaperIPC.settingsChanged)
    }

    // MARK: - Published Properties

    @Published public var syncLockScreenWallpaper: Bool {
        didSet {
            defaults.set(syncLockScreenWallpaper, forKey: Keys.syncLockScreenWallpaper)
            notifySettingsChanged()
        }
    }

    @Published public var autoStartWallpaper: Bool {
        didSet {
            defaults.set(autoStartWallpaper, forKey: Keys.autoStartWallpaper)
            notifySettingsChanged()
        }
    }

    @Published public var batterySaver: Bool {
        didSet {
            defaults.set(batterySaver, forKey: Keys.batterySaver)
            notifySettingsChanged()
        }
    }

    @Published public var performanceMode: PerformanceMode {
        didSet {
            defaults.set(performanceMode.rawValue, forKey: Keys.performanceMode)
            notifySettingsChanged()
        }
    }

    @Published public var pauseOnFullscreen: Bool {
        didSet {
            defaults.set(pauseOnFullscreen, forKey: Keys.pauseOnFullscreen)
            notifySettingsChanged()
        }
    }

    @Published public var muteByDefault: Bool {
        didSet {
            defaults.set(muteByDefault, forKey: Keys.muteByDefault)
            notifySettingsChanged()
        }
    }

    @Published public var scalingMode: WallpaperScalingMode {
        didSet {
            defaults.set(scalingMode.rawValue, forKey: Keys.scalingMode)
            notifySettingsChanged()
        }
    }

    @Published public var lastActiveWallpaperID: UUID? {
        didSet {
            if let id = lastActiveWallpaperID {
                defaults.set(id.uuidString, forKey: Keys.lastActiveWallpaperID)
            } else {
                defaults.removeObject(forKey: Keys.lastActiveWallpaperID)
            }
        }
    }

    @Published public var launchAtLogin: Bool {
        didSet { setLaunchAtLogin(launchAtLogin) }
    }

    // MARK: - Desktop HUD Settings
    @Published public var showDesktopHUD: Bool {
        didSet {
            defaults.set(showDesktopHUD, forKey: Keys.showDesktopHUD)
            NotificationCenter.default.post(name: NSNotification.Name("DesktopHUDSettingsChanged"), object: nil)
            notifySettingsChanged()
        }
    }

    @Published public var hudPosition: DesktopHUDPosition {
        didSet {
            defaults.set(hudPosition.rawValue, forKey: Keys.hudPosition)
            NotificationCenter.default.post(name: NSNotification.Name("DesktopHUDSettingsChanged"), object: nil)
            notifySettingsChanged()
        }
    }

    @Published public var hudStyle: DesktopHUDStyle {
        didSet {
            defaults.set(hudStyle.rawValue, forKey: Keys.hudStyle)
            NotificationCenter.default.post(name: NSNotification.Name("DesktopHUDSettingsChanged"), object: nil)
            notifySettingsChanged()
        }
    }

    @Published public var hudShowSystemStats: Bool {
        didSet {
            defaults.set(hudShowSystemStats, forKey: Keys.hudShowSystemStats)
            NotificationCenter.default.post(name: NSNotification.Name("DesktopHUDSettingsChanged"), object: nil)
            notifySettingsChanged()
        }
    }

    @Published public var hudShowCPU: Bool {
        didSet {
            defaults.set(hudShowCPU, forKey: Keys.hudShowCPU)
            NotificationCenter.default.post(name: NSNotification.Name("DesktopHUDSettingsChanged"), object: nil)
            notifySettingsChanged()
        }
    }

    @Published public var hudShowRAM: Bool {
        didSet {
            defaults.set(hudShowRAM, forKey: Keys.hudShowRAM)
            NotificationCenter.default.post(name: NSNotification.Name("DesktopHUDSettingsChanged"), object: nil)
            notifySettingsChanged()
        }
    }

    @Published public var hudShowBattery: Bool {
        didSet {
            defaults.set(hudShowBattery, forKey: Keys.hudShowBattery)
            NotificationCenter.default.post(name: NSNotification.Name("DesktopHUDSettingsChanged"), object: nil)
            notifySettingsChanged()
        }
    }

    @Published public var hudShowClock: Bool {
        didSet {
            defaults.set(hudShowClock, forKey: Keys.hudShowClock)
            NotificationCenter.default.post(name: NSNotification.Name("DesktopHUDSettingsChanged"), object: nil)
            notifySettingsChanged()
        }
    }

    @Published public var hudTimeFormat24H: Bool {
        didSet {
            defaults.set(hudTimeFormat24H, forKey: Keys.hudTimeFormat24H)
            NotificationCenter.default.post(name: NSNotification.Name("DesktopHUDSettingsChanged"), object: nil)
            notifySettingsChanged()
        }
    }

    // MARK: - Auto-Rotate Playlist
    @Published public var autoRotateEnabled: Bool {
        didSet {
            defaults.set(autoRotateEnabled, forKey: Keys.autoRotateEnabled)
            NotificationCenter.default.post(name: NSNotification.Name("AutoRotateSettingsChanged"), object: nil)
            notifySettingsChanged()
        }
    }

    @Published public var rotateIntervalMinutes: Int {
        didSet {
            defaults.set(rotateIntervalMinutes, forKey: Keys.rotateIntervalMinutes)
            NotificationCenter.default.post(name: NSNotification.Name("AutoRotateSettingsChanged"), object: nil)
            notifySettingsChanged()
        }
    }

    @Published public var rotateFavoritesOnly: Bool {
        didSet {
            defaults.set(rotateFavoritesOnly, forKey: Keys.rotateFavoritesOnly)
            NotificationCenter.default.post(name: NSNotification.Name("AutoRotateSettingsChanged"), object: nil)
            notifySettingsChanged()
        }
    }

    // MARK: - 3D Mouse Parallax
    @Published public var mouseParallaxEnabled: Bool {
        didSet {
            defaults.set(mouseParallaxEnabled, forKey: Keys.mouseParallaxEnabled)
            NotificationCenter.default.post(name: NSNotification.Name("MouseParallaxSettingsChanged"), object: nil)
            notifySettingsChanged()
        }
    }

    @Published public var mouseParallaxIntensity: Double {
        didSet {
            defaults.set(mouseParallaxIntensity, forKey: Keys.mouseParallaxIntensity)
            NotificationCenter.default.post(name: NSNotification.Name("MouseParallaxSettingsChanged"), object: nil)
            notifySettingsChanged()
        }
    }

    // MARK: - Falling Autumn Leaves Simulation
    @Published public var autumnLeavesEnabled: Bool {
        didSet {
            defaults.set(autumnLeavesEnabled, forKey: Keys.autumnLeavesEnabled)
            NotificationCenter.default.post(name: NSNotification.Name("AutumnLeavesSettingsChanged"), object: nil)
            notifySettingsChanged()
        }
    }

    @Published public var leafDensity: Double {
        didSet {
            defaults.set(leafDensity, forKey: Keys.leafDensity)
            NotificationCenter.default.post(name: NSNotification.Name("AutumnLeavesSettingsChanged"), object: nil)
            notifySettingsChanged()
        }
    }

    @Published public var leafFallSpeed: Double {
        didSet {
            defaults.set(leafFallSpeed, forKey: Keys.leafFallSpeed)
            NotificationCenter.default.post(name: NSNotification.Name("AutumnLeavesSettingsChanged"), object: nil)
            notifySettingsChanged()
        }
    }

    @Published public var leafWindIntensity: Double {
        didSet {
            defaults.set(leafWindIntensity, forKey: Keys.leafWindIntensity)
            NotificationCenter.default.post(name: NSNotification.Name("AutumnLeavesSettingsChanged"), object: nil)
            notifySettingsChanged()
        }
    }

    // MARK: - Initialization

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        // Register default values
        defaults.register(defaults: [
            Keys.autoStartWallpaper: true,
            Keys.syncLockScreenWallpaper: true,
            Keys.batterySaver: false,
            Keys.performanceMode: PerformanceMode.balanced.rawValue,
            Keys.pauseOnFullscreen: false,
            Keys.muteByDefault: true,
            Keys.scalingMode: WallpaperScalingMode.fill.rawValue,
            Keys.showDesktopHUD: true,
            Keys.hudPosition: DesktopHUDPosition.topRight.rawValue,
            Keys.hudStyle: DesktopHUDStyle.futuristicGlass.rawValue,
            Keys.hudShowSystemStats: true,
            Keys.hudShowCPU: true,
            Keys.hudShowRAM: true,
            Keys.hudShowBattery: true,
            Keys.hudShowClock: true,
            Keys.hudTimeFormat24H: false,
            Keys.autoRotateEnabled: false,
            Keys.rotateIntervalMinutes: 30,
            Keys.rotateFavoritesOnly: false,
            Keys.mouseParallaxEnabled: true,
            Keys.mouseParallaxIntensity: 1.0,
            Keys.autumnLeavesEnabled: true,
            Keys.leafDensity: 28.0,
            Keys.leafFallSpeed: 1.0,
            Keys.leafWindIntensity: 1.0
        ])

        self.autoStartWallpaper = defaults.bool(forKey: Keys.autoStartWallpaper)
        self.syncLockScreenWallpaper = defaults.bool(forKey: Keys.syncLockScreenWallpaper)
        self.batterySaver = defaults.bool(forKey: Keys.batterySaver)

        if let rawPerf = defaults.string(forKey: Keys.performanceMode),
           let mode = PerformanceMode(rawValue: rawPerf) {
            self.performanceMode = mode
        } else {
            self.performanceMode = .balanced
        }

        self.pauseOnFullscreen = defaults.bool(forKey: Keys.pauseOnFullscreen)
        self.muteByDefault = defaults.bool(forKey: Keys.muteByDefault)

        if let rawScaling = defaults.string(forKey: Keys.scalingMode),
           let mode = WallpaperScalingMode(rawValue: rawScaling) {
            self.scalingMode = mode
        } else {
            self.scalingMode = .fill
        }

        if let idString = defaults.string(forKey: Keys.lastActiveWallpaperID),
           let uuid = UUID(uuidString: idString) {
            self.lastActiveWallpaperID = uuid
        } else {
            self.lastActiveWallpaperID = nil
        }

        self.showDesktopHUD = defaults.bool(forKey: Keys.showDesktopHUD)

        if let rawPos = defaults.string(forKey: Keys.hudPosition),
           let pos = DesktopHUDPosition(rawValue: rawPos) {
            self.hudPosition = pos
        } else {
            self.hudPosition = .topRight
        }

        if let rawStyle = defaults.string(forKey: Keys.hudStyle),
           let style = DesktopHUDStyle(rawValue: rawStyle) {
            self.hudStyle = style
        } else {
            self.hudStyle = .futuristicGlass
        }

        self.hudShowSystemStats = defaults.bool(forKey: Keys.hudShowSystemStats)
        self.hudShowCPU = defaults.bool(forKey: Keys.hudShowCPU)
        self.hudShowRAM = defaults.bool(forKey: Keys.hudShowRAM)
        self.hudShowBattery = defaults.bool(forKey: Keys.hudShowBattery)
        self.hudShowClock = defaults.bool(forKey: Keys.hudShowClock)
        self.hudTimeFormat24H = defaults.bool(forKey: Keys.hudTimeFormat24H)

        self.autoRotateEnabled = defaults.bool(forKey: Keys.autoRotateEnabled)
        let interval = defaults.integer(forKey: Keys.rotateIntervalMinutes)
        self.rotateIntervalMinutes = interval > 0 ? interval : 30
        self.rotateFavoritesOnly = defaults.bool(forKey: Keys.rotateFavoritesOnly)

        self.mouseParallaxEnabled = defaults.bool(forKey: Keys.mouseParallaxEnabled)
        let intensity = defaults.double(forKey: Keys.mouseParallaxIntensity)
        self.mouseParallaxIntensity = intensity > 0 ? intensity : 1.0

        self.autumnLeavesEnabled = defaults.object(forKey: Keys.autumnLeavesEnabled) != nil ? defaults.bool(forKey: Keys.autumnLeavesEnabled) : true
        let density = defaults.double(forKey: Keys.leafDensity)
        self.leafDensity = density > 0 ? density : 28.0
        let speed = defaults.double(forKey: Keys.leafFallSpeed)
        self.leafFallSpeed = speed > 0 ? speed : 1.0
        let wind = defaults.double(forKey: Keys.leafWindIntensity)
        self.leafWindIntensity = wind > 0 ? wind : 1.0

        // Query current launch-at-login state from ServiceManagement
        self.launchAtLogin = (SMAppService.mainApp.status == .enabled)
    }

    // MARK: - Launch at Login Management

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            }
        } catch {
            NSLog("Failed to update Launch at Login state: %@", error.localizedDescription)
        }
    }

    /// Re-syncs the launch-at-login state with system service status.
    public func refreshLaunchAtLoginState() {
        self.launchAtLogin = (SMAppService.mainApp.status == .enabled)
    }

    /// Re-reads all HUD and runtime settings from standard UserDefaults.
    public func reloadFromDefaults() {
        isReloadingFromDefaults = true
        defer { isReloadingFromDefaults = false }

        self.autoStartWallpaper = defaults.bool(forKey: Keys.autoStartWallpaper)
        self.syncLockScreenWallpaper = defaults.bool(forKey: Keys.syncLockScreenWallpaper)
        self.batterySaver = defaults.bool(forKey: Keys.batterySaver)

        if let rawPerf = defaults.string(forKey: Keys.performanceMode),
           let mode = PerformanceMode(rawValue: rawPerf) {
            self.performanceMode = mode
        }

        self.pauseOnFullscreen = defaults.bool(forKey: Keys.pauseOnFullscreen)
        self.muteByDefault = defaults.bool(forKey: Keys.muteByDefault)

        if let rawScaling = defaults.string(forKey: Keys.scalingMode),
           let mode = WallpaperScalingMode(rawValue: rawScaling) {
            self.scalingMode = mode
        }

        self.showDesktopHUD = defaults.bool(forKey: Keys.showDesktopHUD)
        if let rawPos = defaults.string(forKey: Keys.hudPosition),
           let pos = DesktopHUDPosition(rawValue: rawPos) {
            self.hudPosition = pos
        }
        if let rawStyle = defaults.string(forKey: Keys.hudStyle),
           let style = DesktopHUDStyle(rawValue: rawStyle) {
            self.hudStyle = style
        }
        self.hudShowSystemStats = defaults.bool(forKey: Keys.hudShowSystemStats)
        self.hudShowCPU = defaults.bool(forKey: Keys.hudShowCPU)
        self.hudShowRAM = defaults.bool(forKey: Keys.hudShowRAM)
        self.hudShowBattery = defaults.bool(forKey: Keys.hudShowBattery)
        self.hudShowClock = defaults.bool(forKey: Keys.hudShowClock)
        self.hudTimeFormat24H = defaults.bool(forKey: Keys.hudTimeFormat24H)

        self.autoRotateEnabled = defaults.bool(forKey: Keys.autoRotateEnabled)
        let interval = defaults.integer(forKey: Keys.rotateIntervalMinutes)
        self.rotateIntervalMinutes = interval > 0 ? interval : 30
        self.rotateFavoritesOnly = defaults.bool(forKey: Keys.rotateFavoritesOnly)

        self.mouseParallaxEnabled = defaults.bool(forKey: Keys.mouseParallaxEnabled)
        let intensity = defaults.double(forKey: Keys.mouseParallaxIntensity)
        self.mouseParallaxIntensity = intensity > 0 ? intensity : 1.0

        self.autumnLeavesEnabled = defaults.object(forKey: Keys.autumnLeavesEnabled) != nil ? defaults.bool(forKey: Keys.autumnLeavesEnabled) : true
        let density = defaults.double(forKey: Keys.leafDensity)
        self.leafDensity = density > 0 ? density : 28.0
        let speed = defaults.double(forKey: Keys.leafFallSpeed)
        self.leafFallSpeed = speed > 0 ? speed : 1.0
        let wind = defaults.double(forKey: Keys.leafWindIntensity)
        self.leafWindIntensity = wind > 0 ? wind : 1.0

        NotificationCenter.default.post(name: NSNotification.Name("DesktopHUDSettingsChanged"), object: nil)
        NotificationCenter.default.post(name: NSNotification.Name("AutoRotateSettingsChanged"), object: nil)
        NotificationCenter.default.post(name: NSNotification.Name("MouseParallaxSettingsChanged"), object: nil)
        NotificationCenter.default.post(name: NSNotification.Name("AutumnLeavesSettingsChanged"), object: nil)
    }
}
