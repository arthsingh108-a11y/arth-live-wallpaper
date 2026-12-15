import AppKit
import Combine

/// Manages the macOS menu bar status item and context menu for quick controls.
@MainActor
public final class MenuBarManager: NSObject {
    public static let shared = MenuBarManager()

    private var statusItem: NSStatusItem?
    private var cancellables = Set<AnyCancellable>()

    private let wallpaperManager: WallpaperManager
    private let wallpaperEngine: WallpaperEngine
    private let settingsManager: SettingsManager

    public init(
        wallpaperManager: WallpaperManager? = nil,
        wallpaperEngine: WallpaperEngine? = nil,
        settingsManager: SettingsManager? = nil
    ) {
        self.wallpaperManager = wallpaperManager ?? .shared
        self.wallpaperEngine = wallpaperEngine ?? .shared
        self.settingsManager = settingsManager ?? .shared
        super.init()
    }

    public func setupStatusItem() {
        if statusItem != nil { return }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "sparkles.tv", accessibilityDescription: "Arth Live Wallpaper")
        }

        self.statusItem = item
        updateMenu()
        observeChanges()
    }

    private func observeChanges() {
        wallpaperManager.$activeWallpaper
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateMenu() }
            .store(in: &cancellables)

        wallpaperManager.$activeLayeredSpec
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateMenu() }
            .store(in: &cancellables)

        wallpaperManager.$wallpapers
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateMenu() }
            .store(in: &cancellables)

        wallpaperEngine.$isPlaying
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateMenu() }
            .store(in: &cancellables)

        wallpaperEngine.$isSystemPaused
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateMenu() }
            .store(in: &cancellables)
    }

    public func updateMenu() {
        guard let statusItem = statusItem else { return }

        let menu = NSMenu()

        // 1. Current Wallpaper
        var currentName = wallpaperManager.activeLayeredSpec?.name ?? wallpaperManager.activeWallpaper?.name ?? "No Wallpaper Selected"
        let isFav: Bool
        if let spec = wallpaperManager.activeLayeredSpec {
            isFav = wallpaperManager.isFavoriteLayered(spec.id)
        } else if let w = wallpaperManager.activeWallpaper {
            isFav = w.isFavorite
        } else {
            isFav = false
        }
        if isFav { currentName += " ❤️" }

        let currentItem = NSMenuItem(title: "Current: \(currentName)", action: nil, keyEquivalent: "")
        currentItem.isEnabled = false
        menu.addItem(currentItem)

        menu.addItem(NSMenuItem.separator())

        // 2. Next Wallpaper (Shuffle/Playlist)
        let nextItem = NSMenuItem(title: "Next Wallpaper", action: #selector(nextWallpaperAction), keyEquivalent: "\u{2192}")
        nextItem.keyEquivalentModifierMask = [.command, .option]
        nextItem.target = self
        menu.addItem(nextItem)

        // 3. Pause / Resume Wallpaper
        let hasActive = (wallpaperManager.activeWallpaper != nil || wallpaperManager.activeLayeredSpec != nil)
        let pauseItem = NSMenuItem(title: "Pause Wallpaper", action: #selector(pauseAction), keyEquivalent: "")
        pauseItem.target = self
        pauseItem.isEnabled = (hasActive && wallpaperEngine.isPlaying)
        menu.addItem(pauseItem)

        let resumeItem = NSMenuItem(title: "Resume Wallpaper", action: #selector(resumeAction), keyEquivalent: "")
        resumeItem.target = self
        resumeItem.isEnabled = (hasActive && !wallpaperEngine.isPlaying)
        menu.addItem(resumeItem)

        // 4. Toggle Desktop Clock (Direct quick option)
        let clockItem = NSMenuItem(
            title: settingsManager.hudShowClock ? "Hide Desktop Clock" : "Show Desktop Clock",
            action: #selector(toggleClockAction),
            keyEquivalent: "c"
        )
        clockItem.keyEquivalentModifierMask = [.command, .option]
        clockItem.target = self
        clockItem.state = settingsManager.hudShowClock ? .on : .off
        menu.addItem(clockItem)

        // 5. Toggle Desktop Stats (CPU / RAM / Battery quick option)
        let statsItem = NSMenuItem(
            title: settingsManager.hudShowSystemStats ? "Hide System Stats (CPU/RAM/Bat)" : "Show System Stats (CPU/RAM/Bat)",
            action: #selector(toggleStatsAction),
            keyEquivalent: "s"
        )
        statsItem.keyEquivalentModifierMask = [.command, .option]
        statsItem.target = self
        statsItem.state = settingsManager.hudShowSystemStats ? .on : .off
        menu.addItem(statsItem)

        // 6. Desktop Widgets & Gauges Submenu
        let widgetsMenu = NSMenu()
        let widgetsMenuItem = NSMenuItem(title: "Desktop Widgets & Gauges", action: nil, keyEquivalent: "")
        widgetsMenuItem.submenu = widgetsMenu

        let cpuItem = NSMenuItem(title: "CPU Load (⚡ CPU)", action: #selector(toggleCPUAction), keyEquivalent: "")
        cpuItem.target = self
        cpuItem.state = (settingsManager.hudShowSystemStats && settingsManager.hudShowCPU) ? .on : .off
        widgetsMenu.addItem(cpuItem)

        let ramItem = NSMenuItem(title: "RAM Memory (🧠 RAM)", action: #selector(toggleRAMAction), keyEquivalent: "")
        ramItem.target = self
        ramItem.state = (settingsManager.hudShowSystemStats && settingsManager.hudShowRAM) ? .on : .off
        widgetsMenu.addItem(ramItem)

        let batItem = NSMenuItem(title: "Battery Charge (🔋 BAT)", action: #selector(toggleBatteryAction), keyEquivalent: "")
        batItem.target = self
        batItem.state = (settingsManager.hudShowSystemStats && settingsManager.hudShowBattery) ? .on : .off
        widgetsMenu.addItem(batItem)

        widgetsMenu.addItem(NSMenuItem.separator())

        let entireHudItem = NSMenuItem(title: settingsManager.showDesktopHUD ? "Hide Entire HUD" : "Show Entire HUD", action: #selector(toggleHUDAction), keyEquivalent: "h")
        entireHudItem.keyEquivalentModifierMask = [.command, .option]
        entireHudItem.target = self
        entireHudItem.state = settingsManager.showDesktopHUD ? .on : .off
        widgetsMenu.addItem(entireHudItem)

        menu.addItem(widgetsMenuItem)

        // 4. Change Wallpaper Submenu
        let changeMenu = NSMenu()

        // Section A: Live Procedural Wallpapers
        let layeredHeader = NSMenuItem(title: "Live Wallpapers", action: nil, keyEquivalent: "")
        layeredHeader.isEnabled = false
        changeMenu.addItem(layeredHeader)

        for spec in wallpaperManager.allLayeredWallpapers {
            let specItem = NSMenuItem(title: spec.name, action: #selector(selectLayeredItem(_:)), keyEquivalent: "")
            specItem.target = self
            specItem.representedObject = spec
            if wallpaperManager.activeLayeredSpec?.id == spec.id {
                specItem.state = .on
            }
            changeMenu.addItem(specItem)
        }

        // Section B: Imported Video Media
        if !wallpaperManager.wallpapers.isEmpty {
            changeMenu.addItem(NSMenuItem.separator())
            let mediaHeader = NSMenuItem(title: "Imported Media", action: nil, keyEquivalent: "")
            mediaHeader.isEnabled = false
            changeMenu.addItem(mediaHeader)

            for wallpaper in wallpaperManager.wallpapers.prefix(15) {
                let wpItem = NSMenuItem(title: wallpaper.name, action: #selector(selectWallpaperItem(_:)), keyEquivalent: "")
                wpItem.target = self
                wpItem.representedObject = wallpaper
                if wallpaperManager.activeWallpaper?.id == wallpaper.id {
                    wpItem.state = .on
                }
                changeMenu.addItem(wpItem)
            }
        }

        let changeSubmenuItem = NSMenuItem(title: "Change Wallpaper", action: nil, keyEquivalent: "")
        changeSubmenuItem.submenu = changeMenu
        menu.addItem(changeSubmenuItem)

        // 5. Stop Live Wallpaper
        let stopItem = NSMenuItem(title: "Stop Live Wallpaper", action: #selector(stopWallpaperAction), keyEquivalent: "")
        stopItem.target = self
        stopItem.isEnabled = hasActive
        menu.addItem(stopItem)

        menu.addItem(NSMenuItem.separator())

        // 6. Open Control Window
        let openAppItem = NSMenuItem(title: "Open Control Window", action: #selector(openAppWindow), keyEquivalent: "o")
        openAppItem.target = self
        menu.addItem(openAppItem)

        // 7. Settings
        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(NSMenuItem.separator())

        // 8. Quit Control UI (leaves wallpaper running)
        let quitUIItem = NSMenuItem(title: "Quit Control Window", action: #selector(quitUIAction), keyEquivalent: "w")
        quitUIItem.target = self
        menu.addItem(quitUIItem)

        // 9. Quit App & Stop Wallpaper
        let quitAllItem = NSMenuItem(title: "Quit & Stop Wallpaper", action: #selector(quitAllAction), keyEquivalent: "q")
        quitAllItem.target = self
        menu.addItem(quitAllItem)

        statusItem.menu = menu
    }

    @objc private func nextWallpaperAction() {
        WallpaperServiceAgent.shared.dispatchNextWallpaper()
        updateMenu()
    }

    @objc private func toggleClockAction() {
        WallpaperServiceAgent.shared.dispatchToggleClock()
        updateMenu()
    }

    @objc private func toggleStatsAction() {
        WallpaperServiceAgent.shared.dispatchToggleStats()
        updateMenu()
    }

    @objc private func toggleCPUAction() {
        WallpaperServiceAgent.shared.dispatchToggleCPU()
        updateMenu()
    }

    @objc private func toggleRAMAction() {
        WallpaperServiceAgent.shared.dispatchToggleRAM()
        updateMenu()
    }

    @objc private func toggleBatteryAction() {
        WallpaperServiceAgent.shared.dispatchToggleBattery()
        updateMenu()
    }

    @objc private func toggleHUDAction() {
        WallpaperServiceAgent.shared.dispatchToggleHUD()
        updateMenu()
    }

    @objc private func pauseAction() {
        WallpaperServiceAgent.shared.dispatchPause()
        updateMenu()
    }

    @objc private func resumeAction() {
        WallpaperServiceAgent.shared.dispatchResume()
        updateMenu()
    }

    @objc private func stopWallpaperAction() {
        WallpaperServiceAgent.shared.dispatchStop()
        updateMenu()
    }

    @objc private func selectWallpaperItem(_ sender: NSMenuItem) {
        if let wallpaper = sender.representedObject as? Wallpaper {
            wallpaperManager.setActiveWallpaper(wallpaper)
            WallpaperServiceAgent.shared.dispatchApplyWallpaper(wallpaper)
        }
    }

    @objc private func selectLayeredItem(_ sender: NSMenuItem) {
        if let spec = sender.representedObject as? LayeredWallpaperSpec {
            wallpaperManager.setActiveLayeredWallpaper(spec)
            WallpaperServiceAgent.shared.dispatchApplyLayered(spec)
        }
    }

    @objc private func openAppWindow() {
        #if !SERVICE_TARGET
        if !WallpaperServiceAgent.isServiceProcess {
            MainWindowController.shared.showWindow()
            return
        }
        #endif

        // Service process: launch or activate Control UI app
        let appURL = URL(fileURLWithPath: "/Applications/Arth Live Wallpaper.app")
        if FileManager.default.fileExists(atPath: appURL.path) {
            NSWorkspace.shared.openApplication(at: appURL, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
        } else {
            let bundleURL = Bundle.main.bundleURL
            let parentAppURL = bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            if FileManager.default.fileExists(atPath: parentAppURL.path) && parentAppURL.pathExtension == "app" {
                NSWorkspace.shared.openApplication(at: parentAppURL, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
            }
        }
    }

    @objc private func openSettings() {
        openAppWindow()
        NotificationCenter.default.post(name: NSNotification.Name("OpenSettingsTab"), object: nil)
    }

    @objc private func quitUIAction() {
        if !WallpaperServiceAgent.isServiceProcess {
            NSApp.terminate(nil)
        } else {
            // Signal running UI application to terminate
            let apps = NSRunningApplication.runningApplications(withBundleIdentifier: "com.arth.livewallpaper")
            for app in apps {
                app.terminate()
            }
        }
    }

    @objc private func quitAllAction() {
        WallpaperServiceAgent.shared.dispatchQuitAll()
        NSApp.terminate(nil)
    }
}
