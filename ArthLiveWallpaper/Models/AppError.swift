import Foundation

/// Strongly typed application errors with localized descriptions and recovery suggestions.
public enum AppError: LocalizedError, Identifiable, Equatable, Sendable {
    case invalidVideo(reason: String)
    case missingFile(path: String)
    case unsupportedFormat(extension: String)
    case permissionDenied(url: URL)
    case engineFailure(reason: String)
    case displayChanged(description: String)
    case gifConversionFailed(reason: String)
    case storageError(reason: String)
    case powerMonitoringFailed(reason: String)

    public var id: String {
        switch self {
        case .invalidVideo(let reason): return "invalidVideo_\(reason)"
        case .missingFile(let path): return "missingFile_\(path)"
        case .unsupportedFormat(let ext): return "unsupportedFormat_\(ext)"
        case .permissionDenied(let url): return "permissionDenied_\(url.path)"
        case .engineFailure(let reason): return "engineFailure_\(reason)"
        case .displayChanged(let desc): return "displayChanged_\(desc)"
        case .gifConversionFailed(let reason): return "gifConversion_\(reason)"
        case .storageError(let reason): return "storageError_\(reason)"
        case .powerMonitoringFailed(let reason): return "power_\(reason)"
        }
    }

    public var errorDescription: String? {
        switch self {
        case .invalidVideo(let reason):
            return "Invalid Video File: \(reason)"
        case .missingFile(let path):
            return "File Not Found: The wallpaper media file at '\(path)' is missing from storage."
        case .unsupportedFormat(let ext):
            return "Unsupported File Format '.\(ext)'. Only MP4, MOV, M4V, and GIF files are supported."
        case .permissionDenied(let url):
            return "Permission Denied: Unable to access file at '\(url.lastPathComponent)'. Please grant access via the file picker."
        case .engineFailure(let reason):
            return "Playback Engine Error: \(reason)"
        case .displayChanged(let description):
            return "Display Configuration Error: \(description)"
        case .gifConversionFailed(let reason):
            return "GIF Conversion Error: Unable to convert animated GIF to MP4 video. \(reason)"
        case .storageError(let reason):
            return "Storage Error: \(reason)"
        case .powerMonitoringFailed(let reason):
            return "Power Monitoring Warning: \(reason)"
        }
    }

    public var recoverySuggestion: String? {
        switch self {
        case .invalidVideo:
            return "Check if the video is corrupt or uses an unsupported video codec. Standard H.264 and HEVC MP4 or MOV are recommended."
        case .missingFile:
            return "The media file may have been moved or deleted externally. Try re-importing the wallpaper."
        case .unsupportedFormat:
            return "Please select a standard MP4, MOV, M4V, or GIF media file."
        case .permissionDenied:
            return "Use the import button in the app to select the file so macOS security bookmarks are created."
        case .engineFailure:
            return "Try restarting the wallpaper engine or selecting a different wallpaper."
        case .displayChanged:
            return "Displays were reconfigured. The engine will automatically adapt."
        case .gifConversionFailed:
            return "Ensure the GIF is valid and has at least one decodable frame."
        case .storageError:
            return "Verify that your user account has write permissions to ~/Library/Application Support/."
        case .powerMonitoringFailed:
            return "Ensure IOKit power reporting is available."
        }
    }
}
