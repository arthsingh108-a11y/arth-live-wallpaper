import SwiftUI
import AppKit

/// Settings and preferences control center with Desktop HUD, Playlist, and Parallax settings.
public struct SettingsView: View {
    @ObservedObject var settingsManager: SettingsManager

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                // Header
                VStack(alignment: .leading, spacing: 6) {
                    Text("Settings")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundColor(.primary)

                    Text("Configure startup, desktop widgets, auto-rotation, 3D parallax, and performance limits.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }

                // 1. Desktop Widgets & HUD
                GroupBox("Desktop Widgets & HUD Overlay") {
                    VStack(alignment: .leading, spacing: 14) {
                        Toggle("Show Desktop HUD (Clock, Date & System Gauges)", isOn: $settingsManager.showDesktopHUD)
                            .toggleStyle(.switch)

                        if settingsManager.showDesktopHUD {
                            Divider()

                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("HUD Screen Position")
                                        .font(.system(size: 13, weight: .medium))
                                    Text("Anchor position on your active desktop.")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Picker("", selection: $settingsManager.hudPosition) {
                                    ForEach(DesktopHUDPosition.allCases) { pos in
                                        Text(pos.rawValue).tag(pos)
                                    }
                                }
                                .frame(width: 180)
                            }

                            Divider()

                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Visual Aesthetic Style")
                                        .font(.system(size: 13, weight: .medium))
                                    Text("Choose between Cyberpunk glass, pure minimal, or neon.")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Picker("", selection: $settingsManager.hudStyle) {
                                    ForEach(DesktopHUDStyle.allCases) { style in
                                        Text(style.rawValue).tag(style)
                                    }
                                }
                                .pickerStyle(.segmented)
                                .frame(width: 280)
                            }

                            Divider()

                            VStack(alignment: .leading, spacing: 4) {
                                Toggle("Display Digital Clock & Date", isOn: $settingsManager.hudShowClock)
                                    .toggleStyle(.switch)
                                Text("Live clock on desktop wallpaper. Turn off if you prefer a clean clock-free animated wallpaper.")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }

                            if settingsManager.hudShowClock {
                                Toggle("Use 24-Hour Time Format", isOn: $settingsManager.hudTimeFormat24H)
                                    .toggleStyle(.switch)
                                    .padding(.leading, 16)
                            }

                            Divider()

                            VStack(alignment: .leading, spacing: 4) {
                                Toggle("Display Live System Stats (CPU, RAM, Battery)", isOn: $settingsManager.hudShowSystemStats)
                                    .toggleStyle(.switch)
                                Text("Floating gauges showing real-time CPU %, RAM GB, and battery charge.")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }

                            if settingsManager.hudShowSystemStats {
                                VStack(alignment: .leading, spacing: 8) {
                                    Toggle("⚡ Show CPU Usage Gauge", isOn: $settingsManager.hudShowCPU)
                                        .toggleStyle(.switch)
                                    Toggle("🧠 Show RAM Memory Gauge", isOn: $settingsManager.hudShowRAM)
                                        .toggleStyle(.switch)
                                    Toggle("🔋 Show Battery Charge Indicator", isOn: $settingsManager.hudShowBattery)
                                        .toggleStyle(.switch)
                                }
                                .padding(.leading, 16)
                            }
                        }
                    }
                    .padding(8)
                }

                // 2. Cinematic Autumn Leaves Animation
                GroupBox("Cinematic Environment & Falling Autumn Leaves") {
                    VStack(alignment: .leading, spacing: 14) {
                        Toggle("Enable Falling Autumn Leaves Animation", isOn: $settingsManager.autumnLeavesEnabled)
                            .toggleStyle(.switch)

                        if settingsManager.autumnLeavesEnabled {
                            Divider()

                            // Leaf Density Slider
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("Leaf Density (\(Int(settingsManager.leafDensity)) leaves)")
                                        .font(.system(size: 13, weight: .medium))
                                    Spacer()
                                    Text(settingsManager.leafDensity < 20 ? "Subtle" : settingsManager.leafDensity < 40 ? "Balanced" : "Lush")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Slider(value: $settingsManager.leafDensity, in: 8...60, step: 2)
                                HStack {
                                    Text("Minimal").font(.caption2).foregroundColor(.secondary)
                                    Spacer()
                                    Text("Dense Canopy").font(.caption2).foregroundColor(.secondary)
                                }
                            }

                            Divider()

                            // Falling Speed Slider
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("Falling Drift Speed (\(String(format: "%.1fx", settingsManager.leafFallSpeed)))")
                                        .font(.system(size: 13, weight: .medium))
                                    Spacer()
                                    Text(settingsManager.leafFallSpeed < 0.8 ? "Gentle Float" : settingsManager.leafFallSpeed < 1.3 ? "Natural" : "Breezy")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Slider(value: $settingsManager.leafFallSpeed, in: 0.4...2.0, step: 0.1)
                                HStack {
                                    Text("Slow Drift").font(.caption2).foregroundColor(.secondary)
                                    Spacer()
                                    Text("Swift Fall").font(.caption2).foregroundColor(.secondary)
                                }
                            }

                            Divider()

                            // Wind Intensity Slider
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("Mountain Wind Intensity (\(String(format: "%.1fx", settingsManager.leafWindIntensity)))")
                                        .font(.system(size: 13, weight: .medium))
                                    Spacer()
                                    Text(settingsManager.leafWindIntensity < 0.6 ? "Calm Air" : settingsManager.leafWindIntensity < 1.4 ? "Mountain Breeze" : "Strong Gusts")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Slider(value: $settingsManager.leafWindIntensity, in: 0.0...2.5, step: 0.1)
                                HStack {
                                    Text("Still Forest").font(.caption2).foregroundColor(.secondary)
                                    Spacer()
                                    Text("Wind Gusts").font(.caption2).foregroundColor(.secondary)
                                }
                            }

                            Divider()

                            HStack(spacing: 8) {
                                Image(systemName: "leaf.fill")
                                    .foregroundColor(.orange)
                                Text("Features realistic 3D tumbling, Maple/Oak/Birch species, depth of field lens blur, and automatic face/motorcycle aerodynamic clearance.")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(8)
                }

                // 3. Wallpaper Playlist & Auto-Rotation
                GroupBox("Playlist & Auto-Rotation") {
                    VStack(alignment: .leading, spacing: 14) {
                        Toggle("Auto-Rotate Wallpaper on Timer", isOn: $settingsManager.autoRotateEnabled)
                            .toggleStyle(.switch)

                        if settingsManager.autoRotateEnabled {
                            Divider()

                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Rotation Interval")
                                        .font(.system(size: 13, weight: .medium))
                                    Text("How frequently the desktop background shifts.")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Picker("", selection: $settingsManager.rotateIntervalMinutes) {
                                    Text("Every 15 Minutes").tag(15)
                                    Text("Every 30 Minutes").tag(30)
                                    Text("Every 1 Hour").tag(60)
                                    Text("Every 2 Hours").tag(120)
                                }
                                .frame(width: 180)
                            }

                            Divider()

                            Toggle("Rotate Favorites Only (❤️)", isOn: $settingsManager.rotateFavoritesOnly)
                                .toggleStyle(.switch)
                        }
                    }
                    .padding(8)
                }

                // 3. 3D Mouse Parallax Depth
                GroupBox("3D Interactive Mouse Parallax") {
                    VStack(alignment: .leading, spacing: 14) {
                        Toggle("Enable Real-Time Cursor Parallax Depth", isOn: $settingsManager.mouseParallaxEnabled)
                            .toggleStyle(.switch)

                        if settingsManager.mouseParallaxEnabled {
                            Divider()

                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Parallax Movement Intensity")
                                        .font(.system(size: 13, weight: .medium))
                                    Text("Degree of 3D camera shift with mouse movement.")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Slider(value: $settingsManager.mouseParallaxIntensity, in: 0.2...2.0, step: 0.1)
                                    .frame(width: 180)
                                Text(String(format: "%.1fx", settingsManager.mouseParallaxIntensity))
                                    .font(.system(size: 11, design: .monospaced))
                                    .frame(width: 36)
                            }
                        }
                    }
                    .padding(8)
                }

                // 4. General & Startup
                GroupBox("General & Startup") {
                    VStack(alignment: .leading, spacing: 14) {
                        Toggle("Launch Arth Live Wallpaper at Login", isOn: $settingsManager.launchAtLogin)
                            .toggleStyle(.switch)

                        Divider()

                        Toggle("Auto-start wallpaper playback on launch", isOn: $settingsManager.autoStartWallpaper)
                            .toggleStyle(.switch)

                        Divider()

                        Toggle("Sync Lock Screen with active wallpaper", isOn: $settingsManager.syncLockScreenWallpaper)
                            .toggleStyle(.switch)

                        Divider()

                        Toggle("Mute audio by default", isOn: $settingsManager.muteByDefault)
                            .toggleStyle(.switch)
                    }
                    .padding(8)
                }

                // 5. Display & Scaling Section
                GroupBox("Display & Scaling") {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Wallpaper Scaling Mode")
                                    .font(.system(size: 13, weight: .medium))
                                Text("Determines how video conforms to screen aspect ratios.")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }

                            Spacer()

                            Picker("", selection: $settingsManager.scalingMode) {
                                ForEach(WallpaperScalingMode.allCases) { mode in
                                    Label(mode.displayName, systemImage: mode.systemIconName)
                                        .tag(mode)
                                }
                            }
                            .frame(width: 230)
                        }
                    }
                    .padding(8)
                }

                // 6. Performance & Power Section
                GroupBox("Performance & Battery Saving") {
                    VStack(alignment: .leading, spacing: 14) {
                        Toggle("Battery Saver (Pause when on battery or Low Power Mode)", isOn: $settingsManager.batterySaver)
                            .toggleStyle(.switch)

                        Divider()

                        Toggle("Pause wallpaper when an application is full screen", isOn: $settingsManager.pauseOnFullscreen)
                            .toggleStyle(.switch)

                        Divider()

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Performance Mode")
                                        .font(.system(size: 13, weight: .medium))
                                    Text(settingsManager.performanceMode.details)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }

                                Spacer()

                                Picker("", selection: $settingsManager.performanceMode) {
                                    ForEach(PerformanceMode.allCases) { mode in
                                        Text(mode.displayName).tag(mode)
                                    }
                                }
                                .pickerStyle(.segmented)
                                .frame(width: 320)
                            }
                        }
                    }
                    .padding(8)
                }

                // 7. Storage Management Section
                GroupBox("Storage & Library") {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Storage Location")
                                    .font(.system(size: 13, weight: .medium))
                                Text(StorageService.shared.applicationSupportDirectory.path)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }

                            Spacer()

                            Button {
                                NSWorkspace.shared.open(StorageService.shared.applicationSupportDirectory)
                            } label: {
                                Label("Open in Finder", systemImage: "folder.badge.gearshape")
                            }
                        }
                    }
                    .padding(8)
                }

                Spacer()
            }
            .padding(24)
            .frame(maxWidth: 720)
        }
    }
}
