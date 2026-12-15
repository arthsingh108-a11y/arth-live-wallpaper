import Foundation

/// Inter-process communication contract between the Main Control UI and the Background Wallpaper Service Agent.
/// Uses Darwin DistributedNotificationCenter with .deliverImmediately suspension behavior
/// to guarantee instant notification delivery to background agent processes.
public final class IPCObserverToken: NSObject {
    private let block: (Notification) -> Void
    public let name: Notification.Name

    public init(name: Notification.Name, block: @escaping (Notification) -> Void) {
        self.name = name
        self.block = block
        super.init()
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handleNotification(_:)),
            name: name,
            object: nil,
            suspensionBehavior: .deliverImmediately
        )
    }

    @objc private func handleNotification(_ notification: Notification) {
        block(notification)
    }

    deinit {
        DistributedNotificationCenter.default().removeObserver(self)
    }
}

public struct WallpaperStatusPayload {
    public let isPlaying: Bool
    public let isEngineActive: Bool
    public let isUserPaused: Bool
    public let isSystemPaused: Bool
    public let systemPauseReason: String?
    public let activeError: String?
    public let wallpaperID: String?
    public let layeredID: String?
    public let name: String?

    public init(
        isPlaying: Bool,
        isEngineActive: Bool,
        isUserPaused: Bool = false,
        isSystemPaused: Bool = false,
        systemPauseReason: String? = nil,
        activeError: String? = nil,
        wallpaperID: String? = nil,
        layeredID: String? = nil,
        name: String? = nil
    ) {
        self.isPlaying = isPlaying
        self.isEngineActive = isEngineActive
        self.isUserPaused = isUserPaused
        self.isSystemPaused = isSystemPaused
        self.systemPauseReason = systemPauseReason
        self.activeError = activeError
        self.wallpaperID = wallpaperID
        self.layeredID = layeredID
        self.name = name
    }

    public var dictionary: [String: Any] {
        var d: [String: Any] = [
            "isPlaying": isPlaying,
            "isEngineActive": isEngineActive,
            "isUserPaused": isUserPaused,
            "isSystemPaused": isSystemPaused
        ]
        if let s = systemPauseReason { d["systemPauseReason"] = s }
        if let e = activeError { d["activeError"] = e }
        if let w = wallpaperID { d["wallpaperID"] = w }
        if let l = layeredID { d["layeredID"] = l }
        if let n = name { d["name"] = n }
        return d
    }

    public init(dictionary: [AnyHashable: Any]) {
        self.isPlaying = dictionary["isPlaying"] as? Bool ?? false
        self.isEngineActive = dictionary["isEngineActive"] as? Bool ?? false
        self.isUserPaused = dictionary["isUserPaused"] as? Bool ?? false
        self.isSystemPaused = dictionary["isSystemPaused"] as? Bool ?? false
        self.systemPauseReason = dictionary["systemPauseReason"] as? String
        self.activeError = dictionary["activeError"] as? String
        self.wallpaperID = dictionary["wallpaperID"] as? String
        self.layeredID = dictionary["layeredID"] as? String
        self.name = dictionary["name"] as? String
    }
}

public struct WallpaperIPC {
    public static let prefix = "com.arth.livewallpaper.ipc."

    public static let applyWallpaper = Notification.Name(prefix + "applyWallpaper")
    public static let applyLayered = Notification.Name(prefix + "applyLayered")
    public static let pause = Notification.Name(prefix + "pause")
    public static let resume = Notification.Name(prefix + "resume")
    public static let toggle = Notification.Name(prefix + "toggle")
    public static let stop = Notification.Name(prefix + "stop")
    public static let ping = Notification.Name(prefix + "ping")
    public static let pong = Notification.Name(prefix + "pong")
    public static let statusChanged = Notification.Name(prefix + "statusChanged")
    public static let openUI = Notification.Name(prefix + "openUI")
    public static let quitAll = Notification.Name(prefix + "quitAll")
    public static let nextWallpaper = Notification.Name(prefix + "nextWallpaper")
    public static let toggleHUD = Notification.Name(prefix + "toggleHUD")
    public static let toggleClock = Notification.Name(prefix + "toggleClock")
    public static let toggleStats = Notification.Name(prefix + "toggleStats")
    public static let toggleCPU = Notification.Name(prefix + "toggleCPU")
    public static let toggleRAM = Notification.Name(prefix + "toggleRAM")
    public static let toggleBattery = Notification.Name(prefix + "toggleBattery")
    public static let settingsChanged = Notification.Name(prefix + "settingsChanged")

    public static func post(_ name: Notification.Name, userInfo: [AnyHashable: Any]? = nil) {
        DistributedNotificationCenter.default().postNotificationName(
            name,
            object: nil,
            userInfo: userInfo,
            deliverImmediately: true
        )
    }

    public static func broadcastStatus(_ payload: WallpaperStatusPayload) {
        post(statusChanged, userInfo: payload.dictionary)
    }

    public static func observe(_ name: Notification.Name, using block: @escaping (Notification) -> Void) -> IPCObserverToken {
        IPCObserverToken(name: name, block: block)
    }

    public static func removeObserver(_ token: IPCObserverToken) {
        DistributedNotificationCenter.default().removeObserver(token)
    }
}
