import Foundation
import AVFoundation
import AppKit
import CoreGraphics
import CoreVideo

// MARK: - Particle & Star Models

struct Star {
    let x: CGFloat
    let y: CGFloat
    let radius: CGFloat
    let harmonic: Int
    let phase: CGFloat
    let baseAlpha: CGFloat
}

struct Particle {
    let startX: CGFloat
    let startY: CGFloat
    let speedY: CGFloat
    let driftFreq: CGFloat
    let driftAmp: CGFloat
    let size: CGFloat
    let r: CGFloat
    let g: CGFloat
    let b: CGFloat
    let baseAlpha: CGFloat
}

struct TransitVehicle {
    let pathStart: CGPoint
    let pathControl1: CGPoint
    let pathControl2: CGPoint
    let pathEnd: CGPoint
    let color: (r: CGFloat, g: CGFloat, b: CGFloat)
    let length: CGFloat
    let size: CGFloat
    let offsetFraction: CGFloat
}

struct RainStreak {
    let x: CGFloat
    let speed: CGFloat
    let length: CGFloat
    let alpha: CGFloat
    let phase: CGFloat
}

// MARK: - Futuristic City Video Renderer

func renderCityLoop(
    sourceImagePath: String,
    outputURL: URL,
    targetWidth: Int,
    targetHeight: Int,
    isPortrait: Bool,
    durationSeconds: Double = 16.0,
    fps: Int32 = 60
) throws {
    guard let nsImage = NSImage(contentsOfFile: sourceImagePath),
          let cgImage = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        throw NSError(domain: "ImageError", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to load base image: \(sourceImagePath)"])
    }

    if FileManager.default.fileExists(atPath: outputURL.path) {
        try? FileManager.default.removeItem(at: outputURL)
    }

    let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
    let videoSettings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: targetWidth,
        AVVideoHeightKey: targetHeight,
        AVVideoCompressionPropertiesKey: [
            AVVideoAverageBitRateKey: 12_000_000,
            AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
            AVVideoExpectedSourceFrameRateKey: fps
        ]
    ]

    let writerInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
    writerInput.expectsMediaDataInRealTime = false

    let adaptorAttrs: [String: Any] = [
        kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32ARGB),
        kCVPixelBufferWidthKey as String: targetWidth,
        kCVPixelBufferHeightKey as String: targetHeight,
        kCVPixelBufferCGImageCompatibilityKey as String: true,
        kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
    ]

    let adaptor = AVAssetWriterInputPixelBufferAdaptor(
        assetWriterInput: writerInput,
        sourcePixelBufferAttributes: adaptorAttrs
    )

    writer.add(writerInput)
    guard writer.startWriting() else {
        throw writer.error ?? NSError(domain: "AVAssetWriter", code: 2, userInfo: nil)
    }
    writer.startSession(atSourceTime: .zero)

    let totalFrames = Int(durationSeconds * Double(fps))
    let W = CGFloat(targetWidth)
    let H = CGFloat(targetHeight)

    // Pre-generate stars for sky area (top 30%)
    var stars: [Star] = []
    let starCount = isPortrait ? 60 : 90
    var rng = UInt64(42)
    func nextRand() -> CGFloat {
        rng = rng &* 6364136223846793005 &+ 1442695040888963407
        return CGFloat((rng >> 32) & 0xFFFF) / 65535.0
    }

    for _ in 0..<starCount {
        let sx = nextRand() * W
        let sy = nextRand() * (H * 0.32)
        let r = 0.8 + nextRand() * 1.6
        let harm = 1 + Int(nextRand() * 4) // integer harmonic for seamless loop
        let ph = nextRand() * 2.0 * .pi
        let a = 0.3 + nextRand() * 0.5
        stars.append(Star(x: sx, y: sy, radius: r, harmonic: harm, phase: ph, baseAlpha: a))
    }

    // Pre-generate floating embers / bokeh particles
    var particles: [Particle] = []
    let particleCount = isPortrait ? 90 : 130
    for _ in 0..<particleCount {
        let px = nextRand() * W
        let py = nextRand() * H
        let sp = 15.0 + nextRand() * 35.0
        let dFreq = CGFloat(1 + Int(nextRand() * 3))
        let dAmp = 12.0 + nextRand() * 25.0
        let sz = 1.2 + nextRand() * 3.2
        let isCyan = nextRand() > 0.45
        let pr: CGFloat = isCyan ? 0.2 : 1.0
        let pg: CGFloat = isCyan ? 0.9 : 0.6
        let pb: CGFloat = isCyan ? 1.0 : 0.2
        let ba = 0.25 + nextRand() * 0.55
        particles.append(Particle(startX: px, startY: py, speedY: sp, driftFreq: dFreq, driftAmp: dAmp, size: sz, r: pr, g: pg, b: pb, baseAlpha: ba))
    }

    // Pre-generate rain streaks
    var rainStreaks: [RainStreak] = []
    let rainCount = isPortrait ? 180 : 260
    for _ in 0..<rainCount {
        let rx = nextRand() * W
        let rsp = 900.0 + nextRand() * 600.0 // pixels per second
        let rlen = 22.0 + nextRand() * 35.0
        let ra = 0.12 + nextRand() * 0.22
        let rph = nextRand() * 1.0
        rainStreaks.append(RainStreak(x: rx, speed: rsp, length: rlen, alpha: ra, phase: rph))
    }

    // Skybridge curve bezier points for vehicles
    let p0 = isPortrait ? CGPoint(x: -80, y: H * 0.45) : CGPoint(x: -120, y: H * 0.38)
    let c1 = isPortrait ? CGPoint(x: W * 0.35, y: H * 0.48) : CGPoint(x: W * 0.35, y: H * 0.34)
    let c2 = isPortrait ? CGPoint(x: W * 0.70, y: H * 0.38) : CGPoint(x: W * 0.68, y: H * 0.26)
    let p3 = isPortrait ? CGPoint(x: W + 80, y: H * 0.32) : CGPoint(x: W + 120, y: H * 0.22)

    func bezierPoint(t: CGFloat, a: CGPoint, b: CGPoint, c: CGPoint, d: CGPoint) -> CGPoint {
        let u = 1.0 - t
        let tt = t * t
        let uu = u * u
        let uuu = uu * u
        let ttt = tt * t
        var p = CGPoint.zero
        p.x = uuu * a.x + 3 * uu * t * b.x + 3 * u * tt * c.x + ttt * d.x
        p.y = uuu * a.y + 3 * uu * t * b.y + 3 * u * tt * c.y + ttt * d.y
        return p
    }

    let moonCenter = isPortrait ? CGPoint(x: W * 0.60, y: H * 0.11) : CGPoint(x: W * 0.61, y: H * 0.17)

    print("Rendering \(totalFrames) frames (\(durationSeconds)s @ \(fps)fps) for \(outputURL.lastPathComponent)...")

    let rgbColorSpace = CGColorSpaceCreateDeviceRGB()

    for frame in 0..<totalFrames {
        let t = CGFloat(frame) / CGFloat(totalFrames) // 0.0 to 1.0
        let angle = t * 2.0 * .pi

        // 1. Obtain a CVPixelBuffer from pool or allocate
        var pixelBuffer: CVPixelBuffer?
        if let pool = adaptor.pixelBufferPool {
            CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixelBuffer)
        }
        if pixelBuffer == nil {
            let attrs: [CFString: Any] = [
                kCVPixelBufferCGImageCompatibilityKey: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey: true
            ]
            CVPixelBufferCreate(kCFAllocatorDefault, targetWidth, targetHeight, kCVPixelFormatType_32ARGB, attrs as CFDictionary, &pixelBuffer)
        }
        guard let buffer = pixelBuffer else { continue }

        CVPixelBufferLockBaseAddress(buffer, [])
        guard let pxData = CVPixelBufferGetBaseAddress(buffer) else {
            CVPixelBufferUnlockBaseAddress(buffer, [])
            continue
        }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)

        guard let ctx = CGContext(
            data: pxData,
            width: targetWidth,
            height: targetHeight,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: rgbColorSpace,
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
        ) else {
            CVPixelBufferUnlockBaseAddress(buffer, [])
            continue
        }

        ctx.saveGState()

        // 2. Camera breathing: subtle harmonic scale & pan (perfect 0 at boundaries)
        let camScale: CGFloat = 1.0 + 0.024 * (1.0 - cos(angle)) / 2.0
        let camPanX: CGFloat = 12.0 * sin(angle)
        let camPanY: CGFloat = 7.0 * sin(2.0 * angle)

        let scaledW = W * camScale
        let scaledH = H * camScale
        let camOriginX = (W - scaledW) / 2.0 + camPanX
        let camOriginY = (H - scaledH) / 2.0 + camPanY

        // Draw Base City Artwork
        ctx.draw(cgImage, in: CGRect(x: camOriginX, y: camOriginY, width: scaledW, height: scaledH))

        // 3. Moon Shimmer & Subtle Atmospheric Rays
        let moonPulse = 0.12 * sin(angle) + 0.06 * sin(2.0 * angle)
        let moonRadius = isPortrait ? W * 0.35 : W * 0.22
        let moonColors = [
            CGColor(red: 0.9, green: 0.95, blue: 1.0, alpha: 0.18 + moonPulse),
            CGColor(red: 0.5, green: 0.7, blue: 0.9, alpha: 0.08 + moonPulse * 0.5),
            CGColor(red: 0.1, green: 0.2, blue: 0.4, alpha: 0.0)
        ] as CFArray
        let moonLocations: [CGFloat] = [0.0, 0.4, 1.0]
        if let moonGradient = CGGradient(colorsSpace: rgbColorSpace, colors: moonColors, locations: moonLocations) {
            ctx.drawRadialGradient(
                moonGradient,
                startCenter: moonCenter,
                startRadius: 4.0,
                endCenter: moonCenter,
                endRadius: moonRadius,
                options: [.drawsAfterEndLocation]
            )
        }

        // 4. Subtle Twinkling Stars in Sky Breaks
        for star in stars {
            let starBrightness = star.baseAlpha + 0.35 * sin(CGFloat(star.harmonic) * angle + star.phase)
            if starBrightness > 0.05 {
                ctx.setFillColor(CGColor(red: 0.95, green: 0.98, blue: 1.0, alpha: max(0, min(1, starBrightness))))
                ctx.fillEllipse(in: CGRect(
                    x: star.x - star.radius,
                    y: star.y - star.radius,
                    width: star.radius * 2,
                    height: star.radius * 2
                ))
            }
        }

        // 5. Drifting Clouds Across Upper Sky
        let cloudShift = (t * W * 0.8).truncatingRemainder(dividingBy: W)
        let cloudAlpha = 0.09 + 0.03 * sin(angle)
        ctx.saveGState()
        ctx.setBlendMode(.screen)
        ctx.setFillColor(CGColor(red: 0.3, green: 0.45, blue: 0.65, alpha: cloudAlpha))
        // Multiple soft layered cloud ellipses wrapping seamlessly
        for offset in [-W, 0, W] {
            let cx = cloudShift + offset
            ctx.fillEllipse(in: CGRect(x: cx, y: H * 0.02, width: W * 0.75, height: H * 0.18))
            ctx.fillEllipse(in: CGRect(x: cx + W * 0.3, y: H * 0.08, width: W * 0.65, height: H * 0.14))
        }
        ctx.restoreGState()

        // 6. Volumetric Light Shift / Neon Signs Harmonic Breathing
        let neonCyanPulse = 0.12 * sin(2.0 * angle) + 0.05 * sin(4.0 * angle)
        let neonMagentaPulse = 0.14 * sin(3.0 * angle + 1.2) + 0.06 * sin(6.0 * angle)

        ctx.saveGState()
        ctx.setBlendMode(.screen)
        // Mid-left neon signage glow
        let leftNeonRect = isPortrait ?
            CGRect(x: W * 0.05, y: H * 0.28, width: W * 0.35, height: H * 0.40) :
            CGRect(x: W * 0.03, y: H * 0.22, width: W * 0.25, height: H * 0.50)
        ctx.setFillColor(CGColor(red: 0.0, green: 0.85, blue: 1.0, alpha: 0.08 + neonCyanPulse))
        ctx.fillEllipse(in: leftNeonRect)

        // Mid-right neon billboard glow
        let rightNeonRect = isPortrait ?
            CGRect(x: W * 0.65, y: H * 0.22, width: W * 0.30, height: H * 0.45) :
            CGRect(x: W * 0.72, y: H * 0.18, width: W * 0.25, height: H * 0.55)
        ctx.setFillColor(CGColor(red: 1.0, green: 0.15, blue: 0.65, alpha: 0.09 + neonMagentaPulse))
        ctx.fillEllipse(in: rightNeonRect)
        ctx.restoreGState()

        // 7. Small Futuristic Vehicles Traversal Along the Elevated Skyway
        ctx.saveGState()
        ctx.setBlendMode(.plusLighter)
        // Two streams of vehicles moving at integer loops across duration
        let vehicleCount = 3
        for i in 0..<vehicleCount {
            let loopOffset = CGFloat(i) / CGFloat(vehicleCount)
            // Vehicle forward: 2 complete cycles over duration
            let vProgress = (t * 2.0 + loopOffset).truncatingRemainder(dividingBy: 1.0)
            let vPos = bezierPoint(t: vProgress, a: p0, b: c1, c: c2, d: p3)

            // Vehicle head glow (cyan/white)
            let headR: CGFloat = isPortrait ? 5.0 : 4.0
            ctx.setFillColor(CGColor(red: 0.5, green: 0.95, blue: 1.0, alpha: 0.9))
            ctx.fillEllipse(in: CGRect(x: vPos.x - headR, y: vPos.y - headR, width: headR * 2, height: headR * 2))

            // Trail streak backwards along tangent
            let trailSteps = 10
            for step in 1...trailSteps {
                let backProgress = max(0.0, vProgress - CGFloat(step) * 0.008)
                let backPos = bezierPoint(t: backProgress, a: p0, b: c1, c: c2, d: p3)
                let stepAlpha = 0.7 * (1.0 - CGFloat(step) / CGFloat(trailSteps))
                let stepR = headR * (1.0 - CGFloat(step) / CGFloat(trailSteps) * 0.6)
                ctx.setFillColor(CGColor(red: 0.1, green: 0.8, blue: 1.0, alpha: stepAlpha))
                ctx.fillEllipse(in: CGRect(x: backPos.x - stepR, y: backPos.y - stepR, width: stepR * 2, height: stepR * 2))
            }

            // Return lane red taillight vehicle (moving reverse)
            let vRevProgress = (1.0 - ((t * 1.5 + loopOffset).truncatingRemainder(dividingBy: 1.0)))
            let vRevPos = bezierPoint(t: vRevProgress, a: p0, b: c1, c: c2, d: p3)
            let revY = vRevPos.y + 6.0 // slightly lower lane
            ctx.setFillColor(CGColor(red: 1.0, green: 0.25, blue: 0.35, alpha: 0.85))
            ctx.fillEllipse(in: CGRect(x: vRevPos.x - headR, y: revY - headR, width: headR * 2, height: headR * 2))

            for step in 1...8 {
                let backRevProg = min(1.0, vRevProgress + CGFloat(step) * 0.007)
                let backPos = bezierPoint(t: backRevProg, a: p0, b: c1, c: c2, d: p3)
                let stepAlpha = 0.6 * (1.0 - CGFloat(step) / 8.0)
                let stepR = headR * (1.0 - CGFloat(step) / 8.0 * 0.5)
                ctx.setFillColor(CGColor(red: 1.0, green: 0.2, blue: 0.3, alpha: stepAlpha))
                ctx.fillEllipse(in: CGRect(x: backPos.x - stepR, y: backPos.y + 6.0 - stepR, width: stepR * 2, height: stepR * 2))
            }
        }
        ctx.restoreGState()

        // 8. Low-Drifting Street Mist & Wet Road Ripples
        let fogShift = (t * W * 0.4).truncatingRemainder(dividingBy: W)
        let fogPulse = 0.08 + 0.02 * sin(angle)
        ctx.saveGState()
        ctx.setBlendMode(.screen)
        ctx.setFillColor(CGColor(red: 0.45, green: 0.65, blue: 0.85, alpha: fogPulse))
        for offset in [-W, 0, W] {
            let fx = fogShift + offset
            ctx.fillEllipse(in: CGRect(x: fx, y: H * 0.72, width: W * 0.8, height: H * 0.16))
            ctx.fillEllipse(in: CGRect(x: fx + W * 0.25, y: H * 0.80, width: W * 0.7, height: H * 0.15))
        }

        // Wet road reflection shimmer (lower 30%)
        let roadShimmer = 0.05 * sin(4.0 * angle) + 0.03 * sin(8.0 * angle)
        let roadGlowColors = [
            CGColor(red: 0.1, green: 0.6, blue: 0.9, alpha: 0.06 + roadShimmer),
            CGColor(red: 0.8, green: 0.1, blue: 0.6, alpha: 0.05 + roadShimmer),
            CGColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 0.0)
        ] as CFArray
        if let roadGrad = CGGradient(colorsSpace: rgbColorSpace, colors: roadGlowColors, locations: [0.0, 0.5, 1.0]) {
            ctx.drawLinearGradient(
                roadGrad,
                start: CGPoint(x: W * 0.5, y: H * 0.70),
                end: CGPoint(x: W * 0.5, y: H),
                options: []
            )
        }
        ctx.restoreGState()

        // 9. Floating Ambient Dust / Neon Embers
        ctx.saveGState()
        ctx.setBlendMode(.plusLighter)
        for p in particles {
            let totalDist = p.speedY * CGFloat(durationSeconds)
            let currY = (p.startY - t * totalDist).truncatingRemainder(dividingBy: H)
            let wrappedY = currY < 0 ? currY + H : currY
            let driftAngle = p.driftFreq * angle
            let currX = (p.startX + p.driftAmp * sin(driftAngle)).truncatingRemainder(dividingBy: W)
            let wrappedX = currX < 0 ? currX + W : currX

            let pAlpha = p.baseAlpha * (0.6 + 0.4 * sin(driftAngle * 2.0))
            ctx.setFillColor(CGColor(red: p.r, green: p.g, blue: p.b, alpha: max(0, min(1, pAlpha))))
            ctx.fillEllipse(in: CGRect(x: wrappedX - p.size, y: wrappedY - p.size, width: p.size * 2, height: p.size * 2))
        }
        ctx.restoreGState()

        // 10. Cinematic Rain Streaks
        ctx.saveGState()
        ctx.setStrokeColor(CGColor(red: 0.85, green: 0.92, blue: 1.0, alpha: 0.18))
        ctx.setLineWidth(1.1)
        let slantX: CGFloat = 8.0 // wind slant
        for r in rainStreaks {
            let totalFall = r.speed * CGFloat(durationSeconds)
            let rawY = (r.phase * H + t * totalFall).truncatingRemainder(dividingBy: H + r.length * 2.0)
            let ry = rawY - r.length
            let rx = (r.x + t * slantX * 30.0).truncatingRemainder(dividingBy: W)

            ctx.beginPath()
            ctx.move(to: CGPoint(x: rx, y: ry))
            ctx.addLine(to: CGPoint(x: rx + slantX, y: ry + r.length))
            ctx.strokePath()
        }
        ctx.restoreGState()

        ctx.restoreGState()
        CVPixelBufferUnlockBaseAddress(buffer, [])

        // Append to video stream
        var spin = 0
        while !writerInput.isReadyForMoreMediaData && spin < 200 {
            Thread.sleep(forTimeInterval: 0.005)
            spin += 1
        }

        let presentationTime = CMTime(value: Int64(frame), timescale: fps)
        adaptor.append(buffer, withPresentationTime: presentationTime)

        if frame % 120 == 0 || frame == totalFrames - 1 {
            let pct = Int(Double(frame + 1) / Double(totalFrames) * 100)
            print("  Progress: \(pct)% (\(frame + 1)/\(totalFrames) frames)")
        }
    }

    writerInput.markAsFinished()
    let sema = DispatchSemaphore(value: 0)
    writer.finishWriting {
        sema.signal()
    }
    sema.wait()

    if writer.status == .failed {
        throw writer.error ?? NSError(domain: "AVAssetWriter", code: 3, userInfo: nil)
    }

    let fileSize = (try? FileManager.default.attributesOfItem(atPath: outputURL.path)[.size] as? NSNumber)?.int64Value ?? 0
    print("DONE: \(outputURL.lastPathComponent) (\(fileSize / (1024 * 1024)) MB)")
}

// MARK: - Execute Main Batch

let mobileImage = "/Users/arthpratapsingh/.gemini/antigravity-ide/brain/89f8c27e-9730-44a4-9eae-2267640274ee/futuristic_night_city_1791285358097.jpg"
let desktopImage = "/Users/arthpratapsingh/.gemini/antigravity-ide/brain/89f8c27e-9730-44a4-9eae-2267640274ee/cyber_night_city_wide_1791285386003.jpg"

let outputDir = URL(fileURLWithPath: "/Users/arthpratapsingh/.gemini/antigravity-ide/brain/89f8c27e-9730-44a4-9eae-2267640274ee")

let mobileMP4 = outputDir.appendingPathComponent("futuristic_night_city_mobile_9x16.mp4")
let desktopMP4 = outputDir.appendingPathComponent("futuristic_night_city_desktop_16x9.mp4")

print("=== Starting 9:16 Mobile Live Wallpaper Rendering ===")
try renderCityLoop(
    sourceImagePath: mobileImage,
    outputURL: mobileMP4,
    targetWidth: 1080,
    targetHeight: 1920,
    isPortrait: true,
    durationSeconds: 16.0,
    fps: 60
)

print("=== Starting 16:9 Desktop Live Wallpaper Rendering ===")
try renderCityLoop(
    sourceImagePath: desktopImage,
    outputURL: desktopMP4,
    targetWidth: 1920,
    targetHeight: 1080,
    isPortrait: false,
    durationSeconds: 16.0,
    fps: 60
)
