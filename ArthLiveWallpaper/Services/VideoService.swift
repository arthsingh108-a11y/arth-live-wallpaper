import Foundation
import AVFoundation
import AppKit
import CoreGraphics
import CoreVideo
import ImageIO
import UniformTypeIdentifiers

/// Service handling video metadata inspection, thumbnail generation via AVAssetImageGenerator,
/// and high-efficiency GIF to MP4 conversion via AVAssetWriter and ImageIO.
public final class VideoService: Sendable {
    public static let shared = VideoService()

    public let supportedExtensions: Set<String> = ["mp4", "mov", "m4v", "gif"]

    public init() {}

    // MARK: - Format Validation

    /// Checks if a file URL has a supported video or GIF extension.
    public func isSupported(url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return supportedExtensions.contains(ext)
    }

    /// Determines if the file is an animated GIF.
    public func isGIF(url: URL) -> Bool {
        return url.pathExtension.lowercased() == "gif"
    }

    // MARK: - Metadata Extraction

    /// Asynchronously inspects a video file or GIF to extract duration, dimensions, and file size.
    public func extractMetadata(from url: URL) async throws -> (duration: TimeInterval, width: Int, height: Int, fileSize: Int64) {
        let fileAttributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let fileSize = (fileAttributes[.size] as? NSNumber)?.int64Value ?? 0

        if isGIF(url: url) {
            return try extractGIFMetadata(from: url, fileSize: fileSize)
        }

        let asset = AVURLAsset(url: url)
        let durationCMTime = try await asset.load(.duration)
        let duration = max(0, durationCMTime.seconds)

        let tracks = try await asset.loadTracks(withMediaType: .video)
        guard let firstVideoTrack = tracks.first else {
            throw AppError.invalidVideo(reason: "No readable video track found in file.")
        }

        let naturalSize = try await firstVideoTrack.load(.naturalSize)
        let transform = try await firstVideoTrack.load(.preferredTransform)

        // Account for track transform (e.g. 90 or 270 degree rotation)
        let transformedSize = naturalSize.applying(transform)
        let width = Int(abs(transformedSize.width).rounded())
        let height = Int(abs(transformedSize.height).rounded())

        return (
            duration: duration.isNaN ? 0 : duration,
            width: max(1, width),
            height: max(1, height),
            fileSize: fileSize
        )
    }

    private func extractGIFMetadata(from url: URL, fileSize: Int64) throws -> (duration: TimeInterval, width: Int, height: Int, fileSize: Int64) {
        guard let imageSource = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            throw AppError.invalidVideo(reason: "Unable to read GIF image data.")
        }

        let frameCount = CGImageSourceGetCount(imageSource)
        guard frameCount > 0 else {
            throw AppError.invalidVideo(reason: "GIF contains no frames.")
        }

        var totalDuration: TimeInterval = 0
        var width: Int = 0
        var height: Int = 0

        if let firstProperties = CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil) as? [CFString: Any] {
            width = firstProperties[kCGImagePropertyPixelWidth] as? Int ?? 0
            height = firstProperties[kCGImagePropertyPixelHeight] as? Int ?? 0
        }

        for i in 0..<frameCount {
            var frameDuration: TimeInterval = 0.1
            if let frameProperties = CGImageSourceCopyPropertiesAtIndex(imageSource, i, nil) as? [CFString: Any],
               let gifDict = frameProperties[kCGImagePropertyGIFDictionary] as? [CFString: Any] {
                if let unclampedDelay = gifDict[kCGImagePropertyGIFUnclampedDelayTime] as? Double, unclampedDelay > 0.01 {
                    frameDuration = unclampedDelay
                } else if let delay = gifDict[kCGImagePropertyGIFDelayTime] as? Double, delay > 0.01 {
                    frameDuration = delay
                }
            }
            if frameDuration < 0.02 {
                frameDuration = 0.1
            }
            totalDuration += frameDuration
        }

        return (
            duration: totalDuration,
            width: max(1, width),
            height: max(1, height),
            fileSize: fileSize
        )
    }

    // MARK: - Thumbnail Generation

    /// Generates high-quality JPEG thumbnail data for a video file or GIF.
    public func generateThumbnail(for url: URL, maxDimension: CGFloat = 1920) async throws -> Data {
        if isGIF(url: url) {
            return try generateGIFThumbnail(for: url, maxDimension: maxDimension)
        }

        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: maxDimension, height: maxDimension)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.5, preferredTimescale: 600)

        // Try time 0.1s first to avoid black intro frames; fallback to .zero
        let sampleTime = CMTime(seconds: 0.1, preferredTimescale: 600)
        let cgImage: CGImage
        do {
            let (image, _) = try await generator.image(at: sampleTime)
            cgImage = image
        } catch {
            let (image, _) = try await generator.image(at: .zero)
            cgImage = image
        }

        return try jpegData(from: cgImage, compressionQuality: 0.85)
    }

    private func generateGIFThumbnail(for url: URL, maxDimension: CGFloat) throws -> Data {
        guard let imageSource = CGImageSourceCreateWithURL(url as CFURL, nil),
              let firstCGImage = CGImageSourceCreateImageAtIndex(imageSource, 0, nil) else {
            throw AppError.invalidVideo(reason: "Failed to extract thumbnail frame from GIF.")
        }

        return try jpegData(from: firstCGImage, compressionQuality: 0.85)
    }

    private func jpegData(from cgImage: CGImage, compressionQuality: CGFloat) throws -> Data {
        let bitmapRep = NSBitmapImageRep(cgImage: cgImage)
        guard let data = bitmapRep.representation(using: .jpeg, properties: [.compressionFactor: compressionQuality]) else {
            throw AppError.storageError(reason: "Failed to encode thumbnail into JPEG representation.")
        }
        return data
    }

    // MARK: - GIF to MP4 Conversion

    /// Converts an animated GIF into a modern H.264 MP4 file using AVAssetWriter and CVPixelBufferAdaptor.
    /// This allows the primary AVPlayerLooper engine to handle all media uniformly with zero CPU overhead.
    public func convertGIFToMP4(sourceURL: URL, destinationURL: URL) async throws {
        guard let imageSource = CGImageSourceCreateWithURL(sourceURL as CFURL, nil) else {
            throw AppError.gifConversionFailed(reason: "Unable to read source GIF file.")
        }

        let frameCount = CGImageSourceGetCount(imageSource)
        guard frameCount > 0 else {
            throw AppError.gifConversionFailed(reason: "GIF contains no frames.")
        }

        guard let firstFrameProperties = CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil) as? [CFString: Any],
              let rawWidth = firstFrameProperties[kCGImagePropertyPixelWidth] as? Int,
              let rawHeight = firstFrameProperties[kCGImagePropertyPixelHeight] as? Int,
              rawWidth > 0, rawHeight > 0 else {
            throw AppError.gifConversionFailed(reason: "Unable to determine GIF frame dimensions.")
        }

        // H.264 encoder requires width and height to be even numbers
        let targetWidth = (rawWidth % 2 == 0) ? rawWidth : rawWidth + 1
        let targetHeight = (rawHeight % 2 == 0) ? rawHeight : rawHeight + 1

        // Remove destination if it already exists
        if FileManager.default.fileExists(atPath: destinationURL.path) {
            try? FileManager.default.removeItem(at: destinationURL)
        }

        let writer = try AVAssetWriter(outputURL: destinationURL, fileType: .mp4)

        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: targetWidth,
            AVVideoHeightKey: targetHeight,
            AVVideoScalingModeKey: AVVideoScalingModeResizeAspectFill,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: max(targetWidth * targetHeight * 4, 2_000_000),
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
            ]
        ]

        let writerInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        writerInput.expectsMediaDataInRealTime = false

        let sourcePixelBufferAttributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
            kCVPixelBufferWidthKey as String: targetWidth,
            kCVPixelBufferHeightKey as String: targetHeight,
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ]

        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: writerInput,
            sourcePixelBufferAttributes: sourcePixelBufferAttributes
        )

        guard writer.canAdd(writerInput) else {
            throw AppError.gifConversionFailed(reason: "Cannot attach video input to asset writer.")
        }

        writer.add(writerInput)

        guard writer.startWriting() else {
            let reason = writer.error?.localizedDescription ?? "Writer failed to start."
            throw AppError.gifConversionFailed(reason: reason)
        }

        writer.startSession(atSourceTime: .zero)

        // Write frames
        let timescale: Int32 = 600
        var currentFrameTime = CMTime.zero

        for index in 0..<frameCount {
            try Task.checkCancellation()

            if writer.status == .failed {
                let reason = writer.error?.localizedDescription ?? "Writer failed during frame rendering."
                throw AppError.gifConversionFailed(reason: reason)
            }

            // Extract frame duration
            var durationSeconds: Double = 0.1
            if let frameProperties = CGImageSourceCopyPropertiesAtIndex(imageSource, index, nil) as? [CFString: Any],
               let gifDict = frameProperties[kCGImagePropertyGIFDictionary] as? [CFString: Any] {
                if let unclamped = gifDict[kCGImagePropertyGIFUnclampedDelayTime] as? Double, unclamped > 0.01 {
                    durationSeconds = unclamped
                } else if let delay = gifDict[kCGImagePropertyGIFDelayTime] as? Double, delay > 0.01 {
                    durationSeconds = delay
                }
            }
            if durationSeconds < 0.02 {
                durationSeconds = 0.1
            }

            // Wait until writer input is ready
            var spinCount = 0
            while !writerInput.isReadyForMoreMediaData && spinCount < 100 {
                try await Task.sleep(nanoseconds: 10_000_000) // 10ms
                spinCount += 1
            }

            guard writerInput.isReadyForMoreMediaData else {
                throw AppError.gifConversionFailed(reason: "Writer input was not ready for media data.")
            }

            var appendSuccess = false
            autoreleasepool {
                guard let cgImage = CGImageSourceCreateImageAtIndex(imageSource, index, nil) else {
                    return
                }

                guard let pixelBuffer = createPixelBuffer(
                    from: cgImage,
                    width: targetWidth,
                    height: targetHeight,
                    pool: adaptor.pixelBufferPool
                ) else {
                    return
                }

                appendSuccess = adaptor.append(pixelBuffer, withPresentationTime: currentFrameTime)
            }

            if !appendSuccess {
                let reason = writer.error?.localizedDescription ?? "Failed appending pixel buffer to looper."
                throw AppError.gifConversionFailed(reason: reason)
            }

            let frameCMDuration = CMTime(seconds: durationSeconds, preferredTimescale: timescale)
            currentFrameTime = CMTimeAdd(currentFrameTime, frameCMDuration)
        }

        writerInput.markAsFinished()
        await writer.finishWriting()

        if writer.status == .failed {
            let reason = writer.error?.localizedDescription ?? "Unknown conversion encoding error."
            throw AppError.gifConversionFailed(reason: reason)
        }
    }

    // MARK: - Pixel Buffer Helper

    private func createPixelBuffer(
        from image: CGImage,
        width: Int,
        height: Int,
        pool: CVPixelBufferPool?
    ) -> CVPixelBuffer? {
        var pixelBuffer: CVPixelBuffer?

        if let pool = pool {
            let status = CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixelBuffer)
            if status != kCVReturnSuccess {
                pixelBuffer = nil
            }
        }

        if pixelBuffer == nil {
            let attributes: [CFString: Any] = [
                kCVPixelBufferCGImageCompatibilityKey: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey: true
            ]
            let status = CVPixelBufferCreate(
                kCFAllocatorDefault,
                width,
                height,
                kCVPixelFormatType_32BGRA,
                attributes as CFDictionary,
                &pixelBuffer
            )
            guard status == kCVReturnSuccess, let buffer = pixelBuffer else { return nil }
            pixelBuffer = buffer
        }

        guard let buffer = pixelBuffer else { return nil }

        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }

        guard let pxdata = CVPixelBufferGetBaseAddress(buffer) else { return nil }

        let rgbColorSpace = CGColorSpaceCreateDeviceRGB()
        let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)

        guard let context = CGContext(
            data: pxdata,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: rgbColorSpace,
            bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        ) else {
            return nil
        }

        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return buffer
    }
}
