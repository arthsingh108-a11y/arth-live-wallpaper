import Foundation
import AVFoundation
import AppKit
import CoreGraphics
import CoreVideo

// MARK: - Floating Particle Model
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

// MARK: - Horizontal Catwalk Light Strip Band
struct CatwalkLightBand {
    let yMin: CGFloat // in 1920x1080 coordinates (from top)
    let yMax: CGFloat
    let xMin: CGFloat
    let xMax: CGFloat
    let speed: CGFloat
}

// MARK: - Spider-Man Desktop 16:9 Live Wallpaper Renderer
class SpiderManDesktopWallpaperRenderer {
    let width = 1920
    let height = 1080
    let duration: Double = 12.0
    let fps: Int32 = 60
    
    let bgImage: CGImage
    let spideyImage: CGImage
    let headImage: CGImage
    let lightsImage: CGImage
    let eyeBloomImage: CGImage
    
    // Normalized eye coordinates relative to 1920x1080 (measured from top)
    // Left eye: (723.0, 316.7), Right eye: (839.1, 355.5)
    let leftEyeOrig = CGPoint(x: 723.0, y: 316.7)
    let rightEyeOrig = CGPoint(x: 839.1, y: 355.5)
    
    // Neck/head pivot in 1920x1080 (from top)
    let headPivotOrig = CGPoint(x: 785.0, y: 340.0)
    
    // Body breathing pivot (crouch base on girder)
    let bodyPivotOrig = CGPoint(x: 620.0, y: 940.0)
    
    var particles: [FloatingParticle] = []
    
    // Catwalk light bands in the background industrial complex
    let catwalkBands: [CatwalkLightBand] = [
        CatwalkLightBand(yMin: 320, yMax: 380, xMin: 680, xMax: 1850, speed: 0.8),
        CatwalkLightBand(yMin: 420, yMax: 470, xMin: 720, xMax: 1750, speed: 1.1),
        CatwalkLightBand(yMin: 510, yMax: 560, xMin: 850, xMax: 1650, speed: 0.9),
        CatwalkLightBand(yMin: 630, yMax: 680, xMin: 950, xMax: 1550, speed: 1.2)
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
        
        self.bgImage = try loadCGImage("desktop_bg_plate_1920x1080.jpg")
        self.spideyImage = try loadCGImage("desktop_spiderman_1920x1080.png")
        self.headImage = try loadCGImage("desktop_head_1920x1080.png")
        self.lightsImage = try loadCGImage("desktop_cyan_lights_1920x1080.png")
        self.eyeBloomImage = try loadCGImage("desktop_eye_bloom_1920x1080.png")
        
        setupParticles()
    }
    
    private func setupParticles() {
        var seed: UInt64 = 0x77A19B_3C0DE1
        func rnd() -> CGFloat {
            seed = (seed &* 6364136223846793005 &+ 1442695040888963407)
            let val = Double((seed >> 32) & 0xFFFFFFFF) / Double(0xFFFFFFFF)
            return CGFloat(val)
        }
        
        for _ in 0..<90 {
            let r = rnd()
            let type: Int
            let radius: CGFloat
            let baseAlpha: CGFloat
            let speed: CGFloat
            
            if r < 0.65 {
                type = 0 // Small sharp cyber cyan ember
                radius = 1.5 + rnd() * 1.8
                baseAlpha = 0.40 + rnd() * 0.35
                speed = 70.0 + rnd() * 55.0
            } else if r < 0.88 {
                type = 1 // Ice blue luminous particle
                radius = 2.2 + rnd() * 2.2
                baseAlpha = 0.28 + rnd() * 0.28
                speed = 45.0 + rnd() * 40.0
            } else {
                type = 2 // Soft foreground bokeh orb
                radius = 6.0 + rnd() * 7.5
                baseAlpha = 0.10 + rnd() * 0.14
                speed = 25.0 + rnd() * 25.0
            }
            
            let p = FloatingParticle(
                startX: rnd() * CGFloat(width),
                startY: rnd() * CGFloat(height),
                driftSpeedY: speed,
                driftFreqX: CGFloat(Int(1.0 + rnd() * 3.0)), // Integer harmonics for seamless loop
                driftAmpX: 12.0 + rnd() * 22.0,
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
        print("Rendering Spider-Man 16:9 Widescreen Live Wallpaper: \(totalFrames) frames @ \(width)x\(height)...")
        
        let rgbColorSpace = CGColorSpaceCreateDeviceRGB()
        let W = CGFloat(width)
        let H = CGFloat(height)
        
        for frameIndex in 0..<totalFrames {
            let t = Double(frameIndex) / Double(totalFrames)
            let theta = t * 2.0 * .pi
            
            // 1. Fixed camera with subtle background parallax
            // "The camera must remain almost completely fixed... subtle background parallax"
            let bgParallaxX = CGFloat(1.5 * sin(theta))
            let bgParallaxY = CGFloat(0.8 * cos(theta))
            
            // 2. Spider-Man Breathing Motion:
            // 3 full natural breaths over 12 seconds
            let breathPhase = theta * 3.0
            let breathLift = CGFloat(2.0 * sin(breathPhase))
            let breathScale = CGFloat(1.0 + 0.006 * (1.0 - cos(breathPhase)) / 2.0)
            
            // 3. Head Natural Micro-Movement:
            // Subtle vigilant observant motion
            let headSwayX = CGFloat(1.2 * sin(theta))
            let headSwayY = CGFloat(0.6 * cos(theta))
            let headTilt = CGFloat(0.005 * sin(theta))
            
            // 4. Glowing Eyes Gentle Pulse:
            // "glowing eyes gently pulse"
            let pulse = CGFloat(0.86 + 0.24 * sin(2.0 * theta) + 0.12 * cos(4.0 * theta))
            
            // 5. Cyan Lights Shimmer & Flicker:
            // "cyan-blue lights continuously flicker and travel through the background"
            let shimmerAlpha = CGFloat(0.86 + 0.14 * sin(3.0 * theta) * cos(5.0 * theta))
            
            // Allocate pixel buffer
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
            
            // Fill background with deep OLED black
            ctx.setFillColor(CGColor(red: 0.01, green: 0.02, blue: 0.03, alpha: 1.0))
            ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
            
            // -----------------------------------------------------------------
            // LAYER 1: Deep Background Plate (Cyberpunk City, Catwalks, Towers)
            // -----------------------------------------------------------------
            ctx.saveGState()
            // Subtle background depth shift
            let bgRect = CGRect(x: bgParallaxX, y: bgParallaxY, width: W, height: H)
            ctx.draw(bgImage, in: bgRect)
            
            // -----------------------------------------------------------------
            // LAYER 2: Moving Blue Atmospheric Fog
            // "blue fog slowly moves"
            // -----------------------------------------------------------------
            ctx.saveGState()
            ctx.setBlendMode(.screen)
            // Soft rolling fog in the upper and mid ground across the cyberpunk towers
            let fogAlpha1 = CGFloat(0.12 + 0.04 * sin(theta))
            let fogAlpha2 = CGFloat(0.10 + 0.04 * cos(theta))
            
            // Fog wave 1 (drifts slowly from right to left)
            let fogX1 = (W * 0.4 + CGFloat(t) * 120.0).truncatingRemainder(dividingBy: W * 0.8)
            let fogRect1 = CGRect(x: fogX1, y: H * 0.45, width: 650, height: 350)
            ctx.saveGState()
            ctx.clip(to: fogRect1)
            let fogColors1 = [
                CGColor(red: 0.0, green: 0.4, blue: 0.8, alpha: 0.0),
                CGColor(red: 0.0, green: 0.6, blue: 0.95, alpha: fogAlpha1),
                CGColor(red: 0.0, green: 0.4, blue: 0.8, alpha: 0.0)
            ] as CFArray
            if let fGrad1 = CGGradient(colorsSpace: rgbColorSpace, colors: fogColors1, locations: [0.0, 0.5, 1.0]) {
                ctx.drawRadialGradient(
                    fGrad1,
                    startCenter: CGPoint(x: fogRect1.midX, y: fogRect1.midY),
                    startRadius: 20,
                    endCenter: CGPoint(x: fogRect1.midX, y: fogRect1.midY),
                    endRadius: 280,
                    options: []
                )
            }
            ctx.restoreGState()
            
            // Fog wave 2 (soft upper sky mist)
            let fogX2 = (W * 0.2 - CGFloat(t) * 90.0 + W).truncatingRemainder(dividingBy: W)
            let fogRect2 = CGRect(x: fogX2 - 250, y: H * 0.60, width: 700, height: 300)
            ctx.saveGState()
            ctx.clip(to: fogRect2)
            let fogColors2 = [
                CGColor(red: 0.0, green: 0.5, blue: 0.9, alpha: 0.0),
                CGColor(red: 0.1, green: 0.65, blue: 1.0, alpha: fogAlpha2),
                CGColor(red: 0.0, green: 0.5, blue: 0.9, alpha: 0.0)
            ] as CFArray
            if let fGrad2 = CGGradient(colorsSpace: rgbColorSpace, colors: fogColors2, locations: [0.0, 0.5, 1.0]) {
                ctx.drawRadialGradient(
                    fGrad2,
                    startCenter: CGPoint(x: fogRect2.midX, y: fogRect2.midY),
                    startRadius: 10,
                    endCenter: CGPoint(x: fogRect2.midX, y: fogRect2.midY),
                    endRadius: 300,
                    options: []
                )
            }
            ctx.restoreGState()
            ctx.restoreGState() // end fog
            
            // -----------------------------------------------------------------
            // LAYER 3: Cyan-Blue Background Lights Shimmer & Traveling Pulses
            // -----------------------------------------------------------------
            ctx.saveGState()
            ctx.setBlendMode(.screen)
            ctx.setAlpha(0.65 * shimmerAlpha)
            ctx.draw(lightsImage, in: bgRect)
            
            // Gentle localized energy pulses traveling along horizontal catwalks
            for band in catwalkBands {
                let bandCG_y = H - band.yMax
                let bandHeight = band.yMax - band.yMin
                let bandWidth = band.xMax - band.xMin
                
                let waveProgress = (CGFloat(t) * band.speed).truncatingRemainder(dividingBy: 1.0)
                let waveX = band.xMin + waveProgress * bandWidth
                
                let packetW: CGFloat = 160.0
                let packetRect = CGRect(x: waveX - packetW * 0.5, y: bandCG_y, width: packetW, height: bandHeight)
                
                ctx.saveGState()
                ctx.clip(to: packetRect)
                let packetColors = [
                    CGColor(red: 0.0, green: 0.7, blue: 1.0, alpha: 0.0),
                    CGColor(red: 0.25, green: 0.95, blue: 1.0, alpha: 0.38 * shimmerAlpha),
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
            ctx.restoreGState() // end lights
            ctx.restoreGState() // end background
            
            // -----------------------------------------------------------------
            // LAYER 4: Spider-Man Body & Chest Breathing Motion
            // "Spider-Man subtly moves as if breathing"
            // -----------------------------------------------------------------
            ctx.saveGState()
            
            // Pivot at feet crouch base on girder: (620, H - 940)
            let cgBodyPivot = CGPoint(x: bodyPivotOrig.x, y: H - bodyPivotOrig.y)
            ctx.translateBy(x: cgBodyPivot.x, y: cgBodyPivot.y + breathLift)
            ctx.scaleBy(x: breathScale, y: breathScale)
            ctx.translateBy(x: -cgBodyPivot.x, y: -cgBodyPivot.y)
            
            // Draw Spider-Man body
            ctx.draw(spideyImage, in: CGRect(x: 0, y: 0, width: W, height: H))
            
            // -----------------------------------------------------------------
            // LAYER 5: Spider-Man Head Natural Micro-Movements
            // "his head makes very small natural movements"
            // -----------------------------------------------------------------
            ctx.saveGState()
            let cgHeadPivot = CGPoint(x: headPivotOrig.x, y: H - headPivotOrig.y)
            ctx.translateBy(x: cgHeadPivot.x + headSwayX, y: cgHeadPivot.y + headSwayY)
            ctx.rotate(by: headTilt)
            ctx.translateBy(x: -cgHeadPivot.x, y: -cgHeadPivot.y)
            
            // Draw Head layer with subtle micro-tilt
            ctx.draw(headImage, in: CGRect(x: 0, y: 0, width: W, height: H))
            
            // -----------------------------------------------------------------
            // LAYER 6: Glowing Eyes Radiant Cyan-White Pulse
            // "glowing eyes gently pulse"
            // -----------------------------------------------------------------
            let cgLeftEye = CGPoint(x: leftEyeOrig.x, y: H - leftEyeOrig.y)
            let cgRightEye = CGPoint(x: rightEyeOrig.x, y: H - rightEyeOrig.y)
            
            // Eye bloom overlay
            ctx.saveGState()
            ctx.setBlendMode(.screen)
            ctx.setAlpha(0.55 * pulse)
            ctx.draw(eyeBloomImage, in: CGRect(x: 0, y: 0, width: W, height: H))
            ctx.restoreGState()
            
            // Multi-tier radiant eye flares for both eyes
            for eyeCenter in [cgLeftEye, cgRightEye] {
                ctx.saveGState()
                ctx.setBlendMode(.screen)
                
                // Tier 1: Soft Electric Cyan Corona (radius ~24)
                let auraColors = [
                    CGColor(red: 0.0, green: 0.85, blue: 1.0, alpha: 0.50 * pulse),
                    CGColor(red: 0.0, green: 0.55, blue: 0.95, alpha: 0.20 * pulse),
                    CGColor(red: 0.0, green: 0.2, blue: 0.6, alpha: 0.0)
                ] as CFArray
                if let auraGrad = CGGradient(colorsSpace: rgbColorSpace, colors: auraColors, locations: [0.0, 0.5, 1.0]) {
                    ctx.drawRadialGradient(
                        auraGrad,
                        startCenter: eyeCenter,
                        startRadius: 2.0,
                        endCenter: eyeCenter,
                        endRadius: 26.0 * pulse,
                        options: []
                    )
                }
                
                // Tier 2: Electric Cyan Mid-Core (radius ~14)
                let flareColors = [
                    CGColor(red: 0.6, green: 0.95, blue: 1.0, alpha: 0.85 * pulse),
                    CGColor(red: 0.0, green: 0.85, blue: 1.0, alpha: 0.50 * pulse),
                    CGColor(red: 0.0, green: 0.60, blue: 1.0, alpha: 0.0)
                ] as CFArray
                if let flareGrad = CGGradient(colorsSpace: rgbColorSpace, colors: flareColors, locations: [0.0, 0.5, 1.0]) {
                    ctx.drawRadialGradient(
                        flareGrad,
                        startCenter: eyeCenter,
                        startRadius: 1.0,
                        endCenter: eyeCenter,
                        endRadius: 14.0 * pulse,
                        options: []
                    )
                }
                
                // Tier 3: Intense Diamond White Core (radius ~7)
                let coreColors = [
                    CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.98),
                    CGColor(red: 0.85, green: 0.98, blue: 1.0, alpha: 0.85 * pulse),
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
                
                // Tier 4: Subtle Anamorphic Horizontal Flare Streak (CLIPPED strictly)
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
                    CGColor(red: 0.95, green: 1.0, blue: 1.0, alpha: 0.70 * pulse),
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
            
            ctx.restoreGState() // end head transform
            ctx.restoreGState() // end body transform
            
            // -----------------------------------------------------------------
            // LAYER 7: Metallic Reflections Slowly Change
            // "metallic reflections slowly change"
            // -----------------------------------------------------------------
            ctx.saveGState()
            ctx.setBlendMode(.screen)
            // Specular light sweep across foreground girder and trusses
            let sheenProgress = CGFloat(t)
            let sheenX = -W * 0.3 + sheenProgress * W * 1.6
            let sheenRect = CGRect(x: 0, y: 0, width: W * 0.65, height: H * 0.40)
            ctx.saveGState()
            ctx.clip(to: sheenRect)
            let sheenColors = [
                CGColor(red: 0.0, green: 0.4, blue: 0.8, alpha: 0.0),
                CGColor(red: 0.2, green: 0.8, blue: 1.0, alpha: 0.12 + 0.05 * sin(theta)),
                CGColor(red: 0.0, green: 0.4, blue: 0.8, alpha: 0.0)
            ] as CFArray
            if let sGrad = CGGradient(colorsSpace: rgbColorSpace, colors: sheenColors, locations: [0.0, 0.5, 1.0]) {
                ctx.drawLinearGradient(
                    sGrad,
                    start: CGPoint(x: sheenX - 180, y: 0),
                    end: CGPoint(x: sheenX + 180, y: H * 0.35),
                    options: []
                )
            }
            ctx.restoreGState()
            ctx.restoreGState() // end metallic sheen
            
            // -----------------------------------------------------------------
            // LAYER 8: Seamless 3D Floating Particle System
            // "tiny particles float through the scene"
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
                    // Small sharp cyan spark
                    let pColors = [
                        CGColor(red: 0.9, green: 1.0, blue: 1.0, alpha: alpha),
                        CGColor(red: 0.0, green: 0.85, blue: 1.0, alpha: alpha * 0.6),
                        CGColor(red: 0.0, green: 0.5, blue: 1.0, alpha: 0.0)
                    ] as CFArray
                    if let pGrad = CGGradient(colorsSpace: rgbColorSpace, colors: pColors, locations: [0.0, 0.4, 1.0]) {
                        ctx.drawRadialGradient(pGrad, startCenter: CGPoint(x: px, y: py), startRadius: 0, endCenter: CGPoint(x: px, y: py), endRadius: p.radius * 1.8, options: [])
                    }
                } else if p.colorType == 1 {
                    // Ice blue mote
                    let pColors = [
                        CGColor(red: 0.7, green: 0.9, blue: 1.0, alpha: alpha * 0.9),
                        CGColor(red: 0.1, green: 0.6, blue: 1.0, alpha: alpha * 0.4),
                        CGColor(red: 0.0, green: 0.3, blue: 0.8, alpha: 0.0)
                    ] as CFArray
                    if let pGrad = CGGradient(colorsSpace: rgbColorSpace, colors: pColors, locations: [0.0, 0.5, 1.0]) {
                        ctx.drawRadialGradient(pGrad, startCenter: CGPoint(x: px, y: py), startRadius: 0, endCenter: CGPoint(x: px, y: py), endRadius: p.radius * 1.5, options: [])
                    }
                } else {
                    // Soft translucent bokeh circle
                    let pColors = [
                        CGColor(red: 0.1, green: 0.7, blue: 1.0, alpha: alpha * 0.28),
                        CGColor(red: 0.0, green: 0.4, blue: 0.9, alpha: 0.10),
                        CGColor(red: 0.0, green: 0.1, blue: 0.4, alpha: 0.0)
                    ] as CFArray
                    if let pGrad = CGGradient(colorsSpace: rgbColorSpace, colors: pColors, locations: [0.0, 0.6, 1.0]) {
                        ctx.drawRadialGradient(pGrad, startCenter: CGPoint(x: px, y: py), startRadius: 0, endCenter: CGPoint(x: px, y: py), endRadius: p.radius * 2.2, options: [])
                    }
                }
            }
            ctx.restoreGState() // end particles
            
            // -----------------------------------------------------------------
            // LAYER 9: Desktop Icon Optimization (Clean Upper-Middle Area)
            // "Keep the upper-middle area relatively clean and dark so desktop icons remain visible"
            // -----------------------------------------------------------------
            ctx.saveGState()
            // Deep OLED black soft vignette in top area
            let topRect = CGRect(x: 0, y: H * 0.62, width: W, height: H * 0.38)
            ctx.clip(to: topRect)
            let topGradColors = [
                CGColor(red: 0.01, green: 0.02, blue: 0.04, alpha: 0.40),
                CGColor(red: 0.01, green: 0.02, blue: 0.04, alpha: 0.18),
                CGColor(red: 0.01, green: 0.02, blue: 0.04, alpha: 0.0)
            ] as CFArray
            if let topGrad = CGGradient(colorsSpace: rgbColorSpace, colors: topGradColors, locations: [0.0, 0.45, 1.0]) {
                ctx.drawLinearGradient(
                    topGrad,
                    start: CGPoint(x: 0, y: H),
                    end: CGPoint(x: 0, y: H * 0.62),
                    options: []
                )
            }
            ctx.restoreGState()
            
            CVPixelBufferUnlockBaseAddress(buffer, [])
            
            // Append frame to AVAssetWriter
            var spin = 0
            while !writerInput.isReadyForMoreMediaData && spin < 200 {
                Thread.sleep(forTimeInterval: 0.005)
                spin += 1
            }
            
            let presentationTime = CMTime(value: Int64(frameIndex), timescale: fps)
            adaptor.append(buffer, withPresentationTime: presentationTime)
            
            if frameIndex % 120 == 0 || frameIndex == totalFrames - 1 {
                let pct = Int(Double(frameIndex + 1) / Double(totalFrames) * 100)
                print("  Desktop 16:9 Rendering: \(pct)% (\(frameIndex + 1)/\(totalFrames) frames at 60 FPS)")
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
        print("SUCCESS: Rendered desktop 16:9 live wallpaper \(outputURL.lastPathComponent) (\(Double(fileSize) / (1024.0 * 1024.0)) MB)")
    }
}

// MARK: - Main Runner
let scratch = "/Users/arthpratapsingh/.gemini/antigravity-ide/brain/61492598-9741-4b24-8846-75de2b7fdad7/scratch"
let outputDir = URL(fileURLWithPath: "/Users/arthpratapsingh/Arth Live Wallpaper")
let desktopMP4 = outputDir.appendingPathComponent("SpiderMan_Cyber_Desktop_16x9.mp4")

do {
    let renderer = try SpiderManDesktopWallpaperRenderer(scratchDir: scratch)
    try renderer.render(to: desktopMP4)
} catch {
    print("Error rendering desktop wallpaper: \(error)")
    exit(1)
}
