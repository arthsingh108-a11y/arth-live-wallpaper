import Foundation
import AVFoundation
import AppKit
import CoreGraphics
import CoreVideo

struct WallpaperItem: Codable {
    let id: UUID
    var name: String
    var relativeFilePath: String
    var thumbnailPath: String
    var dateAdded: Date
    var category: String
    var duration: Double
    var fileSize: Int64
    var videoWidth: Int
    var videoHeight: Int
}

func createPixelBuffer(from image: CGImage, width: Int, height: Int, scale: CGFloat, offsetX: CGFloat, offsetY: CGFloat, pool: CVPixelBufferPool?) -> CVPixelBuffer? {
    var pixelBuffer: CVPixelBuffer?
    if let pool = pool {
        CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixelBuffer)
    }
    if pixelBuffer == nil {
        let attrs: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true
        ]
        let status = CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32ARGB, attrs as CFDictionary, &pixelBuffer)
        guard status == kCVReturnSuccess, let buffer = pixelBuffer else { return nil }
        pixelBuffer = buffer
    }
    guard let buffer = pixelBuffer else { return nil }

    CVPixelBufferLockBaseAddress(buffer, [])
    defer { CVPixelBufferUnlockBaseAddress(buffer, []) }

    guard let pxdata = CVPixelBufferGetBaseAddress(buffer) else { return nil }
    let rgb = CGColorSpaceCreateDeviceRGB()
    let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)

    guard let context = CGContext(
        data: pxdata,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: bytesPerRow,
        space: rgb,
        bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
    ) else {
        return nil
    }

    // Fill black
    context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))

    let scaledW = CGFloat(width) * scale
    let scaledH = CGFloat(height) * scale
    let drawX = (CGFloat(width) - scaledW) / 2.0 + offsetX
    let drawY = (CGFloat(height) - scaledH) / 2.0 + offsetY

    context.draw(image, in: CGRect(x: drawX, y: drawY, width: scaledW, height: scaledH))
    return buffer
}

func makeLoopVideo(imagePath: String, outputMP4URL: URL, durationSeconds: Double = 6.0, fps: Int32 = 60) throws {
    guard let nsImage = NSImage(contentsOfFile: imagePath),
          let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        throw NSError(domain: "ImageError", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to load CGImage"])
    }

    let width = 1920
    let height = 1080

    if FileManager.default.fileExists(atPath: outputMP4URL.path) {
        try? FileManager.default.removeItem(at: outputMP4URL)
    }

    let writer = try AVAssetWriter(outputURL: outputMP4URL, fileType: .mp4)
    let videoSettings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: width,
        AVVideoHeightKey: height,
        AVVideoCompressionPropertiesKey: [
            AVVideoAverageBitRateKey: 6_000_000,
            AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
        ]
    ]

    let writerInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
    writerInput.expectsMediaDataInRealTime = false

    let adaptorAttrs: [String: Any] = [
        kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32ARGB),
        kCVPixelBufferWidthKey as String: width,
        kCVPixelBufferHeightKey as String: height,
        kCVPixelBufferCGImageCompatibilityKey as String: true,
        kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
    ]

    let adaptor = AVAssetWriterInputPixelBufferAdaptor(
        assetWriterInput: writerInput,
        sourcePixelBufferAttributes: adaptorAttrs
    )

    writer.add(writerInput)
    writer.startWriting()
    writer.startSession(atSourceTime: .zero)

    let totalFrames = Int(durationSeconds * Double(fps))

    for frame in 0..<totalFrames {
        let t = Double(frame) / Double(totalFrames)
        let angle = t * 2.0 * .pi

        // Continuous sinusoidal motion
        let scale = 1.0 + 0.035 * (1.0 - cos(angle)) / 2.0
        let offsetX = 16.0 * sin(angle)
        let offsetY = 8.0 * sin(2.0 * angle)

        var spin = 0
        while !writerInput.isReadyForMoreMediaData && spin < 100 {
            Thread.sleep(forTimeInterval: 0.01)
            spin += 1
        }

        guard let buffer = createPixelBuffer(
            from: cgImage,
            width: width,
            height: height,
            scale: CGFloat(scale),
            offsetX: CGFloat(offsetX),
            offsetY: CGFloat(offsetY),
            pool: adaptor.pixelBufferPool
        ) else {
            continue
        }

        let time = CMTime(value: Int64(frame), timescale: fps)
        adaptor.append(buffer, withPresentationTime: time)
    }

    writerInput.markAsFinished()

    let semaphore = DispatchSemaphore(value: 0)
    writer.finishWriting {
        semaphore.signal()
    }
    semaphore.wait()

    if writer.status == .failed {
        throw writer.error ?? NSError(domain: "AVAssetWriter", code: 2, userInfo: nil)
    }
}

func main() {
    let appSupportDir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/ArthLiveWallpaper")
    let libraryDir = appSupportDir.appendingPathComponent("Library")
    let metadataURL = appSupportDir.appendingPathComponent("wallpapers.json")

    try? FileManager.default.createDirectory(at: libraryDir, withIntermediateDirectories: true)

    // Load existing items
    var catalog: [WallpaperItem] = []
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    if let data = try? Data(contentsOf: metadataURL),
       let existing = try? decoder.decode([WallpaperItem].self, from: data) {
        catalog = existing
    }

    let realisticItems = [
        (
            name: "Alpine Glacial Lake at Sunrise",
            image: "/Users/arthpratapsingh/.gemini/antigravity-ide/brain/89f8c27e-9730-44a4-9eae-2267640274ee/alpine_lake_sunrise_1791191185249.jpg",
            category: "Nature"
        ),
        (
            name: "Rainy High-Rise Window Twilight",
            image: "/Users/arthpratapsingh/.gemini/antigravity-ide/brain/89f8c27e-9730-44a4-9eae-2267640274ee/rain_window_city_1791191206075.jpg",
            category: "City"
        ),
        (
            name: "Black Sand Coast Sunset Waves",
            image: "/Users/arthpratapsingh/.gemini/antigravity-ide/brain/89f8c27e-9730-44a4-9eae-2267640274ee/nordic_ocean_sunset_1791191225279.jpg",
            category: "Nature"
        ),
        (
            name: "Sahara Golden Dunes & Shadows",
            image: "/Users/arthpratapsingh/.gemini/antigravity-ide/brain/89f8c27e-9730-44a4-9eae-2267640274ee/desert_dunes_sunset_1791191246412.jpg",
            category: "Minimal"
        )
    ]

    var newItems: [WallpaperItem] = []

    for item in realisticItems {
        let id = UUID()
        let mp4URL = libraryDir.appendingPathComponent("\(id.uuidString).mp4")
        let thumbURL = libraryDir.appendingPathComponent("\(id.uuidString)_thumb.jpg")

        print("Rendering realistic video loop: \(item.name)...")
        do {
            try makeLoopVideo(imagePath: item.image, outputMP4URL: mp4URL, durationSeconds: 6.0, fps: 60)

            // Save thumbnail JPEG
            if let img = NSImage(contentsOfFile: item.image),
               let tiff = img.tiffRepresentation,
               let rep = NSBitmapImageRep(data: tiff),
               let jpeg = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.85]) {
                try jpeg.write(to: thumbURL)
            }

            let attrs = try FileManager.default.attributesOfItem(atPath: mp4URL.path)
            let size = (attrs[.size] as? NSNumber)?.int64Value ?? 0

            let wallpaper = WallpaperItem(
                id: id,
                name: item.name,
                relativeFilePath: "Library/\(id.uuidString).mp4",
                thumbnailPath: "Library/\(id.uuidString)_thumb.jpg",
                dateAdded: Date(),
                category: item.category,
                duration: 6.0,
                fileSize: size,
                videoWidth: 1920,
                videoHeight: 1080
            )
            newItems.append(wallpaper)
            print("Successfully rendered: \(item.name) (\(size / 1024) KB)")
        } catch {
            print("Error rendering \(item.name): \(error)")
        }
    }

    // Insert new items at the top of the catalog
    catalog.insert(contentsOf: newItems, at: 0)

    // Save updated catalog
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    encoder.dateEncodingStrategy = .iso8601

    if let data = try? encoder.encode(catalog) {
        try? data.write(to: metadataURL)
        print("Updated wallpapers.json with total of \(catalog.count) items!")
    }

    // Set the Alpine Lake as current active wallpaper
    if let alpine = newItems.first {
        UserDefaults.standard.set(alpine.id.uuidString, forKey: "Arth_lastActiveWallpaperID")
        print("Set new active wallpaper ID: \(alpine.id) (\(alpine.name))")
    }
}

main()
