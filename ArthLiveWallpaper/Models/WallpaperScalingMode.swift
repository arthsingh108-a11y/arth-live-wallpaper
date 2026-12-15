import Foundation
import AVFoundation

/// Scaling modes for displaying wallpapers on desktop screens.
public enum WallpaperScalingMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case fill = "fill"
    case fit = "fit"
    case stretch = "stretch"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .fill: return "Aspect Fill (Crop to Screen)"
        case .fit: return "Aspect Fit (Letterbox)"
        case .stretch: return "Stretch to Fill"
        }
    }

    public var shortName: String {
        switch self {
        case .fill: return "Fill"
        case .fit: return "Fit"
        case .stretch: return "Stretch"
        }
    }

    public var systemIconName: String {
        switch self {
        case .fill: return "arrow.up.left.and.arrow.down.right.square.fill"
        case .fit: return "aspectratio.fill"
        case .stretch: return "rectangle.expand.vertical"
        }
    }

    /// Maps user choice to AVFoundation player layer video gravity.
    public var videoGravity: AVLayerVideoGravity {
        switch self {
        case .fill: return .resizeAspectFill
        case .fit: return .resizeAspect
        case .stretch: return .resize
        }
    }
}
