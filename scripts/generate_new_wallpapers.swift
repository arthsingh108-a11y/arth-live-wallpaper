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

    context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))

    let scaledW = CGFloat(width) * scale
    let scaledH = CGFloat(height) * scale
    let drawX = (CGFloat(width) - scaledW) / 2.0 + offsetX
    let drawY = (CGFloat(height) - scaledH) / 2.0 + offsetY

    context.draw(image, in: CGRect(x: drawX, y: drawY, width: scaledW, height: scaledH))
    return buffer
}

func makeLoopVideo(imagePath: String, outputMP4URL: URL, durationSeconds: Double = 16.0, fps: Int32 = 60) throws {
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

        // Smooth sinusoidal cinematic breathing & subtle pan
        let scale = 1.0 + 0.04 * (1.0 - cos(angle)) / 2.0
        let offsetX = 18.0 * sin(angle)
        let offsetY = 10.0 * sin(2.0 * angle)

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

    try? FileManager.default.createDirectory(at: libraryDir, withIntermediateDirectories: true)

    let metadataURL = appSupportDir.appendingPathComponent("wallpapers.json")
    var catalog: [WallpaperItem] = []

    if let existingData = try? Data(contentsOf: metadataURL) {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let existing = try? decoder.decode([WallpaperItem].self, from: existingData) {
            catalog = existing
        }
    }

    let newItems = [
        (
            name: "Arctic Aurora & Mirror Fjord",
            image: "/Users/arthpratapsingh/.gemini/antigravity-ide/brain/89f8c27e-9730-44a4-9eae-2267640274ee/arctic_aurora_fjord_1791196361109.jpg",
            category: "Nature"
        ),
        (
            name: "Kyoto Cherry Blossom Moonlit Shrine",
            image: "/Users/arthpratapsingh/.gemini/antigravity-ide/brain/89f8c27e-9730-44a4-9eae-2267640274ee/kyoto_sakura_moon_1791196382255.jpg",
            category: "Anime"
        ),
        (
            name: "Iridescent Liquid Silk Ribbons",
            image: "/Users/arthpratapsingh/.gemini/antigravity-ide/brain/89f8c27e-9730-44a4-9eae-2267640274ee/iridescent_liquid_silk_1791196404943.jpg",
            category: "Abstract"
        ),
        (
            name: "Neo-Shinjuku Cyber Rain Highway",
            image: "/Users/arthpratapsingh/.gemini/antigravity-ide/brain/89f8c27e-9730-44a4-9eae-2267640274ee/shinjuku_cyber_highway_1791196426063.jpg",
            category: "Cyberpunk"
        )
    ]

    var newlyAdded: [WallpaperItem] = []

    for item in newItems {
        let id = UUID()
        let mp4URL = libraryDir.appendingPathComponent("\(id.uuidString).mp4")
        let thumbURL = libraryDir.appendingPathComponent("\(id.uuidString)_thumb.jpg")

        print("==> Generating 1080p 60fps loop for: \(item.name)...")
        do {
            try makeLoopVideo(imagePath: item.image, outputMP4URL: mp4URL, durationSeconds: 16.0, fps: 60)

            // Save full-res 1080p thumbnail
            if let img = NSImage(contentsOfFile: item.image),
               let tiff = img.tiffRepresentation,
               let rep = NSBitmapImageRep(data: tiff),
               let jpeg = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.90]) {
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
                duration: 16.0,
                fileSize: size,
                videoWidth: 1920,
                videoHeight: 1080
            )
            newlyAdded.append(wallpaper)
            print("Successfully rendered \(item.name) (\(size / 1024) KB)")
        } catch {
            print("Error creating \(item.name): \(error)")
        }
    }

    // Remove older items with matching names to avoid duplicate entries
    let newNames = Set(newlyAdded.map { $0.name })
    catalog.removeAll(where: { newNames.contains($0.name) })
    catalog.insert(contentsOf: newlyAdded, at: 0)

    // Save updated catalog
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    encoder.dateEncodingStrategy = .iso8601

    if let data = try? encoder.encode(catalog) {
        try? data.write(to: metadataURL)
        print("Updated wallpapers.json! Total library items: \(catalog.count)")
    }

    // Set first new wallpaper as active
    if let first = newlyAdded.first {
        CFPreferencesSetAppValue(
            "Arth_lastActiveWallpaperID" as CFString,
            first.id.uuidString as CFString,
            "com.arth.livewallpaper" as CFString
        )
        CFPreferencesAppSynchronize("com.arth.livewallpaper" as CFString)
        print("Set active wallpaper: \(first.name) (\(first.id))")
    }
}

main()
