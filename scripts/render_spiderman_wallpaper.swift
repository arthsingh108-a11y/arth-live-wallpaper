import Foundation
import AVFoundation
import AppKit
import CoreGraphics
import CoreVideo

// MARK: - Live Wallpaper Particle Model
struct FloatingParticle {
    let startX: CGFloat
    let startY: CGFloat
    let driftSpeedY: CGFloat
    let driftFreqX: CGFloat
    let driftAmpX: CGFloat
    let phaseX: CGFloat
    let radius: CGFloat
    let baseAlpha: CGFloat
    let colorType: Int // 0: electric cyan, 1: ice blue, 2: soft bokeh orb
}

// MARK: - Horizontal Light Beam Segment
struct LightBeamBand {
    let yMin: CGFloat // in 1080x1920 coordinates (from top)
    let yMax: CGFloat
    let speed: CGFloat
}

// MARK: - Spider-Man Live Wallpaper Renderer
class SpiderManLiveWallpaperRenderer {
    let width = 1080
    let height = 1920
    let duration: Double = 12.0
    let fps: Int32 = 60
    
    let bgImage: CGImage
    let spideyImage: CGImage
    let ledgeImage: CGImage
    let eyeBloomImage: CGImage
    let lightStripsImage: CGImage
    
    // Normalized eye coordinates relative to Spider-Man layer (1080x1920)
    // In top-down coordinates: leftEye = (485, 1257), rightEye = (603, 1235)
    let leftEyeOrig = CGPoint(x: 485.0, y: 1257.0)
    let rightEyeOrig = CGPoint(x: 603.0, y: 1235.0)
    let spideyPivot = CGPoint(x: 540.0, y: 1540.0)
    
    var particles: [FloatingParticle] = []
    
    // Horizontal light strip bands in the background (y measured from top)
    let beamBands: [LightBeamBand] = [
        LightBeamBand(yMin: 720, yMax: 780, speed: 1.0),
        LightBeamBand(yMin: 810, yMax: 870, speed: 0.8),
        LightBeamBand(yMin: 920, yMax: 980, speed: 1.2),
        LightBeamBand(yMin: 1030, yMax: 1090, speed: 0.9)
    ]
    
    init(scratchDir: String) throws {
        func loadCGImage(_ name: String) throws -> CGImage {
            let path = "\(scratchDir)/\(name)"
            guard let nsImg = NSImage(contentsOfFile: path),
                  let cgImg = nsImg.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                throw NSError(domain: "ImageLoadError", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to load \(name)"])
            }
            return cgImg
        }
        
        self.bgImage = try loadCGImage("bg_plate_1080x1920.jpg")
        self.spideyImage = try loadCGImage("spiderman_1080x1920.png")
        self.ledgeImage = try loadCGImage("foreground_ledge_1080x1920.png")
        self.eyeBloomImage = try loadCGImage("eye_bloom_1080x1920.png")
        self.lightStripsImage = try loadCGImage("light_strips_1080x1920.png")
        
        setupParticles()
    }
    
    private func setupParticles() {
        var seed: UInt64 = 0x501DE12_4A4E1
        func rnd() -> CGFloat {
            seed = (seed &* 6364136223846793005 &+ 1442695040888963407)
            let val = Double((seed >> 32) & 0xFFFFFFFF) / Double(0xFFFFFFFF)
            return CGFloat(val)
        }
        
        // 80 seamless drifting particles
        for _ in 0..<80 {
            let r = rnd()
            let type: Int
            let radius: CGFloat
            let baseAlpha: CGFloat
            let speed: CGFloat
            
            if r < 0.65 {
                type = 0 // Small sharp cyber cyan ember
                radius = 1.6 + rnd() * 1.8
                baseAlpha = 0.45 + rnd() * 0.35
                speed = 95.0 + rnd() * 70.0
            } else if r < 0.88 {
                type = 1 // Ice blue luminous particle
                radius = 2.2 + rnd() * 2.0
                baseAlpha = 0.30 + rnd() * 0.30
                speed = 65.0 + rnd() * 50.0
            } else {
                type = 2 // Soft foreground bokeh orb
                radius = 5.5 + rnd() * 6.5
                baseAlpha = 0.10 + rnd() * 0.14
                speed = 35.0 + rnd() * 30.0
            }
            
            let p = FloatingParticle(
                startX: rnd() * CGFloat(width),
                startY: rnd() * CGFloat(height),
                driftSpeedY: speed,
                driftFreqX: CGFloat(Int(1.0 + rnd() * 3.0)), // Integer harmonics for seamless loop
                driftAmpX: 10.0 + rnd() * 16.0,
                phaseX: rnd() * CGFloat.pi * 2.0,
                radius: radius,
                baseAlpha: baseAlpha,
                colorType: type
            )
            particles.append(p)
        }
    }
    
    func render(to outputURL: URL) throws {
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try? FileManager.default.removeItem(at: outputURL)
        }
        
        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 16_000_000,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoExpectedSourceFrameRateKey: fps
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
        guard writer.startWriting() else {
            throw writer.error ?? NSError(domain: "AVAssetWriter", code: 2, userInfo: nil)
        }
        writer.startSession(atSourceTime: .zero)
        
        let totalFrames = Int(duration * Double(fps)) // 720 frames
        print("Rendering Spider-Man 60 FPS Live Wallpaper: \(totalFrames) frames @ \(width)x\(height)...")
        
        let rgbColorSpace = CGColorSpaceCreateDeviceRGB()
        let W = CGFloat(width)
        let H = CGFloat(height)
        
        for frameIndex in 0..<totalFrames {
            let t = Double(frameIndex) / Double(totalFrames)
            let theta = t * 2.0 * .pi
            
            // 1. Slow, subtle camera movement & parallax
            let camX = CGFloat(5.0 * sin(theta))
            let camY = CGFloat(3.0 * cos(theta))
            let camScale = CGFloat(1.0 + 0.010 * (1.0 - cos(theta)) / 2.0)
            
            // 2. Spider-Man Autonomous Motion:
            // "Spider-Man slowly moves forward and slightly upward"
            let spideyScale = CGFloat(1.0 + 0.026 * (1.0 - cos(theta)) / 2.0)
            let spideyLift = CGFloat(-12.0 * (1.0 - cos(theta)) / 2.0)
            let spideySway = CGFloat(2.5 * sin(theta))
            let spideyBreath = CGFloat(0.8 * sin(2.0 * theta))
            
            // 3. Eye Glow & Pulse Modulation:
            // "His glowing eyes subtly pulse"
            let pulse = CGFloat(0.88 + 0.28 * sin(2.0 * theta) + 0.12 * cos(4.0 * theta))
            
            // 4. Background Light Strips Shimmer:
            // "Blue light strips continuously shimmer and move gently"
            let shimmerAlpha = CGFloat(0.88 + 0.12 * sin(3.0 * theta) * cos(5.0 * theta))
            
            var pixelBuffer: CVPixelBuffer?
            if let pool = adaptor.pixelBufferPool {
                CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixelBuffer)
            }
            if pixelBuffer == nil {
                let attrs: [CFString: Any] = [
                    kCVPixelBufferCGImageCompatibilityKey: true,
                    kCVPixelBufferCGBitmapContextCompatibilityKey: true
                ]
                CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32ARGB, attrs as CFDictionary, &pixelBuffer)
            }
            
            guard let buffer = pixelBuffer else { continue }
            CVPixelBufferLockBaseAddress(buffer, [])
            
            guard let pxdata = CVPixelBufferGetBaseAddress(buffer) else {
                CVPixelBufferUnlockBaseAddress(buffer, [])
                continue
            }
            
            let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
            guard let ctx = CGContext(
                data: pxdata,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: rgbColorSpace,
                bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
            ) else {
                CVPixelBufferUnlockBaseAddress(buffer, [])
                continue
            }
            
            // CoreGraphics coordinate space has (0, 0) at bottom-left
            ctx.setFillColor(CGColor(red: 0.01, green: 0.02, blue: 0.04, alpha: 1.0))
            ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
            
            // -----------------------------------------------------------------
            // LAYER 1: Deep Background Plate (Catwalks, towers, light strips)
            // -----------------------------------------------------------------
            ctx.saveGState()
            let bgParallaxX = camX * 0.35
            let bgParallaxY = camY * 0.35
            let bgRect = CGRect(
                x: bgParallaxX - (W * (camScale - 1.0)) * 0.5,
                y: bgParallaxY - (H * (camScale - 1.0)) * 0.5,
                width: W * camScale,
                height: H * camScale
            )
            ctx.draw(bgImage, in: bgRect)
            
            // -----------------------------------------------------------------
            // LAYER 2: Horizontal Neon Light Strips Dynamic Shimmer
            // -----------------------------------------------------------------
            ctx.saveGState()
            ctx.setBlendMode(.screen)
            ctx.setAlpha(0.60 * shimmerAlpha)
            ctx.draw(lightStripsImage, in: bgRect)
            
            // Gentle localized energy packets traveling along the horizontal light bands
            for band in beamBands {
                let bandCG_yMin = H - band.yMax
                let bandHeight = band.yMax - band.yMin
                
                let waveProgress = (CGFloat(t) * band.speed).truncatingRemainder(dividingBy: 1.0)
                let waveX = bgRect.minX + waveProgress * bgRect.width
                
                let packetW: CGFloat = 130.0
                let packetRect = CGRect(x: waveX - packetW * 0.5, y: bandCG_yMin, width: packetW, height: bandHeight)
                
                ctx.saveGState()
                ctx.clip(to: packetRect)
                let packetColors = [
                    CGColor(red: 0.0, green: 0.7, blue: 1.0, alpha: 0.0),
                    CGColor(red: 0.2, green: 0.9, blue: 1.0, alpha: 0.35 * shimmerAlpha),
                    CGColor(red: 0.0, green: 0.7, blue: 1.0, alpha: 0.0)
                ] as CFArray
                if let pGrad = CGGradient(colorsSpace: rgbColorSpace, colors: packetColors, locations: [0.0, 0.5, 1.0]) {
                    ctx.drawLinearGradient(
                        pGrad,
                        start: CGPoint(x: packetRect.minX, y: packetRect.midY),
                        end: CGPoint(x: packetRect.maxX, y: packetRect.midY),
                        options: []
                    )
                }
                ctx.restoreGState()
            }
            ctx.restoreGState() // end light strips
            ctx.restoreGState() // end background
            
            // -----------------------------------------------------------------
            // LAYER 3: Spider-Man Midground Layer
            // Emerges from behind foreground ledge, rises upward, leans forward
            // -----------------------------------------------------------------
            ctx.saveGState()
            
            let spideyPosX = camX * 0.75 + spideySway
            let spideyPosY = camY * 0.75 + spideyLift + spideyBreath
            
            let cgPivotX = spideyPivot.x
            let cgPivotY = H - spideyPivot.y
            
            ctx.translateBy(x: cgPivotX + spideyPosX, y: cgPivotY + spideyPosY)
            ctx.scaleBy(x: spideyScale, y: spideyScale)
            ctx.translateBy(x: -cgPivotX, y: -cgPivotY)
            
            // Subtle contact shadow
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: CGColor(red: 0.0, green: 0.02, blue: 0.05, alpha: 0.75))
            ctx.draw(spideyImage, in: CGRect(x: 0, y: 0, width: W, height: H))
            ctx.restoreGState()
            
            // Spider-Man Base Layer
            ctx.draw(spideyImage, in: CGRect(x: 0, y: 0, width: W, height: H))
            
            // -----------------------------------------------------------------
            // LAYER 4: Glowing Bright White-Blue Eyes with Focused Corona Bloom
            // -----------------------------------------------------------------
            let cgLeftEye = CGPoint(x: leftEyeOrig.x, y: H - leftEyeOrig.y)
            let cgRightEye = CGPoint(x: rightEyeOrig.x, y: H - rightEyeOrig.y)
            
            // Localized Eye Bloom Mask Overlay
            ctx.saveGState()
            ctx.setBlendMode(.screen)
            ctx.setAlpha(0.55 * pulse)
            ctx.draw(eyeBloomImage, in: CGRect(x: 0, y: 0, width: W, height: H))
            ctx.restoreGState()
            
            // Radiant, focused eye flares (cleanly contained to the mask)
            for eyeCenter in [cgLeftEye, cgRightEye] {
                ctx.saveGState()
                ctx.setBlendMode(.screen)
                
                // Tier 1: Soft Electric Blue Corona (radius ~22)
                let auraColors = [
                    CGColor(red: 0.0, green: 0.8, blue: 1.0, alpha: 0.50 * pulse),
                    CGColor(red: 0.0, green: 0.5, blue: 0.95, alpha: 0.20 * pulse),
                    CGColor(red: 0.0, green: 0.2, blue: 0.6, alpha: 0.0)
                ] as CFArray
                if let auraGrad = CGGradient(colorsSpace: rgbColorSpace, colors: auraColors, locations: [0.0, 0.5, 1.0]) {
                    ctx.drawRadialGradient(
                        auraGrad,
                        startCenter: eyeCenter,
                        startRadius: 2.0,
                        endCenter: eyeCenter,
                        endRadius: 24.0 * pulse,
                        options: []
                    )
                }
                
                // Tier 2: Electric Cyan Mid-Core (radius ~13)
                let flareColors = [
                    CGColor(red: 0.6, green: 0.95, blue: 1.0, alpha: 0.85 * pulse),
                    CGColor(red: 0.0, green: 0.85, blue: 1.0, alpha: 0.45 * pulse),
                    CGColor(red: 0.0, green: 0.60, blue: 1.0, alpha: 0.0)
                ] as CFArray
                if let flareGrad = CGGradient(colorsSpace: rgbColorSpace, colors: flareColors, locations: [0.0, 0.5, 1.0]) {
                    ctx.drawRadialGradient(
                        flareGrad,
                        startCenter: eyeCenter,
                        startRadius: 1.0,
                        endCenter: eyeCenter,
                        endRadius: 13.0 * pulse,
                        options: []
                    )
                }
                
                // Tier 3: Intense Diamond White Core (radius ~7)
                let coreColors = [
                    CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.98),
                    CGColor(red: 0.85, green: 0.96, blue: 1.0, alpha: 0.85 * pulse),
                    CGColor(red: 0.4, green: 0.85, blue: 1.0, alpha: 0.0)
                ] as CFArray
                if let coreGrad = CGGradient(colorsSpace: rgbColorSpace, colors: coreColors, locations: [0.0, 0.4, 1.0]) {
                    ctx.drawRadialGradient(
                        coreGrad,
                        startCenter: eyeCenter,
                        startRadius: 0.0,
                        endCenter: eyeCenter,
                        endRadius: 7.5 * pulse,
                        options: []
                    )
                }
                
                // Tier 4: Subtle Anamorphic Horizontal Flare Streak (CLIPPED to streakRect)
                let streakWidth: CGFloat = 36.0 * pulse
                let streakHeight: CGFloat = 3.0 * pulse
                let streakRect = CGRect(
                    x: eyeCenter.x - streakWidth * 0.5,
                    y: eyeCenter.y - streakHeight * 0.5,
                    width: streakWidth,
                    height: streakHeight
                )
                ctx.saveGState()
                ctx.clip(to: streakRect)
                let streakColors = [
                    CGColor(red: 0.0, green: 0.8, blue: 1.0, alpha: 0.0),
                    CGColor(red: 0.9, green: 0.98, blue: 1.0, alpha: 0.70 * pulse),
                    CGColor(red: 0.0, green: 0.8, blue: 1.0, alpha: 0.0)
                ] as CFArray
                if let streakGrad = CGGradient(colorsSpace: rgbColorSpace, colors: streakColors, locations: [0.0, 0.5, 1.0]) {
                    ctx.drawLinearGradient(
                        streakGrad,
                        start: CGPoint(x: streakRect.minX, y: eyeCenter.y),
                        end: CGPoint(x: streakRect.maxX, y: eyeCenter.y),
                        options: []
                    )
                }
                ctx.restoreGState()
                
                ctx.restoreGState()
            }
            
            ctx.restoreGState() // end Spider-Man transform
            
            // -----------------------------------------------------------------
            // LAYER 5: Foreground Metallic Ledge (Depth Separation)
            // -----------------------------------------------------------------
            ctx.saveGState()
            let fgParallaxX = -camX * 0.25
            let fgParallaxY = -camY * 0.25
            let ledgeRect = CGRect(x: fgParallaxX, y: fgParallaxY, width: W, height: H)
            ctx.draw(ledgeImage, in: ledgeRect)
            ctx.restoreGState()
            
            // -----------------------------------------------------------------
            // LAYER 6: Seamless 3D Floating Particle System
            // -----------------------------------------------------------------
            ctx.saveGState()
            ctx.setBlendMode(.screen)
            
            for p in particles {
                let totalDisp = p.driftSpeedY * CGFloat(duration)
                let rawY = (p.startY + CGFloat(t) * totalDisp).truncatingRemainder(dividingBy: H)
                let py = rawY
                
                let px = (p.startX + p.driftAmpX * sin(p.driftFreqX * CGFloat(theta) + p.phaseX))
                    .truncatingRemainder(dividingBy: W)
                
                let boundaryFade = sin(CGFloat.pi * (py / H))
                let alpha = p.baseAlpha * boundaryFade
                guard alpha > 0.01 else { continue }
                
                if p.colorType == 0 {
                    let pColors = [
                        CGColor(red: 0.9, green: 1.0, blue: 1.0, alpha: alpha),
                        CGColor(red: 0.0, green: 0.85, blue: 1.0, alpha: alpha * 0.6),
                        CGColor(red: 0.0, green: 0.5, blue: 1.0, alpha: 0.0)
                    ] as CFArray
                    if let pGrad = CGGradient(colorsSpace: rgbColorSpace, colors: pColors, locations: [0.0, 0.4, 1.0]) {
                        ctx.drawRadialGradient(pGrad, startCenter: CGPoint(x: px, y: py), startRadius: 0, endCenter: CGPoint(x: px, y: py), endRadius: p.radius * 1.8, options: [])
                    }
                } else if p.colorType == 1 {
                    let pColors = [
                        CGColor(red: 0.7, green: 0.9, blue: 1.0, alpha: alpha * 0.9),
                        CGColor(red: 0.1, green: 0.6, blue: 1.0, alpha: alpha * 0.4),
                        CGColor(red: 0.0, green: 0.3, blue: 0.8, alpha: 0.0)
                    ] as CFArray
                    if let pGrad = CGGradient(colorsSpace: rgbColorSpace, colors: pColors, locations: [0.0, 0.5, 1.0]) {
                        ctx.drawRadialGradient(pGrad, startCenter: CGPoint(x: px, y: py), startRadius: 0, endCenter: CGPoint(x: px, y: py), endRadius: p.radius * 1.5, options: [])
                    }
                } else {
                    let pColors = [
                        CGColor(red: 0.1, green: 0.7, blue: 1.0, alpha: alpha * 0.30),
                        CGColor(red: 0.0, green: 0.4, blue: 0.9, alpha: 0.12),
                        CGColor(red: 0.0, green: 0.1, blue: 0.4, alpha: 0.0)
                    ] as CFArray
                    if let pGrad = CGGradient(colorsSpace: rgbColorSpace, colors: pColors, locations: [0.0, 0.6, 1.0]) {
                        ctx.drawRadialGradient(pGrad, startCenter: CGPoint(x: px, y: py), startRadius: 0, endCenter: CGPoint(x: px, y: py), endRadius: p.radius * 2.2, options: [])
                    }
                }
            }
            ctx.restoreGState() // end particles
            
            // -----------------------------------------------------------------
            // LAYER 7: Upper Atmosphere Vignette for Phone Clock Readability
            // -----------------------------------------------------------------
            ctx.saveGState()
            let vignetteHeight: CGFloat = H * 0.38
            let topRect = CGRect(x: 0, y: H - vignetteHeight, width: W, height: vignetteHeight)
            ctx.clip(to: topRect)
            let topGradColors = [
                CGColor(red: 0.01, green: 0.02, blue: 0.05, alpha: 0.42),
                CGColor(red: 0.01, green: 0.02, blue: 0.05, alpha: 0.22),
                CGColor(red: 0.01, green: 0.02, blue: 0.05, alpha: 0.0)
            ] as CFArray
            if let topGrad = CGGradient(colorsSpace: rgbColorSpace, colors: topGradColors, locations: [0.0, 0.45, 1.0]) {
                ctx.drawLinearGradient(
                    topGrad,
                    start: CGPoint(x: 0, y: H),
                    end: CGPoint(x: 0, y: H - vignetteHeight),
                    options: []
                )
            }
            ctx.restoreGState()
            
            CVPixelBufferUnlockBaseAddress(buffer, [])
            
            var spin = 0
            while !writerInput.isReadyForMoreMediaData && spin < 200 {
                Thread.sleep(forTimeInterval: 0.005)
                spin += 1
            }
            
            let presentationTime = CMTime(value: Int64(frameIndex), timescale: fps)
            adaptor.append(buffer, withPresentationTime: presentationTime)
            
            if frameIndex % 120 == 0 || frameIndex == totalFrames - 1 {
                let pct = Int(Double(frameIndex + 1) / Double(totalFrames) * 100)
                print("  Rendering: \(pct)% (\(frameIndex + 1)/\(totalFrames) frames at 60 FPS)")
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
        print("SUCCESS: Rendered live wallpaper \(outputURL.lastPathComponent) (\(Double(fileSize) / (1024.0 * 1024.0)) MB)")
    }
}

// MARK: - Main Runner
let scratch = "/Users/arthpratapsingh/.gemini/antigravity-ide/brain/61492598-9741-4b24-8846-75de2b7fdad7/scratch"
let outputDir = URL(fileURLWithPath: "/Users/arthpratapsingh/Arth Live Wallpaper")
let wallpaperMP4 = outputDir.appendingPathComponent("SpiderMan_Futuristic_Lockscreen_9x16.mp4")

do {
    let renderer = try SpiderManLiveWallpaperRenderer(scratchDir: scratch)
    try renderer.render(to: wallpaperMP4)
} catch {
    print("Error rendering wallpaper: \(error)")
    exit(1)
}
