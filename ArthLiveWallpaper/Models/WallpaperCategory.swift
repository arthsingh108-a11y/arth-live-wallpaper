import Foundation

/// Categories for filtering wallpapers in the user library.
public enum WallpaperCategory: String, CaseIterable, Codable, Identifiable, Sendable {
    case all = "All"
    case nature = "Nature"
    case abstract = "Abstract"
    case anime = "Anime"
    case scifi = "Sci-Fi"
    case cyberpunk = "Cyberpunk"
    case minimal = "Minimal"
    case city = "City"
    case other = "Other"

    public var id: String { rawValue }

    public var displayName: String { rawValue }

    public var systemIconName: String {
        switch self {
        case .all: return "square.grid.2x2.fill"
        case .nature: return "leaf.fill"
        case .abstract: return "sparkles"
        case .anime: return "wand.and.stars"
        case .scifi: return "globe.americas.fill"
        case .cyberpunk: return "bolt.horizontal.fill"
        case .minimal: return "circle.dotted"
        case .city: return "building.2.fill"
        case .other: return "photo.on.rectangle.angled"
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = WallpaperCategory(rawValue: raw) ?? .other
    }
}
