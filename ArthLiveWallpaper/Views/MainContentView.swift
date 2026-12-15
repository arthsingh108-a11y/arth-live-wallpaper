import SwiftUI
import AppKit
import UniformTypeIdentifiers

public enum SidebarSection: String, CaseIterable, Identifiable {
    case home = "Home"
    case layered = "Live Wallpapers"
    case myWallpapers = "Imported Media"
    case settings = "Settings"

    public var id: String { rawValue }

    public var systemIcon: String {
        switch self {
        case .home: return "house.fill"
        case .layered: return "sparkles.tv.fill"
        case .myWallpapers: return "photo.on.rectangle.angled"
        case .settings: return "gearshape.fill"
        }
    }
}

/// Main application interface window containing sidebar navigation and content screens.
public struct MainContentView: View {
    @ObservedObject var wallpaperManager: WallpaperManager
    @ObservedObject var settingsManager: SettingsManager
    @ObservedObject var wallpaperEngine: WallpaperEngine
    @ObservedObject var displayManager: DisplayManager

    @State private var selectedSection: SidebarSection = .home
    @State private var previewTargetWallpaper: Wallpaper?
    @State private var previewTargetLayeredSpec: LayeredWallpaperSpec?

    private let columns = [
        GridItem(.adaptive(minimum: 280, maximum: 400), spacing: 20)
    ]

    public var body: some View {
        NavigationSplitView {
            // Sidebar
            VStack(alignment: .leading, spacing: 16) {
                // App Branding Header
                HStack(spacing: 10) {
                    Image(systemName: "sparkles.tv.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(LinearGradient(colors: [.cyan, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))

                    VStack(alignment: .leading, spacing: 1) {
                        Text("Arth Live")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                        Text("Wallpaper Engine")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.secondary)
                    }

                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)

                Divider()

                // Navigation Items
                List(SidebarSection.allCases, selection: $selectedSection) { section in
                    NavigationLink(value: section) {
                        Label(section.rawValue, systemImage: section.systemIcon)
                            .font(.system(size: 13, weight: .medium))
                    }
                }
                .listStyle(.sidebar)

                Spacer()

                // Playback Status Indicator in Sidebar
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(statusIndicatorColor)
                            .frame(width: 8, height: 8)

                        Text(statusText)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.primary)

                        Spacer()

                        Button {
                            wallpaperEngine.togglePlayPause()
                        } label: {
                            Image(systemName: wallpaperEngine.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 11))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(wallpaperManager.activeWallpaper == nil && wallpaperManager.activeLayeredSpec == nil)
                    }

                    if let reason = wallpaperEngine.systemPauseReason {
                        Text(reason)
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }

                    HStack(spacing: 4) {
                        Image(systemName: "display.2")
                            .font(.system(size: 10))
                        Text("\(displayManager.displayList.count) Screen\(displayManager.displayList.count == 1 ? "" : "s") Connected")
                            .font(.system(size: 10))
                    }
                    .foregroundColor(.secondary)
                }
                .padding(12)
                .background(Color(nsColor: .controlBackgroundColor).opacity(0.5))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
            .frame(minWidth: 200, idealWidth: 220)
        } detail: {
            // Main Content Area
            Group {
                switch selectedSection {
                case .home:
                    homeView
                case .layered:
                    layeredWallpapersView
                case .myWallpapers:
                    myWallpapersView
                case .settings:
                    SettingsView(settingsManager: settingsManager)
                }
            }
            .background(Color(nsColor: .windowBackgroundColor))
            // Sheet for Layered Live Wallpapers
            .sheet(item: $previewTargetLayeredSpec) { spec in
                LayeredWallpaperPreviewSheet(
                    spec: spec,
                    isActive: wallpaperManager.activeLayeredSpec?.id == spec.id && wallpaperEngine.isEngineActive,
                    onApplyWallpaper: { modifiedSpec in
                        wallpaperManager.setActiveLayeredWallpaper(modifiedSpec)
                        wallpaperEngine.applyLayeredWallpaper(modifiedSpec)
                    },
                    onDismiss: {
                        previewTargetLayeredSpec = nil
                    }
                )
            }
            // Sheet for Video Wallpapers
            .sheet(item: $previewTargetWallpaper) { item in
                WallpaperPreviewSheet(
                    wallpaper: item,
                    isActive: wallpaperManager.activeWallpaper?.id == item.id && wallpaperEngine.isEngineActive,
                    onSetWallpaper: {
                        wallpaperManager.setActiveWallpaper(item)
                        wallpaperEngine.applyWallpaper(item)
                    },
                    onSetLockScreen: {
                        wallpaperManager.setAsLockScreenWallpaper(item)
                    },
                    onDismiss: {
                        previewTargetWallpaper = nil
                    }
                )
            }
        }
        .frame(minWidth: 900, minHeight: 640)
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenSettingsTab"))) { _ in
            selectedSection = .settings
        }
    }

    // MARK: - Home View

    private var homeView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                // Hero Banner
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Arth Live Wallpaper")
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundColor(.primary)

                            Text("Truly animated multi-element wallpapers with 60 FPS GPU depth.")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        HStack(spacing: 10) {
                            Button {
                                showImportLayeredPanel()
                            } label: {
                                Label("Import (.json)", systemImage: "square.and.arrow.down")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.large)

                            Button {
                                showOpenPanel()
                            } label: {
                                Label("Add Media", systemImage: "plus.circle.fill")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                        }
                    }

                    // Active Engine Status Card
                    activeStatusCard

                    // Main Controls Toolbar: [Set Live Wallpaper] [Pause] [Resume] [Change] [Remove]
                    mainControlsBar
                }
                .padding(20)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor).opacity(0.4))
                )

                // 1. Featured Animated Wallpapers Section
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 8) {
                                Text("Animated Live Wallpapers")
                                    .font(.system(size: 20, weight: .bold, design: .rounded))
                                    .foregroundColor(.primary)

                                Text("60 FPS ENGINE")
                                    .font(.system(size: 10, weight: .black, design: .rounded))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.cyan.opacity(0.2))
                                    .foregroundColor(.cyan)
                                    .clipShape(Capsule())
                            }

                            Text("6 Handcrafted themes with independent layer motion, weather, and light rays.")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        Button {
                            selectedSection = .layered
                        } label: {
                            Text("View All (\(wallpaperManager.allLayeredWallpapers.count))")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .buttonStyle(.link)
                    }

                    LazyVGrid(columns: columns, spacing: 18) {
                        ForEach(wallpaperManager.allLayeredWallpapers) { spec in
                            LayeredWallpaperCardView(
                                spec: spec,
                                isActive: wallpaperManager.activeLayeredSpec?.id == spec.id && wallpaperEngine.isEngineActive,
                                isFavorite: wallpaperManager.isFavoriteLayered(spec.id),
                                onPreview: {
                                    previewTargetLayeredSpec = spec
                                },
                                onApply: {
                                    wallpaperManager.setActiveLayeredWallpaper(spec)
                                    wallpaperEngine.applyLayeredWallpaper(spec)
                                },
                                onToggleFavorite: {
                                    wallpaperManager.toggleFavoriteLayered(for: spec.id)
                                }
                            )
                        }
                    }
                }

                Divider()

                // 2. Imported Wallpapers Section
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Imported Media Wallpapers")
                                .font(.system(size: 20, weight: .bold, design: .rounded))
                                .foregroundColor(.primary)

                            Text("\(wallpaperManager.wallpapers.count) video and GIF wallpapers imported.")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        Button {
                            selectedSection = .myWallpapers
                        } label: {
                            Text("Manage Library")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .buttonStyle(.link)
                    }

                    if wallpaperManager.wallpapers.isEmpty {
                        emptyMediaPlaceholder
                    } else {
                        LazyVGrid(columns: columns, spacing: 18) {
                            ForEach(wallpaperManager.wallpapers.prefix(6)) { wallpaper in
                                WallpaperCardView(
                                    wallpaper: wallpaper,
                                    isActive: wallpaperManager.activeWallpaper?.id == wallpaper.id && wallpaperEngine.isEngineActive,
                                    isMissing: wallpaperManager.missingWallpaperIDs.contains(wallpaper.id),
                                    onSelect: {
                                        previewTargetWallpaper = wallpaper
                                    },
                                    onPreview: {
                                        previewTargetWallpaper = wallpaper
                                    },
                                    onSetWallpaper: {
                                        wallpaperManager.setActiveWallpaper(wallpaper)
                                        wallpaperEngine.applyWallpaper(wallpaper)
                                    },
                                    onSetLockScreen: {
                                        wallpaperManager.setAsLockScreenWallpaper(wallpaper)
                                    },
                                    onToggleFavorite: {
                                        wallpaperManager.toggleFavorite(for: wallpaper.id)
                                    },
                                    onDelete: {
                                        wallpaperManager.deleteWallpaper(wallpaper)
                                    },
                                    onRename: { newName in
                                        wallpaperManager.renameWallpaper(wallpaper, to: newName)
                                    },
                                    onCategoryChange: { newCategory in
                                        wallpaperManager.updateWallpaperCategory(wallpaper, to: newCategory)
                                    }
                                )
                            }
                        }
                    }
                }

                Spacer()
            }
            .padding(24)
        }
    }

    // MARK: - Layered Wallpapers Dedicated View

    private var layeredWallpapersView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Live Animated Wallpapers")
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundColor(.primary)

                        Text("Composed of 6 independent GPU layers: Background, Sky, Environment, Lighting, Foreground, and Camera.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    Button {
                        showImportLayeredPanel()
                    } label: {
                        Label("Import Custom (.json)", systemImage: "square.and.arrow.down")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .buttonStyle(.borderedProminent)
                }

                LazyVGrid(columns: columns, spacing: 18) {
                    ForEach(wallpaperManager.allLayeredWallpapers) { spec in
                        LayeredWallpaperCardView(
                            spec: spec,
                            isActive: wallpaperManager.activeLayeredSpec?.id == spec.id && wallpaperEngine.isEngineActive,
                            isFavorite: wallpaperManager.isFavoriteLayered(spec.id),
                            onPreview: {
                                previewTargetLayeredSpec = spec
                            },
                            onApply: {
                                wallpaperManager.setActiveLayeredWallpaper(spec)
                                wallpaperEngine.applyLayeredWallpaper(spec)
                            },
                            onToggleFavorite: {
                                wallpaperManager.toggleFavoriteLayered(for: spec.id)
                            }
                        )
                    }
                }

                Spacer()
            }
            .padding(24)
        }
    }

    // MARK: - Active Status Card

    private var activeCardBackgroundColor: Color {
        if wallpaperEngine.activeError != nil {
            return Color.red.opacity(0.1)
        } else if wallpaperEngine.isEngineActive {
            return Color.cyan.opacity(0.08)
        } else {
            return Color(nsColor: .windowBackgroundColor).opacity(0.6)
        }
    }

    private var activeCardStrokeColor: Color {
        if wallpaperEngine.activeError != nil {
            return Color.red.opacity(0.4)
        } else if wallpaperEngine.isEngineActive {
            return Color.cyan.opacity(0.35)
        } else {
            return Color.white.opacity(0.05)
        }
    }

    @ViewBuilder
    private var activeStatusContent: some View {
        if let error = wallpaperEngine.activeError {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.red)
                    Text("Unable to set live wallpaper")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.red)
                }
                Text(error)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
        } else if wallpaperEngine.isEngineActive, let layered = wallpaperManager.activeLayeredSpec {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 8, height: 8)

                    Text("LIVE ANIMATED WALLPAPER ACTIVE")
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .foregroundColor(.green)

                    Text("—")
                        .foregroundColor(.secondary)

                    Text(layered.name)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.primary)
                }

                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10))
                        .foregroundColor(.cyan)
                    Text("60 FPS GPU Motion • 6 Independent Animated Layers • Real-Time Parallax Depth")
                        .font(.system(size: 11))
                }
                .foregroundColor(.secondary)
            }
        } else if wallpaperEngine.isEngineActive, let active = wallpaperManager.activeWallpaper {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 8, height: 8)

                    Text("LIVE VIDEO WALLPAPER ACTIVE")
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .foregroundColor(.green)

                    Text("—")
                        .foregroundColor(.secondary)

                    Text(active.name)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.primary)
                }

                HStack(spacing: 6) {
                    Image(systemName: "desktopcomputer")
                        .font(.system(size: 10))
                    Text("Looping seamlessly behind desktop icons across \(displayManager.displayList.count) display(s).")
                        .font(.system(size: 11))
                }
                .foregroundColor(.secondary)
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(Color.secondary.opacity(0.6))
                        .frame(width: 8, height: 8)

                    Text("NO LIVE WALLPAPER ACTIVE")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundColor(.secondary)
                }

                Text("Select any animated theme from below and click “Apply” to bring your desktop alive.")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
        }
    }

    private var activeStatusCard: some View {
        activeStatusContent
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(activeCardBackgroundColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(activeCardStrokeColor, lineWidth: 1)
            )
    }

    // MARK: - Main Controls Toolbar

    private var mainControlsBar: some View {
        HStack(spacing: 10) {
            // [Apply Live Wallpaper]
            Button {
                if let currentLayered = wallpaperManager.activeLayeredSpec {
                    wallpaperManager.setActiveLayeredWallpaper(currentLayered)
                    wallpaperEngine.applyLayeredWallpaper(currentLayered)
                } else if let target = wallpaperManager.activeWallpaper {
                    wallpaperManager.setActiveWallpaper(target)
                    wallpaperEngine.applyWallpaper(target)
                } else if let firstLayered = wallpaperManager.layeredPresets.first {
                    wallpaperManager.setActiveLayeredWallpaper(firstLayered)
                    wallpaperEngine.applyLayeredWallpaper(firstLayered)
                } else if let firstTarget = wallpaperManager.wallpapers.first {
                    wallpaperManager.setActiveWallpaper(firstTarget)
                    wallpaperEngine.applyWallpaper(firstTarget)
                }
            } label: {
                Label("Set Live Wallpaper", systemImage: "play.desktopcomputer")
                    .font(.system(size: 12, weight: .semibold))
            }
            .buttonStyle(.borderedProminent)

            // [Pause]
            Button {
                wallpaperEngine.pause()
            } label: {
                Label("Pause", systemImage: "pause.fill")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.bordered)
            .disabled(!wallpaperEngine.isPlaying || !wallpaperEngine.isEngineActive)

            // [Resume]
            Button {
                wallpaperEngine.resume()
            } label: {
                Label("Resume", systemImage: "play.fill")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.bordered)
            .disabled(wallpaperEngine.isPlaying || (wallpaperManager.activeWallpaper == nil && wallpaperManager.activeLayeredSpec == nil))

            // [Change]
            Button {
                cycleWallpaper()
            } label: {
                Label("Change", systemImage: "arrow.triangle.2.circlepath")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.bordered)

            // [Clock Toggle: Rakhna hai ya nahi]
            Button {
                WallpaperServiceAgent.shared.dispatchToggleClock()
            } label: {
                Label(
                    settingsManager.hudShowClock ? "Clock: ON" : "Clock: OFF",
                    systemImage: settingsManager.hudShowClock ? "clock.fill" : "clock"
                )
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(settingsManager.hudShowClock ? .cyan : .secondary)
            }
            .buttonStyle(.bordered)
            .help("Desktop live clock rakhna hai ya nahi (Toggle on/off)")

            // [Stats Toggle: CPU, RAM, Battery rakhna hai ya nahi]
            Button {
                WallpaperServiceAgent.shared.dispatchToggleStats()
            } label: {
                Label(
                    settingsManager.hudShowSystemStats ? "Stats: ON" : "Stats: OFF",
                    systemImage: settingsManager.hudShowSystemStats ? "gauge.with.dots.needle.50percent" : "gauge"
                )
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(settingsManager.hudShowSystemStats ? .green : .secondary)
            }
            .buttonStyle(.bordered)
            .help("CPU, RAM aur Battery stats ko on ya off karein")

            Spacer()

            // [Remove]
            Button(role: .destructive) {
                wallpaperEngine.removeWallpaper()
            } label: {
                Label("Remove", systemImage: "xmark.circle")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.red)
            }
            .buttonStyle(.bordered)
            .disabled(wallpaperManager.activeWallpaper == nil && wallpaperManager.activeLayeredSpec == nil && !wallpaperEngine.isEngineActive)
        }
    }

    // MARK: - My Wallpapers View

    private var myWallpapersView: some View {
        VStack(spacing: 0) {
            // Search and Category Filter Bar
            HStack(spacing: 12) {
                // Search Field
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)
                    TextField("Search media...", text: $wallpaperManager.searchQuery)
                        .textFieldStyle(.plain)
                    if !wallpaperManager.searchQuery.isEmpty {
                        Button {
                            wallpaperManager.searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color(nsColor: .controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .frame(maxWidth: 260)

                // Category Chips
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(WallpaperCategory.allCases) { category in
                            Button {
                                wallpaperManager.selectedCategory = category
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: category.systemIconName)
                                        .font(.system(size: 11))
                                    Text(category.displayName)
                                        .font(.system(size: 12, weight: .medium))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(wallpaperManager.selectedCategory == category ? Color.accentColor : Color(nsColor: .controlBackgroundColor).opacity(0.8))
                                .foregroundColor(wallpaperManager.selectedCategory == category ? .white : .primary)
                                .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Spacer()

                Button {
                    showOpenPanel()
                } label: {
                    Label("Add Media", systemImage: "plus")
                        .font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            // Library Grid or Empty State
            if wallpaperManager.wallpapers.isEmpty {
                emptyLibraryPlaceholder
            } else if wallpaperManager.filteredWallpapers.isEmpty {
                emptySearchView
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 18) {
                        ForEach(wallpaperManager.filteredWallpapers) { wallpaper in
                            WallpaperCardView(
                                wallpaper: wallpaper,
                                isActive: wallpaperManager.activeWallpaper?.id == wallpaper.id && wallpaperEngine.isEngineActive,
                                isMissing: wallpaperManager.missingWallpaperIDs.contains(wallpaper.id),
                                onSelect: {
                                    previewTargetWallpaper = wallpaper
                                },
                                onPreview: {
                                    previewTargetWallpaper = wallpaper
                                },
                                onSetWallpaper: {
                                    wallpaperManager.setActiveWallpaper(wallpaper)
                                    wallpaperEngine.applyWallpaper(wallpaper)
                                },
                                onSetLockScreen: {
                                    wallpaperManager.setAsLockScreenWallpaper(wallpaper)
                                },
                                onToggleFavorite: {
                                    wallpaperManager.toggleFavorite(for: wallpaper.id)
                                },
                                onDelete: {
                                    wallpaperManager.deleteWallpaper(wallpaper)
                                },
                                onRename: { newName in
                                    wallpaperManager.renameWallpaper(wallpaper, to: newName)
                                },
                                onCategoryChange: { newCategory in
                                    wallpaperManager.updateWallpaperCategory(wallpaper, to: newCategory)
                                }
                            )
                        }
                    }
                    .padding(20)
                }
            }
        }
    }

    // MARK: - Helpers & Actions

    private func showImportLayeredPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.prompt = "Import Wallpaper"
        panel.message = "Select a layered wallpaper specification JSON file."

        panel.begin { response in
            if response == .OK, let url = panel.url {
                wallpaperManager.importLayeredWallpaper(from: url)
            }
        }
    }

    private func showOpenPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [
            UTType.movie,
            UTType.video,
            UTType.quickTimeMovie,
            UTType.mpeg4Movie,
            UTType.gif
        ]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.prompt = "Add Live Wallpaper"
        panel.message = "Select local video (MP4, MOV, M4V) or GIF to add to your wallpaper collection."

        panel.begin { response in
            if response == .OK {
                let urls = panel.urls
                let categoryToAssign: WallpaperCategory = wallpaperManager.selectedCategory == .all ? .other : wallpaperManager.selectedCategory
                Task {
                    await wallpaperManager.importMedia(from: urls, category: categoryToAssign)
                }
            }
        }
    }

    private func cycleWallpaper() {
        wallpaperManager.switchToNextWallpaper()
    }

    private var emptyMediaPlaceholder: some View {
        VStack(spacing: 12) {
            Text("No imported videos yet.")
                .font(.subheadline)
                .foregroundColor(.secondary)
            Button {
                showOpenPanel()
            } label: {
                Label("Import Video Loop", systemImage: "plus")
                    .font(.system(size: 11))
            }
            .buttonStyle(.bordered)
        }
        .padding(20)
    }

    private var emptyLibraryPlaceholder: some View {
        VStack(spacing: 16) {
            Image(systemName: "photo.stack")
                .font(.system(size: 52))
                .foregroundColor(.secondary.opacity(0.6))

            VStack(spacing: 4) {
                Text("No Media in Library")
                    .font(.system(size: 18, weight: .bold))
                Text("Import video loops (MP4, MOV, M4V) to set them as your live desktop background.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
            }

            Button {
                showOpenPanel()
            } label: {
                Label("Add Your First Wallpaper", systemImage: "plus.circle.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }

    private var emptySearchView: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 40))
                .foregroundColor(.secondary)

            Text("No Wallpapers Found")
                .font(.headline)

            Text("No items match \"\(wallpaperManager.searchQuery)\" in category \(wallpaperManager.selectedCategory.displayName).")
                .font(.subheadline)
                .foregroundColor(.secondary)

            Button("Clear Filters") {
                wallpaperManager.searchQuery = ""
                wallpaperManager.selectedCategory = .all
            }
            .buttonStyle(.link)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var statusIndicatorColor: Color {
        if wallpaperEngine.activeError != nil {
            return .red
        } else if wallpaperEngine.isSystemPaused {
            return .orange
        } else if wallpaperEngine.isPlaying && wallpaperEngine.isEngineActive {
            return .green
        } else {
            return .secondary
        }
    }

    private var statusText: String {
        if wallpaperEngine.activeError != nil {
            return "Engine Error"
        } else if wallpaperEngine.isSystemPaused {
            return "Paused (System)"
        } else if wallpaperEngine.isPlaying && wallpaperEngine.isEngineActive {
            if let layered = wallpaperManager.activeLayeredSpec {
                return "Playing (\(layered.name))"
            } else {
                return "Playing Video"
            }
        } else if wallpaperEngine.isUserPaused {
            return "Paused"
        } else {
            return "Idle"
        }
    }
}
