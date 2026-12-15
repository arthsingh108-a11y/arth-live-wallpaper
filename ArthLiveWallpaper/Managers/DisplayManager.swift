import Foundation
import AppKit
import Combine

/// Information describing an active display screen.
public struct DisplayInfo: Identifiable, Equatable {
    public let id: CGDirectDisplayID
    public let name: String
    public let frame: CGRect
    public let visibleFrame: CGRect
    public let isMain: Bool
    public let screen: NSScreen

    public static func == (lhs: DisplayInfo, rhs: DisplayInfo) -> Bool {
        lhs.id == rhs.id && lhs.frame == rhs.frame && lhs.isMain == rhs.isMain
    }
}

/// Changes detected during display reconfiguration.
public enum DisplayChange: Equatable {
    case added(DisplayInfo)
    case removed(CGDirectDisplayID)
    case frameChanged(DisplayInfo)
}

/// Manager monitoring multi-monitor setups, screen resolution changes,
/// and display hot-plug / unplug events via NSApplication.didChangeScreenParametersNotification.
@MainActor
public final class DisplayManager: ObservableObject {
    public static let shared = DisplayManager()

    @Published public private(set) var displays: [CGDirectDisplayID: DisplayInfo] = [:]
    @Published public private(set) var displayList: [DisplayInfo] = []

    public let displayChanges = PassthroughSubject<[DisplayChange], Never>()

    private var screenObserver: NSObjectProtocol?

    public init() {
        refreshDisplays(notifyChanges: false)
        setupNotificationObserver()
    }

    deinit {
        if let observer = screenObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    // MARK: - Observer Setup

    private func setupNotificationObserver() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshDisplays(notifyChanges: true)
            }
        }
    }

    // MARK: - Display Detection

    /// Re-evaluates connected screens, calculates added/removed/resized monitors,
    /// and dispatches precise delta events to the wallpaper engine.
    public func refreshDisplays(notifyChanges: Bool = true) {
        let screens = NSScreen.screens
        var newDisplays: [CGDirectDisplayID: DisplayInfo] = [:]
        var changes: [DisplayChange] = []

        let mainScreen = NSScreen.main

        for screen in screens {
            guard let screenNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                continue
            }
            let displayID = CGDirectDisplayID(screenNumber.uint32Value)
            let name = screen.localizedName.isEmpty ? "Display \(displayID)" : screen.localizedName
            let info = DisplayInfo(
                id: displayID,
                name: name,
                frame: screen.frame,
                visibleFrame: screen.visibleFrame,
                isMain: (screen == mainScreen),
                screen: screen
            )
            newDisplays[displayID] = info
        }

        if notifyChanges {
            // Find removed displays
            for (id, _) in displays where newDisplays[id] == nil {
                changes.append(.removed(id))
            }

            // Find added or frame-changed displays
            for (id, newInfo) in newDisplays {
                if let oldInfo = displays[id] {
                    if oldInfo.frame != newInfo.frame {
                        changes.append(.frameChanged(newInfo))
                    }
                } else {
                    changes.append(.added(newInfo))
                }
            }
        }

        self.displays = newDisplays
        self.displayList = Array(newDisplays.values).sorted { $0.id < $1.id }

        if notifyChanges && !changes.isEmpty {
            displayChanges.send(changes)
        }
    }

    /// Retrieves DisplayInfo for a specific display ID.
    public func display(for id: CGDirectDisplayID) -> DisplayInfo? {
        displays[id]
    }

    /// Retrieves the NSScreen corresponding to a display ID.
    public func screen(for id: CGDirectDisplayID) -> NSScreen? {
        displays[id]?.screen
    }
}
