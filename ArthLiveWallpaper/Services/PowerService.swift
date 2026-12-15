import Foundation
import Combine
import IOKit.ps

/// Service that monitors AC / Battery power source state and macOS Low Power Mode.
/// Emits updates so the wallpaper engine can pause playback to conserve battery.
public final class PowerService: @unchecked Sendable {
    public static let shared = PowerService()

    public let powerStateDidChange = PassthroughSubject<Void, Never>()

    private var runLoopSource: CFRunLoopSource?
    private var powerStateObserver: NSObjectProtocol?

    public init() {
        startMonitoring()
    }

    deinit {
        stopMonitoring()
    }

    // MARK: - State Inspection

    /// Indicates whether the machine is currently running on battery power (unplugged from AC).
    public var isOnBattery: Bool {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else {
            return false
        }
        guard let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] else {
            return false
        }
        for source in sources {
            if let description = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any] {
                if let state = description[kIOPSPowerSourceStateKey as String] as? String {
                    if state == (kIOPSBatteryPowerValue as String) {
                        return true
                    }
                }
            }
        }
        return false
    }

    /// Current battery charge percentage (0 - 100), or nil if on desktop Mac or cannot be queried.
    public var batteryLevel: Int? {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else {
            return nil
        }
        guard let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] else {
            return nil
        }
        for source in sources {
            if let description = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any] {
                if let current = description[kIOPSCurrentCapacityKey as String] as? Int,
                   let max = description[kIOPSMaxCapacityKey as String] as? Int, max > 0 {
                    return Int(Double(current) / Double(max) * 100.0)
                }
            }
        }
        return nil
    }

    /// Indicates whether macOS system-wide Low Power Mode is enabled.
    public var isLowPowerModeEnabled: Bool {
        ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    /// Evaluates if wallpaper playback should pause based on power conservation settings.
    public func shouldPauseForBattery(batterySaverEnabled: Bool) -> Bool {
        // System-wide Low Power Mode always triggers pause
        if isLowPowerModeEnabled {
            return true
        }

        // Only evaluate battery if user explicitly opted into Battery Saver
        guard batterySaverEnabled else { return false }

        // If enabled, pause when running on battery and charge is 20% or lower
        if isOnBattery {
            if let level = batteryLevel {
                return level <= 20
            }
            return true
        }

        return false
    }

    // MARK: - Monitoring

    private func startMonitoring() {
        // Monitor IOKit power source (charger plugged / unplugged)
        let context = Unmanaged.passUnretained(self).toOpaque()
        let source = IOPSNotificationCreateRunLoopSource({ info in
            guard let info = info else { return }
            let service = Unmanaged<PowerService>.fromOpaque(info).takeUnretainedValue()
            DispatchQueue.main.async {
                service.powerStateDidChange.send()
            }
        }, context)?.takeRetainedValue()

        if let source = source {
            self.runLoopSource = source
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
        }

        // Monitor macOS Low Power Mode toggle
        powerStateObserver = NotificationCenter.default.addObserver(
            forName: NSNotification.Name.NSProcessInfoPowerStateDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.powerStateDidChange.send()
        }
    }

    private func stopMonitoring() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .defaultMode)
            runLoopSource = nil
        }
        if let observer = powerStateObserver {
            NotificationCenter.default.removeObserver(observer)
            powerStateObserver = nil
        }
    }
}
