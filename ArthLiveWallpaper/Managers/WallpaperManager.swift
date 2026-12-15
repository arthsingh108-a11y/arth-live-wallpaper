import Foundation
import Combine
import AppKit

/// Central manager orchestrating the user's live wallpaper library,
/// file imports (video and animated GIF), metadata extraction, and storage persistence.
@MainActor
public final class WallpaperManager: ObservableObject {
    public static let shared = WallpaperManager()

    // MARK: - Dependencies

    private let storageService: StorageService
    private let videoService: VideoService
    private let settingsManager: SettingsManager

    // MARK: - Published State

    @Published public private(set) var wallpapers: [Wallpaper] = []
    @Published public var activeWallpaper: Wallpaper? = nil
    @Published public var selectedCategory: WallpaperCategory = .all
    @Published public var searchQuery: String = ""
    @Published public var isImporting: Bool = false
    @Published public var importProgress: Double = 0.0
    @Published public var currentError: AppError? = nil
    @Published public private(set) var missingWallpaperIDs: Set<UUID> = []

    // MARK: - Layered Procedural Wallpapers
    public let layeredPresets: [LayeredWallpaperSpec] = LayeredWallpaperPresets.all
    @Published public private(set) var customLayeredWallpapers: [LayeredWallpaperSpec] = []
    @Published public var activeLayeredSpec: LayeredWallpaperSpec? = nil
    @Published public private(set) var favoriteLayeredIDs: Set<UUID> = []

    private var autoRotateTimer: Timer?

    public var allLayeredWallpapers: [LayeredWallpaperSpec] {
        layeredPresets + customLayeredWallpapers
    }

    // MARK: - Initialization

    public init(
        storageService: StorageService = .shared,
        videoService: VideoService = .shared,
        settingsManager: SettingsManager? = nil
    ) {
        self.storageService = storageService
        self.videoService = videoService
        self.settingsManager = settingsManager ?? SettingsManager.shared

        loadLibrary()
        setupObservers()
    }

    private func setupObservers() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.loadLibrary()
            }
        }

        NotificationCenter.default.addObserver(
            forName: NSNotification.Name("ReloadWallpaperLibraryNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.loadLibrary()
            }
        }

        NotificationCenter.default.addObserver(
            forName: NSNotification.Name("AutoRotateSettingsChanged"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.setupAutoRotate()
            }
        }

        setupAutoRotate()
    }

    // MARK: - Library Loading & Integrity

    /// Loads the stored wallpaper catalog from Application Support JSON.
    public func loadLibrary() {
        do {
            self.wallpapers = try storageService.loadWallpapers()
            checkLibraryIntegrity()
            loadCustomLayeredWallpapers()

            if let favArray = UserDefaults.standard.stringArray(forKey: "favoriteLayeredIDs") {
                self.favoriteLayeredIDs = Set(favArray.compactMap { UUID(uuidString: $0) })
            }

            NSLog("[WallpaperManager] loadLibrary: successfully loaded %ld wallpapers, %ld missing", wallpapers.count, missingWallpaperIDs.count)

            // Check if a layered wallpaper was active
            if let savedLayeredID = UserDefaults.standard.string(forKey: "lastActiveLayeredWallpaperID"),
               let uuid = UUID(uuidString: savedLayeredID),
               let found = allLayeredWallpapers.first(where: { $0.id == uuid }) {
                self.activeLayeredSpec = found
                self.activeWallpaper = nil
            } else if settingsManager.autoStartWallpaper, let lastID = settingsManager.lastActiveWallpaperID {
                if let savedActive = wallpapers.first(where: { $0.id == lastID }), !missingWallpaperIDs.contains(lastID) {
                    setActiveWallpaper(savedActive, notifyIPC: false)
                } else if let fallback = wallpapers.first(where: { !missingWallpaperIDs.contains($0.id) }) {
                    setActiveWallpaper(fallback, notifyIPC: false)
                }
            } else if activeWallpaper == nil && activeLayeredSpec == nil {
                // Default to Cyberpunk City or first available layered preset
                if let firstPreset = layeredPresets.first {
                    setActiveLayeredWallpaper(firstPreset, notifyIPC: false)
                } else if let first = wallpapers.first(where: { !missingWallpaperIDs.contains($0.id) }) {
                    setActiveWallpaper(first, notifyIPC: false)
                }
            }
        } catch {
            NSLog("[WallpaperManager] loadLibrary ERROR: %@", error.localizedDescription)
            self.currentError = .storageError(reason: "Failed to load wallpaper library: \(error.localizedDescription)")
        }
    }

    /// Checks all wallpapers for missing files on disk and marks them accordingly.
    public func checkLibraryIntegrity() {
        var missing = Set<UUID>()
        for wallpaper in wallpapers {
            if !storageService.fileExists(atRelativePath: wallpaper.relativeFilePath) {
                missing.insert(wallpaper.id)
            }
        }
        self.missingWallpaperIDs = missing
    }

    // MARK: - Filtered Collection

    /// Wallpapers matching the active search query and selected category.
    public var filteredWallpapers: [Wallpaper] {
        wallpapers.filter { item in
            let matchesCategory = (selectedCategory == .all) || (item.category == selectedCategory)
            let trimmedSearch = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            let matchesSearch = trimmedSearch.isEmpty || item.name.localizedCaseInsensitiveContains(trimmedSearch)
            return matchesCategory && matchesSearch
        }
    }

    // MARK: - Active Wallpaper Management

    /// Selects a layered procedural wallpaper as the actively playing desktop background.
    public func setActiveLayeredWallpaper(_ spec: LayeredWallpaperSpec?, notifyIPC: Bool = true) {
        guard let spec = spec else {
            self.activeLayeredSpec = nil
            UserDefaults.standard.removeObject(forKey: "lastActiveLayeredWallpaperID")
            NotificationCenter.default.post(
                name: NSNotification.Name("ActiveLayeredWallpaperChangedNotification"),
                object: nil
            )
            return
        }

        NSLog("[WallpaperManager] setActiveLayeredWallpaper: set active = %@", spec.name)
        self.activeLayeredSpec = spec
        self.activeWallpaper = nil
        self.settingsManager.lastActiveWallpaperID = nil
        UserDefaults.standard.set(spec.id.uuidString, forKey: "lastActiveLayeredWallpaperID")

        if settingsManager.syncLockScreenWallpaper {
            setAsLockScreenLayered(spec)
        }

        NotificationCenter.default.post(
            name: NSNotification.Name("ActiveLayeredWallpaperChangedNotification"),
            object: spec
        )

        if notifyIPC && !WallpaperServiceAgent.isServiceProcess {
            WallpaperServiceAgent.shared.dispatchApplyLayered(spec)
        }
    }

    /// Selects a video/GIF wallpaper as the actively playing desktop background.
    public func setActiveWallpaper(_ wallpaper: Wallpaper?, notifyIPC: Bool = true) {
        guard let wallpaper = wallpaper else {
            self.activeWallpaper = nil
            self.settingsManager.lastActiveWallpaperID = nil
            NotificationCenter.default.post(
                name: NSNotification.Name("ActiveWallpaperChangedNotification"),
                object: nil
            )
            return
        }

        self.activeLayeredSpec = nil
        UserDefaults.standard.removeObject(forKey: "lastActiveLayeredWallpaperID")

        // Verify file existence
        guard storageService.fileExists(atRelativePath: wallpaper.relativeFilePath) else {
            missingWallpaperIDs.insert(wallpaper.id)
            self.currentError = .missingFile(path: wallpaper.relativeFilePath)
            NSLog("[WallpaperManager] setActiveWallpaper: file does not exist at relative path %@", wallpaper.relativeFilePath)
            return
        }

        NSLog("[WallpaperManager] setActiveWallpaper: set active = %@", wallpaper.name)
        self.activeWallpaper = wallpaper
        self.settingsManager.lastActiveWallpaperID = wallpaper.id

        if settingsManager.syncLockScreenWallpaper {
            setAsLockScreenWallpaper(wallpaper)
        }

        NotificationCenter.default.post(
            name: NSNotification.Name("ActiveWallpaperChangedNotification"),
            object: wallpaper
        )

        if notifyIPC && !WallpaperServiceAgent.isServiceProcess {
            WallpaperServiceAgent.shared.dispatchApplyWallpaper(wallpaper)
        }
    }

    // MARK: - Custom Layered Import & Export

    public func importLayeredWallpaper(from url: URL) {
        do {
            let data = try Data(contentsOf: url)
            let spec = try JSONDecoder().decode(LayeredWallpaperSpec.self, from: data)
            customLayeredWallpapers.append(spec)
            saveCustomLayeredWallpapers()
            setActiveLayeredWallpaper(spec)
            NSLog("[WallpaperManager] Successfully imported custom layered wallpaper: %@", spec.name)
        } catch {
            NSLog("[WallpaperManager] Failed to import layered wallpaper: %@", error.localizedDescription)
            self.currentError = .storageError(reason: "Invalid layered wallpaper file: \(error.localizedDescription)")
        }
    }

    public func exportLayeredWallpaper(_ spec: LayeredWallpaperSpec, to destinationURL: URL) {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .prettyPrinted
            let data = try encoder.encode(spec)
            try data.write(to: destinationURL)
            NSLog("[WallpaperManager] Successfully exported layered wallpaper: %@ to %@", spec.name, destinationURL.path)
        } catch {
            NSLog("[WallpaperManager] Failed to export layered wallpaper: %@", error.localizedDescription)
            self.currentError = .storageError(reason: "Failed to export wallpaper: \(error.localizedDescription)")
        }
    }

    private var customLayeredFileURL: URL {
        storageService.applicationSupportDirectory.appendingPathComponent("custom_layered_wallpapers.json")
    }

    private func loadCustomLayeredWallpapers() {
        guard FileManager.default.fileExists(atPath: customLayeredFileURL.path) else { return }
        do {
            let data = try Data(contentsOf: customLayeredFileURL)
            self.customLayeredWallpapers = try JSONDecoder().decode([LayeredWallpaperSpec].self, from: data)
        } catch {
            NSLog("[WallpaperManager] Could not load custom layered wallpapers: %@", error.localizedDescription)
        }
    }

    private func saveCustomLayeredWallpapers() {
        do {
            try storageService.ensureDirectoriesExist()
            let data = try JSONEncoder().encode(customLayeredWallpapers)
            try data.write(to: customLayeredFileURL)
        } catch {
            NSLog("[WallpaperManager] Failed to save custom layered wallpapers: %@", error.localizedDescription)
        }
    }

    // MARK: - Lock Screen Wallpaper

    /// Sets the wallpaper's high-resolution frame / thumbnail as the macOS desktop and Lock Screen wallpaper.
    public func setAsLockScreenWallpaper(_ wallpaper: Wallpaper) {
        let fullURL = thumbnailURL(for: wallpaper)
        guard FileManager.default.fileExists(atPath: fullURL.path) else { return }

        for screen in NSScreen.screens {
            do {
                try NSWorkspace.shared.setDesktopImageURL(fullURL, for: screen, options: [:])
            } catch {
                NSLog("Failed to set lock screen/desktop image for \(screen.localizedName): \(error.localizedDescription)")
            }
        }
        syncToSystemLockScreenCache(from: fullURL)
    }

    /// Sets a layered wallpaper preset background image as the macOS desktop and Lock Screen wallpaper.
    public func setAsLockScreenLayered(_ spec: LayeredWallpaperSpec) {
        let path = spec.background.imagePath
        guard FileManager.default.fileExists(atPath: path) else { return }
        let fullURL = URL(fileURLWithPath: path)

        for screen in NSScreen.screens {
            do {
                try NSWorkspace.shared.setDesktopImageURL(fullURL, for: screen, options: [:])
            } catch {
                NSLog("Failed to set lock screen image for \(screen.localizedName): \(error.localizedDescription)")
            }
        }
        syncToSystemLockScreenCache(from: fullURL)
    }

    /// Synchronizes the image directly to macOS's internal lock screen cache
    /// (/Library/Caches/Desktop Pictures/<USER_UUID>/lockscreen.png) so that macOS SecurityAgent
    /// displays this wallpaper immediately when the screen is locked.
    public func syncToSystemLockScreenCache(from sourceURL: URL) {
        guard let image = NSImage(contentsOf: sourceURL),
              let tiffData = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiffData),
              let pngData = rep.representation(using: .png, properties: [:]) else {
            return
        }

        let cacheBase = URL(fileURLWithPath: "/Library/Caches/Desktop Pictures")
        guard let directories = try? FileManager.default.contentsOfDirectory(at: cacheBase, includingPropertiesForKeys: nil) else {
            return
        }

        for dir in directories {
            let targetPNG = dir.appendingPathComponent("lockscreen.png")
            if FileManager.default.fileExists(atPath: targetPNG.path) {
                do {
                    try pngData.write(to: targetPNG, options: .atomic)
                    NSLog("[WallpaperManager] Updated lockscreen cache at %@", targetPNG.path)
                } catch {
                    NSLog("[WallpaperManager] Failed to update lockscreen cache at %@: %@", targetPNG.path, error.localizedDescription)
                }
            }
        }
    }

    // MARK: - Media Import

    /// Imports local video files or animated GIFs into the application library.
    /// Handles sandbox permissions, GIF-to-MP4 conversion, thumbnail generation, and metadata extraction.
    public func importMedia(from urls: [URL], category: WallpaperCategory = .other) async {
        guard !urls.isEmpty else { return }

        isImporting = true
        importProgress = 0.0
        currentError = nil

        var importedCount = 0
        let totalCount = urls.count

        for url in urls {
            let isAccessingSecurity = url.startAccessingSecurityScopedResource()
            defer {
                if isAccessingSecurity {
                    url.stopAccessingSecurityScopedResource()
                }
            }

            let ext = url.pathExtension.lowercased()
            guard videoService.supportedExtensions.contains(ext) else {
                currentError = .unsupportedFormat(extension: ext)
                continue
            }

            let wallpaperID = UUID()
            let baseName = url.deletingPathExtension().lastPathComponent
                .replacingOccurrences(of: "_", with: " ")
                .replacingOccurrences(of: "-", with: " ")
                .capitalized

            do {
                let relativeMediaFile: String
                let finalMediaURL: URL

                if videoService.isGIF(url: url) {
                    // Convert animated GIF to smooth H.264 MP4
                    let targetURL = try storageService.destinationURL(forID: wallpaperID, extension: "mp4")
                    try await videoService.convertGIFToMP4(sourceURL: url, destinationURL: targetURL)
                    relativeMediaFile = "Library/\(wallpaperID.uuidString).mp4"
                    finalMediaURL = targetURL
                } else {
                    // Copy video file into Library folder
                    let copyResult = try storageService.copyFileToLibrary(from: url, withID: wallpaperID)
                    relativeMediaFile = copyResult.relativeFilePath
                    finalMediaURL = storageService.resolveURL(for: relativeMediaFile)
                }

                // Generate high-resolution thumbnail
                let thumbnailData = try await videoService.generateThumbnail(for: finalMediaURL)
                let relativeThumbPath = try storageService.saveThumbnailData(thumbnailData, forID: wallpaperID)

                // Extract duration, dimensions, and file size
                let metadata = try await videoService.extractMetadata(from: finalMediaURL)

                let newWallpaper = Wallpaper(
                    id: wallpaperID,
                    name: baseName.isEmpty ? "Wallpaper" : baseName,
                    relativeFilePath: relativeMediaFile,
                    thumbnailPath: relativeThumbPath,
                    dateAdded: Date(),
                    category: category == .all ? .other : category,
                    duration: metadata.duration,
                    fileSize: metadata.fileSize,
                    videoWidth: metadata.width,
                    videoHeight: metadata.height
                )

                self.wallpapers.insert(newWallpaper, at: 0)
                try storageService.saveWallpapers(wallpapers)

                // If no active wallpaper is set yet, activate this one immediately
                if activeWallpaper == nil {
                    setActiveWallpaper(newWallpaper)
                }

                importedCount += 1
                self.importProgress = Double(importedCount) / Double(totalCount)

            } catch let appError as AppError {
                self.currentError = appError
            } catch {
                self.currentError = .invalidVideo(reason: error.localizedDescription)
            }
        }

        isImporting = false
    }

    // MARK: - Modification & Deletion

    /// Renames a wallpaper and updates persistence.
    public func renameWallpaper(_ wallpaper: Wallpaper, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = wallpapers.firstIndex(where: { $0.id == wallpaper.id }) else {
            return
        }

        wallpapers[index].name = trimmed
        if activeWallpaper?.id == wallpaper.id {
            activeWallpaper?.name = trimmed
        }

        try? storageService.saveWallpapers(wallpapers)
    }

    /// Changes the category of an existing wallpaper.
    public func updateWallpaperCategory(_ wallpaper: Wallpaper, to newCategory: WallpaperCategory) {
        guard let index = wallpapers.firstIndex(where: { $0.id == wallpaper.id }) else {
            return
        }

        let cat = (newCategory == .all) ? .other : newCategory
        wallpapers[index].category = cat
        if activeWallpaper?.id == wallpaper.id {
            activeWallpaper?.category = cat
        }

        try? storageService.saveWallpapers(wallpapers)
    }

    /// Deletes a wallpaper from memory, removes its media and thumbnail files from disk,
    /// and smoothly switches active wallpaper if necessary.
    public func deleteWallpaper(_ wallpaper: Wallpaper) {
        let wasActive = (activeWallpaper?.id == wallpaper.id)
        if wasActive {
            // Find another wallpaper or cleanly remove
            let remaining = wallpapers.filter { $0.id != wallpaper.id && !missingWallpaperIDs.contains($0.id) }
            if let next = remaining.first {
                setActiveWallpaper(next)
                if WallpaperServiceAgent.isServiceProcess {
                    WallpaperEngine.shared.applyWallpaper(next)
                } else {
                    WallpaperServiceAgent.shared.dispatchApplyWallpaper(next)
                }
            } else if let firstPreset = layeredPresets.first {
                setActiveLayeredWallpaper(firstPreset)
                if WallpaperServiceAgent.isServiceProcess {
                    WallpaperEngine.shared.applyLayeredWallpaper(firstPreset)
                } else {
                    WallpaperServiceAgent.shared.dispatchApplyLayered(firstPreset)
                }
            } else {
                setActiveWallpaper(nil)
                if WallpaperServiceAgent.isServiceProcess {
                    WallpaperEngine.shared.removeWallpaper()
                } else {
                    WallpaperServiceAgent.shared.dispatchStop()
                }
            }
        }

        wallpapers.removeAll(where: { $0.id == wallpaper.id })
        missingWallpaperIDs.remove(wallpaper.id)

        storageService.deleteWallpaperFiles(
            relativeFilePath: wallpaper.relativeFilePath,
            thumbnailPath: wallpaper.thumbnailPath
        )

        try? storageService.saveWallpapers(wallpapers)
    }

    /// Resolves an absolute file URL for an item in the library.
    public func fileURL(for wallpaper: Wallpaper) -> URL {
        storageService.resolveURL(for: wallpaper.relativeFilePath)
    }

    /// Resolves an absolute thumbnail URL for an item in the library.
    public func thumbnailURL(for wallpaper: Wallpaper) -> URL {
        storageService.resolveURL(for: wallpaper.thumbnailPath)
    }

    // MARK: - Favorites Management

    public func toggleFavorite(for id: UUID) {
        if let idx = wallpapers.firstIndex(where: { $0.id == id }) {
            wallpapers[idx].isFavorite.toggle()
            try? storageService.saveWallpapers(wallpapers)
        }
    }

    public func toggleFavoriteLayered(for id: UUID) {
        if favoriteLayeredIDs.contains(id) {
            favoriteLayeredIDs.remove(id)
        } else {
            favoriteLayeredIDs.insert(id)
        }
        let list = favoriteLayeredIDs.map { $0.uuidString }
        UserDefaults.standard.set(list, forKey: "favoriteLayeredIDs")
    }

    public func isFavoriteLayered(_ id: UUID) -> Bool {
        favoriteLayeredIDs.contains(id)
    }

    // MARK: - Auto-Rotation & Playlist Cycle

    public func setupAutoRotate() {
        autoRotateTimer?.invalidate()
        autoRotateTimer = nil

        // Only run rotation timer inside the Background Service Agent
        // to avoid duplicate rotation timer triggers across processes
        guard WallpaperServiceAgent.isServiceProcess else { return }
        guard settingsManager.autoRotateEnabled else { return }
        let interval = TimeInterval(max(1, settingsManager.rotateIntervalMinutes) * 60)
        let timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.switchToNextWallpaper()
            }
        }
        self.autoRotateTimer = timer
    }

    public func switchToNextWallpaper() {
        let onlyFavs = settingsManager.rotateFavoritesOnly

        var videoList = wallpapers.filter { !missingWallpaperIDs.contains($0.id) }
        var layeredList = allLayeredWallpapers

        if onlyFavs {
            let favVideos = videoList.filter { $0.isFavorite }
            let favLayered = layeredList.filter { favoriteLayeredIDs.contains($0.id) }
            if !favVideos.isEmpty || !favLayered.isEmpty {
                videoList = favVideos
                layeredList = favLayered
            }
        }

        struct UnifiedItem {
            let video: Wallpaper?
            let layered: LayeredWallpaperSpec?
        }

        var allItems: [UnifiedItem] = []
        for l in layeredList { allItems.append(UnifiedItem(video: nil, layered: l)) }
        for v in videoList { allItems.append(UnifiedItem(video: v, layered: nil)) }

        guard !allItems.isEmpty else { return }

        // Find current index
        let currentIndex = allItems.firstIndex { item in
            if let activeL = activeLayeredSpec, let itemL = item.layered {
                return activeL.id == itemL.id
            } else if let activeV = activeWallpaper, let itemV = item.video {
                return activeV.id == itemV.id
            }
            return false
        } ?? -1

        let nextIndex = (currentIndex + 1) % allItems.count
        let chosen = allItems[nextIndex]

        if let chosenLayered = chosen.layered {
            if WallpaperServiceAgent.isServiceProcess {
                setActiveLayeredWallpaper(chosenLayered)
                WallpaperEngine.shared.applyLayeredWallpaper(chosenLayered)
            } else {
                WallpaperServiceAgent.shared.dispatchApplyLayered(chosenLayered)
            }
        } else if let chosenVideo = chosen.video {
            if WallpaperServiceAgent.isServiceProcess {
                setActiveWallpaper(chosenVideo)
                WallpaperEngine.shared.applyWallpaper(chosenVideo)
            } else {
                WallpaperServiceAgent.shared.dispatchApplyWallpaper(chosenVideo)
            }
        }
    }
}
