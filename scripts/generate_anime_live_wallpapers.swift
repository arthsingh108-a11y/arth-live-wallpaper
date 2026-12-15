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

enum ParticleTheme {
    case redPetals
    case electricSparks
    case cosmicStars
    case flameEmbers
}

struct Particle {
    var xRatio: Double
    var yRatio: Double
    var speedX: Double
    var speedY: Double
    var size: Double
    var opacity: Double
    var wobbleFreq: Double
    var wobbleAmp: Double
    var phase: Double
}

func generateParticles(count: Int, theme: ParticleTheme) -> [Particle] {
    var list: [Particle] = []
    for _ in 0..<count {
        let x = Double.random(in: 0...1)
        let y = Double.random(in: 0...1)
        let phase = Double.random(in: 0...(2 * .pi))
        
        switch theme {
        case .redPetals:
            // Petals floating gently downward and drifting right
            list.append(Particle(
                xRatio: x,
                yRatio: y,
                speedX: Double.random(in: 0.03...0.09),
                speedY: Double.random(in: 0.05...0.12),
                size: Double.random(in: 6...14),
                opacity: Double.random(in: 0.4...0.85),
                wobbleFreq: Double.random(in: 2.0...4.0),
                wobbleAmp: Double.random(in: 15...35),
                phase: phase
            ))
        case .electricSparks:
            // Lightning sparks darting across the sword and sky
            list.append(Particle(
                xRatio: x,
                yRatio: y,
                speedX: Double.random(in: (-0.04)...0.04),
                speedY: Double.random(in: (-0.04)...0.04),
                size: Double.random(in: 3...8),
                opacity: Double.random(in: 0.5...0.95),
                wobbleFreq: Double.random(in: 4.0...8.0),
                wobbleAmp: Double.random(in: 10...25),
                phase: phase
            ))
        case .cosmicStars:
            // Swirling cosmic stardust
            list.append(Particle(
                xRatio: x,
                yRatio: y,
                speedX: Double.random(in: 0.02...0.06),
                speedY: Double.random(in: (-0.03)...0.03),
                size: Double.random(in: 2.5...7),
                opacity: Double.random(in: 0.4...0.9),
                wobbleFreq: Double.random(in: 1.5...3.5),
                wobbleAmp: Double.random(in: 8...20),
                phase: phase
            ))
        case .flameEmbers:
            // Fire embers and cherry blossoms rising upwards
            list.append(Particle(
                xRatio: x,
                yRatio: y,
                speedX: Double.random(in: 0.02...0.08),
                speedY: Double.random(in: (-0.08)...(-0.03)),
                size: Double.random(in: 4...12),
                opacity: Double.random(in: 0.5...0.9),
                wobbleFreq: Double.random(in: 2.5...5.0),
                wobbleAmp: Double.random(in: 12...30),
                phase: phase
            ))
        }
    }
    return list
}

func renderFrame(
    cgImage: CGImage,
    width: Int,
    height: Int,
    t: Double,
    theme: ParticleTheme,
    particles: [Particle],
    pool: CVPixelBufferPool?
) -> CVPixelBuffer? {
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

    let angle = t * 2.0 * .pi

    // 1. Slow cinematic camera breathing and pan
    let scale = 1.0 + 0.04 * (1.0 - cos(angle)) / 2.0
    let offsetX = 16.0 * sin(angle)
    let offsetY = 8.0 * sin(2.0 * angle)

    let scaledW = CGFloat(width) * scale
    let scaledH = CGFloat(height) * scale
    let drawX = (CGFloat(width) - scaledW) / 2.0 + offsetX
    let drawY = (CGFloat(height) - scaledH) / 2.0 + offsetY

    // Draw main image
    context.draw(cgImage, in: CGRect(x: drawX, y: drawY, width: scaledW, height: scaledH))

    // 2. Subtle atmospheric pulse (God rays / aura brightness breathing)
    let pulseFactor = (1.0 + sin(angle)) / 2.0 // 0.0 to 1.0
    context.saveGState()
    switch theme {
    case .redPetals:
        // Warm golden god ray glow pulse from top right
        let glowColor = CGColor(red: 1.0, green: 0.85, blue: 0.5, alpha: CGFloat(0.04 + 0.05 * pulseFactor))
        context.setFillColor(glowColor)
        context.setBlendMode(.screen)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    case .electricSparks:
        // Violet storm lightning pulse
        let lightningPulse = (sin(angle * 4.0) > 0.85) ? 0.08 : 0.02
        let glowColor = CGColor(red: 0.6, green: 0.7, blue: 1.0, alpha: CGFloat(lightningPulse))
        context.setFillColor(glowColor)
        context.setBlendMode(.screen)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    case .cosmicStars:
        // Deep purple/cyan cosmic pulse
        let glowColor = CGColor(red: 0.3, green: 0.5, blue: 1.0, alpha: CGFloat(0.03 + 0.04 * pulseFactor))
        context.setFillColor(glowColor)
        context.setBlendMode(.screen)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    case .flameEmbers:
        // Warm fiery orange lantern & dragon glow
        let glowColor = CGColor(red: 1.0, green: 0.5, blue: 0.1, alpha: CGFloat(0.04 + 0.06 * pulseFactor))
        context.setFillColor(glowColor)
        context.setBlendMode(.screen)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    }
    context.restoreGState()

    // 3. Dynamic animated particles
    for p in particles {
        // Continuous wrapping coordinates across the 16s period
        let rawX = (p.xRatio + p.speedX * t).truncatingRemainder(dividingBy: 1.0)
        let curXRatio = rawX < 0 ? rawX + 1.0 : rawX
        
        let rawY = (p.yRatio + p.speedY * t).truncatingRemainder(dividingBy: 1.0)
        let curYRatio = rawY < 0 ? rawY + 1.0 : rawY

        let wobble = sin(angle * p.wobbleFreq + p.phase) * p.wobbleAmp
        let px = curXRatio * Double(width) + wobble
        let py = curYRatio * Double(height)

        context.saveGState()

        switch theme {
        case .redPetals:
            // Crimson spider lily petals
            context.setBlendMode(.normal)
            let petalColor = CGColor(red: 0.9, green: 0.08, blue: 0.12, alpha: CGFloat(p.opacity))
            context.setFillColor(petalColor)
            
            context.translateBy(x: CGFloat(px), y: CGFloat(py))
            context.rotate(by: CGFloat(angle * 2.0 + p.phase))
            let petalRect = CGRect(x: -p.size/2, y: -p.size, width: p.size, height: p.size * 1.8)
            context.fillEllipse(in: petalRect)

        case .electricSparks:
            // Electric lightning sparks
            context.setBlendMode(.screen)
            let sparkColor = CGColor(red: 0.7, green: 0.85, blue: 1.0, alpha: CGFloat(p.opacity * (0.6 + 0.4 * sin(angle * 6.0 + p.phase))))
            context.setFillColor(sparkColor)
            context.fillEllipse(in: CGRect(x: CGFloat(px) - CGFloat(p.size)/2, y: CGFloat(py) - CGFloat(p.size)/2, width: CGFloat(p.size), height: CGFloat(p.size)))

        case .cosmicStars:
            // Glowing cosmic stardust
            context.setBlendMode(.screen)
            let starAlpha = CGFloat(p.opacity * (0.5 + 0.5 * sin(angle * 3.0 + p.phase)))
            let starColor = CGColor(red: 0.6, green: 0.9, blue: 1.0, alpha: starAlpha)
            context.setFillColor(starColor)
            context.fillEllipse(in: CGRect(x: CGFloat(px) - CGFloat(p.size)/2, y: CGFloat(py) - CGFloat(p.size)/2, width: CGFloat(p.size), height: CGFloat(p.size)))

        case .flameEmbers:
            // Glowing fire embers
            context.setBlendMode(.screen)
            let emberAlpha = CGFloat(p.opacity * (0.6 + 0.4 * sin(angle * 4.0 + p.phase)))
            let emberColor = CGColor(red: 1.0, green: 0.65, blue: 0.15, alpha: emberAlpha)
            context.setFillColor(emberColor)
            context.fillEllipse(in: CGRect(x: CGFloat(px) - CGFloat(p.size)/2, y: CGFloat(py) - CGFloat(p.size)/2, width: CGFloat(p.size), height: CGFloat(p.size)))
        }

        context.restoreGState()
    }

    return buffer
}

func makeAnimeLiveWallpaper(
    imagePath: String,
    outputMP4URL: URL,
    outputThumbURL: URL,
    theme: ParticleTheme,
    durationSeconds: Double = 16.0,
    fps: Int32 = 60
) throws {
    guard let nsImage = NSImage(contentsOfFile: imagePath),
          let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        throw NSError(domain: "ImageError", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to load CGImage"])
    }

    // Save thumbnail
    let thumbSize = NSSize(width: 640, height: 360)
    let thumbImage = NSImage(size: thumbSize)
    thumbImage.lockFocus()
    nsImage.draw(in: NSRect(origin: .zero, size: thumbSize), from: NSRect(origin: .zero, size: nsImage.size), operation: .copy, fraction: 1.0)
    thumbImage.unlockFocus()
    if let tiff = thumbImage.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let jpeg = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.85]) {
        try jpeg.write(to: outputThumbURL)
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
            AVVideoAverageBitRateKey: 6_500_000,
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
    let particles = generateParticles(count: 65, theme: theme)

    for frame in 0..<totalFrames {
        let t = Double(frame) / Double(totalFrames)

        var spin = 0
        while !writerInput.isReadyForMoreMediaData && spin < 100 {
            Thread.sleep(forTimeInterval: 0.005)
            spin += 1
        }

        guard let buffer = renderFrame(
            cgImage: cgImage,
            width: width,
            height: height,
            t: t,
            theme: theme,
            particles: particles,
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

    let animeItems: [(name: String, image: String, theme: ParticleTheme, id: UUID)] = [
        (
            name: "Itachi Uchiha — Crow Monarch in Spider Lily Meadow",
            image: "/Users/arthpratapsingh/.gemini/antigravity-ide/brain/89f8c27e-9730-44a4-9eae-2267640274ee/itachi_spider_lilies_1791275999630.jpg",
            theme: .redPetals,
            id: UUID(uuidString: "7A1102A1-F428-4E40-B8B7-99E4CC010101")!
        ),
        (
            name: "Sasuke Uchiha — Chidori Lightning over Storm Tide",
            image: "/Users/arthpratapsingh/.gemini/antigravity-ide/brain/89f8c27e-9730-44a4-9eae-2267640274ee/sasuke_chidori_storm_1791276082814.jpg",
            theme: .electricSparks,
            id: UUID(uuidString: "7A1102A1-F428-4E40-B8B7-99E4CC020202")!
        ),
        (
            name: "Celestial Void Sorcerer — Infinite Galaxy",
            image: "/Users/arthpratapsingh/.gemini/antigravity-ide/brain/89f8c27e-9730-44a4-9eae-2267640274ee/celestial_sorcerer_void_1791276129530.jpg",
            theme: .cosmicStars,
            id: UUID(uuidString: "7A1102A1-F428-4E40-B8B7-99E4CC030303")!
        ),
        (
            name: "Sun Breathing Flame Dragon — Snowbound Shrine",
            image: "/Users/arthpratapsingh/.gemini/antigravity-ide/brain/89f8c27e-9730-44a4-9eae-2267640274ee/flame_dragon_samurai_1791276155932.jpg",
            theme: .flameEmbers,
            id: UUID(uuidString: "7A1102A1-F428-4E40-B8B7-99E4CC040404")!
        )
    ]

    var newlyAdded: [WallpaperItem] = []

    for item in animeItems {
        let videoFile = "\(item.id.uuidString).mp4"
        let thumbFile = "\(item.id.uuidString)_thumb.jpg"
        let outVideoURL = libraryDir.appendingPathComponent(videoFile)
        let outThumbURL = libraryDir.appendingPathComponent(thumbFile)

        print("==> Rendering 1080p 60fps Motion Live Wallpaper: \(item.name)...")
        do {
            try makeAnimeLiveWallpaper(
                imagePath: item.image,
                outputMP4URL: outVideoURL,
                outputThumbURL: outThumbURL,
                theme: item.theme,
                durationSeconds: 16.0,
                fps: 60
            )

            let fileSize = (try? FileManager.default.attributesOfItem(atPath: outVideoURL.path)[.size] as? Int64) ?? 0
            print("Successfully rendered \(item.name) (\(fileSize / 1024) KB)")

            let wp = WallpaperItem(
                id: item.id,
                name: item.name,
                relativeFilePath: "Library/\(videoFile)",
                thumbnailPath: "Library/\(thumbFile)",
                dateAdded: Date(),
                category: "Anime",
                duration: 16.0,
                fileSize: fileSize,
                videoWidth: 1920,
                videoHeight: 1080
            )
            newlyAdded.append(wp)
        } catch {
            print("Failed to render \(item.name): \(error)")
        }
    }

    // Filter out previous versions with same IDs if any
    let newIDs = Set(newlyAdded.map { $0.id })
    catalog.removeAll(where: { newIDs.contains($0.id) })

    // Insert new anime wallpapers at top of catalog
    catalog.insert(contentsOf: newlyAdded, at: 0)

    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    encoder.dateEncodingStrategy = .iso8601
    if let data = try? encoder.encode(catalog) {
        try? data.write(to: metadataURL)
        print("Updated wallpapers.json! Total library items: \(catalog.count)")
    }

    // Set Itachi as active wallpaper in UserDefaults
    let itachiID = "7A1102A1-F428-4E40-B8B7-99E4CC010101"
    UserDefaults.standard.set(itachiID, forKey: "Arth_lastActiveWallpaperID")
    print("Set active wallpaper: Itachi Uchiha — Crow Monarch in Spider Lily Meadow (\(itachiID))")
}

main()
