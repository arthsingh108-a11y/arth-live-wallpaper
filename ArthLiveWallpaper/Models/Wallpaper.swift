import Foundation

/// Core wallpaper entity model representing an imported media asset.
public struct Wallpaper: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var relativeFilePath: String
    public var thumbnailPath: String
    public var dateAdded: Date
    public var category: WallpaperCategory
    public var duration: TimeInterval
    public var fileSize: Int64
    public var videoWidth: Int
    public var videoHeight: Int
    public var isFavorite: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        relativeFilePath: String,
        thumbnailPath: String,
        dateAdded: Date = Date(),
        category: WallpaperCategory = .other,
        duration: TimeInterval = 0,
        fileSize: Int64 = 0,
        videoWidth: Int = 0,
        videoHeight: Int = 0,
        isFavorite: Bool = false
    ) {
        self.id = id
        self.name = name
        self.relativeFilePath = relativeFilePath
        self.thumbnailPath = thumbnailPath
        self.dateAdded = dateAdded
        self.category = category
        self.duration = duration
        self.fileSize = fileSize
        self.videoWidth = videoWidth
        self.videoHeight = videoHeight
        self.isFavorite = isFavorite
    }

    enum CodingKeys: String, CodingKey {
        case id, name, relativeFilePath, thumbnailPath, dateAdded, category, duration, fileSize, videoWidth, videoHeight, isFavorite
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.relativeFilePath = try container.decode(String.self, forKey: .relativeFilePath)
        self.thumbnailPath = try container.decode(String.self, forKey: .thumbnailPath)
        self.dateAdded = try container.decode(Date.self, forKey: .dateAdded)
        self.category = try container.decode(WallpaperCategory.self, forKey: .category)
        self.duration = try container.decode(TimeInterval.self, forKey: .duration)
        self.fileSize = try container.decode(Int64.self, forKey: .fileSize)
        self.videoWidth = try container.decode(Int.self, forKey: .videoWidth)
        self.videoHeight = try container.decode(Int.self, forKey: .videoHeight)
        self.isFavorite = try container.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
    }

    /// Resolves the full URL to the media file given the Application Support base URL.
    public func fileURL(relativeTo baseURL: URL) -> URL {
        baseURL.appendingPathComponent(relativeFilePath)
    }

    /// Resolves the full URL to the thumbnail JPEG given the Application Support base URL.
    public func thumbnailURL(relativeTo baseURL: URL) -> URL {
        baseURL.appendingPathComponent(thumbnailPath)
    }

    /// Checks if the underlying file exists in storage.
    public func isMissing(in baseDirectory: URL) -> Bool {
        let url = fileURL(relativeTo: baseDirectory)
        return !FileManager.default.fileExists(atPath: url.path)
    }

    /// Human-friendly duration string (e.g. "0:15", "1:20", or "Loop").
    public var formattedDuration: String {
        if duration <= 0 {
            return "Loop"
        }
        let totalSeconds = Int(duration.rounded())
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        if minutes > 0 {
            return String(format: "%d:%02d", minutes, seconds)
        } else {
            return String(format: "%ds", seconds)
        }
    }

    /// Human-friendly resolution string (e.g. "1920 × 1080").
    public var formattedResolution: String {
        if videoWidth > 0 && videoHeight > 0 {
            return "\(videoWidth) × \(videoHeight)"
        }
        return "Standard"
    }

    /// Human-friendly file size string (e.g. "14.2 MB").
    public var formattedFileSize: String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: fileSize)
    }
}
