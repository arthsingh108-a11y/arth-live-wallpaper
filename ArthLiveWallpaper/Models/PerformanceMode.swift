import Foundation
import CoreGraphics

/// Playback performance modes for balancing visual quality and system resource usage.
public enum PerformanceMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case low = "low"
    case balanced = "balanced"
    case high = "high"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .low: return "Battery Saver / Low Power"
        case .balanced: return "Balanced"
        case .high: return "High Fidelity (Full Resolution)"
        }
    }

    public var details: String {
        switch self {
        case .low:
            return "Caps playback to 720p and 2.5 Mbps peak bitrate. Minimal CPU and GPU load."
        case .balanced:
            return "Caps playback to 1080p and 6.0 Mbps peak bitrate. Best everyday balance."
        case .high:
            return "Uncapped native resolution and bitrate for crisp 4K/Retina fidelity."
        }
    }

    /// Max resolution applied to AVPlayerItem.preferredMaximumResolution.
    public var preferredMaximumResolution: CGSize? {
        switch self {
        case .low:
            return CGSize(width: 1280, height: 720)
        case .balanced:
            return CGSize(width: 1920, height: 1080)
        case .high:
            return nil // Zero / unconstrained
        }
    }

    /// Peak bitrate in bits/second applied to AVPlayerItem.preferredPeakBitRate.
    public var preferredPeakBitRate: Double? {
        switch self {
        case .low:
            return 2_500_000 // 2.5 Mbps
        case .balanced:
            return 6_000_000 // 6.0 Mbps
        case .high:
            return nil // Unconstrained
        }
    }
}
