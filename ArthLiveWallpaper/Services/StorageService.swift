import Foundation

/// Service responsible for managing local sandbox storage, media file copies,
/// thumbnail persistence, and JSON serialization of the user's wallpaper library.
public final class StorageService: @unchecked Sendable {
    public static let shared = StorageService()

    private let fileManager = FileManager.default
    private let appFolderName = "ArthLiveWallpaper"
    private let librarySubfolderName = "Library"
    private let metadataFileName = "wallpapers.json"

    public init() {}

    // MARK: - Directory Locations

    /// The base directory for application data in ~/Library/Application Support/ArthLiveWallpaper/
    public var applicationSupportDirectory: URL {
        let baseDir = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return baseDir.appendingPathComponent(appFolderName, isDirectory: true)
    }

    /// The media directory where imported videos, converted GIFs, and thumbnails are stored.
    public var libraryDirectory: URL {
        applicationSupportDirectory.appendingPathComponent(librarySubfolderName, isDirectory: true)
    }

    /// The presets directory storing layered wallpaper background artworks.
    public var presetsDirectory: URL {
        applicationSupportDirectory.appendingPathComponent("Presets", isDirectory: true)
    }

    /// The path to the JSON file storing wallpaper library metadata.
    public var metadataFileURL: URL {
        applicationSupportDirectory.appendingPathComponent(metadataFileName)
    }

    // MARK: - Directory Initialization

    /// Creates necessary directories in Application Support if they do not yet exist,
    /// and populates default preset image assets from the application bundle.
    public func ensureDirectoriesExist() throws {
        let dirs = [applicationSupportDirectory, libraryDirectory, presetsDirectory]
        for dir in dirs {
            if !fileManager.fileExists(atPath: dir.path) {
                try fileManager.createDirectory(at: dir, withIntermediateDirectories: true, attributes: nil)
            }
        }

        // Copy bundled presets into Application Support Presets if needed
        populateBundledPresetsIfNeeded()
    }

    private func populateBundledPresetsIfNeeded() {
        let presetNames = [
            "cyberpunk_city.jpg",
            "mountain_sunrise.jpg",
            "neon_abstract.jpg",
            "ocean_aquarium.jpg",
            "rainy_tokyo.jpg",
            "space_galaxy.jpg"
        ]

        let searchURLs: [URL] = [
            Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/Presets"),
            Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources/Presets"),
            URL(fileURLWithPath: "/Applications/Arth Live Wallpaper.app/Contents/Resources/Presets")
        ]

        for name in presetNames {
            let dest = presetsDirectory.appendingPathComponent(name)
            if !fileManager.fileExists(atPath: dest.path) {
                for candidateDir in searchURLs {
                    let source = candidateDir.appendingPathComponent(name)
                    if fileManager.fileExists(atPath: source.path) {
                        try? fileManager.copyItem(at: source, to: dest)
                        break
                    }
                }
            }
        }
    }

    // MARK: - File Management

    /// Copies an imported file into the application's internal library folder using a unique UUID.
    /// Returns the relative file path from Application Support (e.g. "Library/<UUID>.<ext>") and the file extension.
    public func copyFileToLibrary(from sourceURL: URL, withID id: UUID) throws -> (relativeFilePath: String, fileExtension: String) {
        try ensureDirectoriesExist()

        let ext = sourceURL.pathExtension.lowercased()
        let filename = "\(id.uuidString).\(ext)"
        let destinationURL = libraryDirectory.appendingPathComponent(filename)

        // Ensure clean destination
        if fileManager.fileExists(atPath: destinationURL.path) {
            try fileManager.removeItem(at: destinationURL)
        }

        // Copy source file to destination
        try fileManager.copyItem(at: sourceURL, to: destinationURL)

        let relativePath = "\(librarySubfolderName)/\(filename)"
        return (relativeFilePath: relativePath, fileExtension: ext)
    }

    /// Generates a destination URL for writing a converted file directly into the library folder.
    public func destinationURL(forID id: UUID, extension ext: String) throws -> URL {
        try ensureDirectoriesExist()
        let filename = "\(id.uuidString).\(ext.lowercased())"
        return libraryDirectory.appendingPathComponent(filename)
    }

    /// Saves JPEG thumbnail data for a given wallpaper ID.
    /// Returns the relative thumbnail path from Application Support (e.g. "Library/<UUID>_thumb.jpg").
    public func saveThumbnailData(_ data: Data, forID id: UUID) throws -> String {
        try ensureDirectoriesExist()

        let filename = "\(id.uuidString)_thumb.jpg"
        let destinationURL = libraryDirectory.appendingPathComponent(filename)

        try data.write(to: destinationURL, options: .atomic)
        return "\(librarySubfolderName)/\(filename)"
    }

    /// Removes media file and thumbnail for a deleted wallpaper.
    public func deleteWallpaperFiles(relativeFilePath: String, thumbnailPath: String) {
        let fileURL = applicationSupportDirectory.appendingPathComponent(relativeFilePath)
        let thumbURL = applicationSupportDirectory.appendingPathComponent(thumbnailPath)

        if fileManager.fileExists(atPath: fileURL.path) {
            try? fileManager.removeItem(at: fileURL)
        }
        if fileManager.fileExists(atPath: thumbURL.path) {
            try? fileManager.removeItem(at: thumbURL)
        }
    }

    /// Resolves a relative path to an absolute file URL with container and global Application Support fallbacks.
    public func resolveURL(for relativePath: String) -> URL {
        let primaryURL = applicationSupportDirectory.appendingPathComponent(relativePath)
        if fileManager.fileExists(atPath: primaryURL.path) {
            return primaryURL
        }
        // Fallback to real user home Application Support (in case of container/sandbox redirection)
        let fallbackHome = fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/ArthLiveWallpaper")
            .appendingPathComponent(relativePath)
        if fileManager.fileExists(atPath: fallbackHome.path) {
            return fallbackHome
        }
        return primaryURL
    }

    /// Checks if a file exists given its relative path.
    public func fileExists(atRelativePath relativePath: String) -> Bool {
        let fullURL = resolveURL(for: relativePath)
        return fileManager.fileExists(atPath: fullURL.path)
    }

    // MARK: - Library Persistence

    /// Loads the saved list of wallpapers from JSON metadata storage.
    public func loadWallpapers() throws -> [Wallpaper] {
        try ensureDirectoriesExist()

        var url = metadataFileURL
        if !fileManager.fileExists(atPath: url.path) {
            // Check fallback location
            let fallbackHome = fileManager.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/ArthLiveWallpaper/wallpapers.json")
            if fileManager.fileExists(atPath: fallbackHome.path) {
                url = fallbackHome
            } else {
                return []
            }
        }

        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([Wallpaper].self, from: data)
    }

    /// Saves the list of wallpapers to JSON metadata storage atomically.
    public func saveWallpapers(_ wallpapers: [Wallpaper]) throws {
        try ensureDirectoriesExist()

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(wallpapers)

        try data.write(to: metadataFileURL, options: .atomic)
    }
}
