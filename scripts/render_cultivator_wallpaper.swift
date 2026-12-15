import Foundation
import AVFoundation
import AppKit
import CoreGraphics
import CoreVideo

// MARK: - Floating Leaf Model
struct FloatingLeaf {
    let startX: CGFloat
    let startY: CGFloat
    let speedX: CGFloat
    let speedY: CGFloat
    let rotSpeed: CGFloat
    let rotOffset: CGFloat
    let scale: CGFloat
    let isGolden: Bool
    let ampY: CGFloat
    let freqY: CGFloat
    let flutterFreq: CGFloat
}

// MARK: - Floating Qi Particle Model
struct QiParticle {
    let startX: CGFloat
    let startY: CGFloat
    let driftSpeedY: CGFloat
    let driftFreqX: CGFloat
    let driftAmpX: CGFloat
    let phaseX: CGFloat
    let radius: CGFloat
    let baseAlpha: CGFloat
    let isGold: Bool // true: golden qi, false: azure cyan qi
}

// MARK: - Cultivator Wallpaper Renderer
class CultivatorWallpaperRenderer {
    let width = 1920
    let height = 1080
    let duration: Double = 12.0
    let fps: Int32 = 60
    
    let bgImage: CGImage
    let characterImage: CGImage
    let hairLeftImage: CGImage
    let hairRightImage: CGImage
    let eyelidStages: [CGImage] // 6 stages: 0 (open) to 5 (fully closed)
    let armorGlowImage: CGImage
    let leafBambooImage: CGImage
    let leafGoldenImage: CGImage
    
    // Hair roots below jawline (y = 530) to prevent any cheek/ear smudges
    let hairLeftRoot = CGPoint(x: 760.0, y: 530.0)
    let hairRightRoot = CGPoint(x: 1160.0, y: 530.0)
    
    var particles: [QiParticle] = []
    var bgLeaves: [FloatingLeaf] = []
    var fgSideLeaves: [FloatingLeaf] = []
    
    init(assetsDir: String) throws {
        func loadCGImage(_ name: String) throws -> CGImage {
            let path = "\(assetsDir)/\(name)"
            guard let nsImg = NSImage(contentsOfFile: path),
                  let cgImg = nsImg.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                throw NSError(domain: "ImageLoadError", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to load \(name)"])
            }
            return cgImg
        }
        
        self.bgImage = try loadCGImage("bg_plate_1920x1080.jpg")
        self.characterImage = try loadCGImage("cultivator_isolated.png")
        self.hairLeftImage = try loadCGImage("hair_strand_left.png")
        self.hairRightImage = try loadCGImage("hair_strand_right.png")
        
        var stages: [CGImage] = []
        for i in 0...5 {
            stages.append(try loadCGImage("eyelid_stage_\(i).png"))
        }
        self.eyelidStages = stages
        
        self.armorGlowImage = try loadCGImage("armor_specular_glow.png")
        self.leafBambooImage = try loadCGImage("leaf_bamboo.png")
        self.leafGoldenImage = try loadCGImage("leaf_golden.png")
        
        setupParticles()
        setupLeaves()
    }
    
    private func setupParticles() {
        var seed: UInt64 = 0x9E3779B97F4A7C15
        func rnd() -> CGFloat {
            seed = (seed &* 6364136223846793005 &+ 1442695040888963407)
            let val = Double((seed >> 32) & 0xFFFFFFFF) / Double(0xFFFFFFFF)
            return CGFloat(val)
        }
        
        // 95 ethereal qi particles floating gently upward through ambient space
        for _ in 0..<95 {
            let r = rnd()
            let isGold = r > 0.52
            let radius: CGFloat = isGold ? (2.0 + rnd() * 2.2) : (1.6 + rnd() * 2.0)
            let baseAlpha: CGFloat = isGold ? (0.30 + rnd() * 0.35) : (0.25 + rnd() * 0.32)
            let speed: CGFloat = 22.0 + rnd() * 40.0
            
            let p = QiParticle(
                startX: rnd() * CGFloat(width),
                startY: rnd() * CGFloat(height),
                driftSpeedY: speed,
                driftFreqX: CGFloat(Int(1.0 + rnd() * 3.0)), // Seamless harmonic
                driftAmpX: 10.0 + rnd() * 22.0,
                phaseX: rnd() * CGFloat.pi * 2.0,
                radius: radius,
                baseAlpha: baseAlpha,
                isGold: isGold
            )
            particles.append(p)
        }
    }
    
    private func setupLeaves() {
        var seed: UInt64 = 0x85A308D313198A2E
        func rnd() -> CGFloat {
            seed = (seed &* 6364136223846793005 &+ 1442695040888963407)
            let val = Double((seed >> 32) & 0xFFFFFFFF) / Double(0xFFFFFFFF)
            return CGFloat(val)
        }
        
        // 22 background leaves drifting across the mountain landscape behind the cultivator
        for _ in 0..<22 {
            let isGold = rnd() > 0.50
            let scale = 0.35 + rnd() * 0.35
            let l = FloatingLeaf(
                startX: rnd() * CGFloat(width),
                startY: rnd() * CGFloat(height),
                speedX: 45.0 + rnd() * 40.0,
                speedY: 18.0 + rnd() * 24.0,
                rotSpeed: (rnd() > 0.5 ? 1.0 : -1.0) * (CGFloat.pi * 2.0 * CGFloat(Int(1 + rnd() * 2))),
                rotOffset: rnd() * CGFloat.pi * 2.0,
                scale: scale,
                isGolden: isGold,
                ampY: 10.0 + rnd() * 18.0,
                freqY: CGFloat(Int(1 + rnd() * 2)),
                flutterFreq: CGFloat(Int(2 + rnd() * 3))
            )
            bgLeaves.append(l)
        }
        
        // 6 foreground edge leaves: strictly confined to outer left (< 420) and outer right (> 1500)
        for i in 0..<6 {
            let isGold = rnd() > 0.50
            let scale = 0.45 + rnd() * 0.35
            let isLeft = i < 3
            let startX: CGFloat = isLeft ? (rnd() * 380.0) : (1520.0 + rnd() * 380.0)
            let l = FloatingLeaf(
                startX: startX,
                startY: rnd() * CGFloat(height),
                speedX: 30.0 + rnd() * 35.0,
                speedY: 20.0 + rnd() * 25.0,
                rotSpeed: (rnd() > 0.5 ? 1.0 : -1.0) * (CGFloat.pi * 2.0 * CGFloat(Int(1 + rnd() * 2))),
                rotOffset: rnd() * CGFloat.pi * 2.0,
                scale: scale,
                isGolden: isGold,
                ampY: 12.0 + rnd() * 16.0,
                freqY: CGFloat(Int(1 + rnd() * 2)),
                flutterFreq: CGFloat(Int(2 + rnd() * 3))
            )
            fgSideLeaves.append(l)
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
                AVVideoAverageBitRateKey: 20_000_000,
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
        print("Rendering Cultivator Donghua 16:9 Live Wallpaper: \(totalFrames) frames @ \(width)x\(height)...")
        print("Features: 100% stationary rigid armor, natural anatomical blinks, background atmospheric leaves.")
        
        let rgbColorSpace = CGColorSpaceCreateDeviceRGB()
        let W = CGFloat(width)
        let H = CGFloat(height)
        
        for frameIndex in 0..<totalFrames {
            let t = Double(frameIndex) / Double(totalFrames)
            let theta = t * 2.0 * .pi
            
            // -----------------------------------------------------------------
            // 1. ANCIENT CHINESE FANTASY ENVIRONMENT PARALLAX
            // -----------------------------------------------------------------
            let bgParallaxX = CGFloat(3.0 * sin(theta))
            let bgParallaxY = CGFloat(1.2 * cos(theta))
            
            // -----------------------------------------------------------------
            // 2. NATURAL EYE BLINK TIMING (Anatomical downward sweep)
            // -----------------------------------------------------------------
            let blinkHalfDuration = 7
            func computeBlink(centerFrame: Int) -> CGFloat {
                let diff = abs(frameIndex - centerFrame)
                if diff > blinkHalfDuration { return 0.0 }
                let norm = Double(diff) / Double(blinkHalfDuration)
                return CGFloat(max(0.0, (1.0 + cos(norm * .pi)) / 2.0))
            }
            
            let blinkWeight = max(computeBlink(centerFrame: 210), computeBlink(centerFrame: 510))
            
            // -----------------------------------------------------------------
            // 3. LONG FLOWING BLACK HAIR WIND SWAY (Only free strands below jaw)
            // -----------------------------------------------------------------
            let hairSwayLeftX = CGFloat(2.2 * sin(theta * 2.0) + 0.8 * sin(theta * 4.0))
            let hairSwayLeftY = CGFloat(0.5 * cos(theta * 2.0))
            
            let hairSwayRightX = CGFloat(1.8 * sin(theta * 2.0 + 1.2) + 0.6 * cos(theta * 3.0))
            let hairSwayRightY = CGFloat(0.4 * cos(theta * 2.0 + 0.8))
            
            // Armor engravings catch gentle ambient lighting variation
            let armorSheenPulse = CGFloat(0.85 + 0.15 * sin(theta * 2.0))
            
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
            
            // -----------------------------------------------------------------
            // LAYER 1: Deep Ethereal Mountain Landscape Plate
            // -----------------------------------------------------------------
            ctx.saveGState()
            let bgRect = CGRect(x: -16 + bgParallaxX, y: -10 + bgParallaxY, width: W + 32, height: H + 20)
            ctx.draw(bgImage, in: bgRect)
            ctx.restoreGState()
            
            // -----------------------------------------------------------------
            // LAYER 2: Volumetric Mist & Clouds Rolling Between Peaks
            // -----------------------------------------------------------------
            ctx.saveGState()
            ctx.setBlendMode(.screen)
            
            let mist1Progress = (CGFloat(t) * 0.75).truncatingRemainder(dividingBy: 1.0)
            let mist1X = -250 + mist1Progress * (W + 500)
            let mistRect1 = CGRect(x: mist1X - 350, y: H * 0.38, width: 850, height: 320)
            ctx.saveGState()
            ctx.clip(to: mistRect1)
            let mistColors1 = [
                CGColor(red: 0.7, green: 0.85, blue: 1.0, alpha: 0.0),
                CGColor(red: 0.88, green: 0.94, blue: 1.0, alpha: 0.15 + 0.04 * sin(theta)),
                CGColor(red: 0.7, green: 0.85, blue: 1.0, alpha: 0.0)
            ] as CFArray
            if let mGrad1 = CGGradient(colorsSpace: rgbColorSpace, colors: mistColors1, locations: [0.0, 0.5, 1.0]) {
                ctx.drawRadialGradient(
                    mGrad1,
                    startCenter: CGPoint(x: mistRect1.midX, y: mistRect1.midY),
                    startRadius: 20,
                    endCenter: CGPoint(x: mistRect1.midX, y: mistRect1.midY),
                    endRadius: 380,
                    options: []
                )
            }
            ctx.restoreGState()
            
            let mist2Progress = (CGFloat(1.0 - t) * 0.60).truncatingRemainder(dividingBy: 1.0)
            let mist2X = -250 + mist2Progress * (W + 500)
            let mistRect2 = CGRect(x: mist2X - 400, y: H * 0.54, width: 920, height: 280)
            ctx.saveGState()
            ctx.clip(to: mistRect2)
            let mistColors2 = [
                CGColor(red: 0.8, green: 0.9, blue: 1.0, alpha: 0.0),
                CGColor(red: 0.92, green: 0.96, blue: 1.0, alpha: 0.13 + 0.03 * cos(theta)),
                CGColor(red: 0.8, green: 0.9, blue: 1.0, alpha: 0.0)
            ] as CFArray
            if let mGrad2 = CGGradient(colorsSpace: rgbColorSpace, colors: mistColors2, locations: [0.0, 0.5, 1.0]) {
                ctx.drawRadialGradient(
                    mGrad2,
                    startCenter: CGPoint(x: mistRect2.midX, y: mistRect2.midY),
                    startRadius: 20,
                    endCenter: CGPoint(x: mistRect2.midX, y: mistRect2.midY),
                    endRadius: 420,
                    options: []
                )
            }
            ctx.restoreGState()
            ctx.restoreGState() // end mist
            
            // -----------------------------------------------------------------
            // LAYER 2.5: BACKGROUND LEAVES (Tumbling through the mountain atmosphere)
            // Drawn BEHIND the cultivator: naturally occluded by the character!
            // -----------------------------------------------------------------
            ctx.saveGState()
            for leaf in bgLeaves {
                let totalDispX = leaf.speedX * CGFloat(duration)
                let totalDispY = leaf.speedY * CGFloat(duration)
                
                let lx = (leaf.startX + CGFloat(t) * totalDispX).truncatingRemainder(dividingBy: W + 220) - 110
                let lyRaw = (leaf.startY + CGFloat(t) * totalDispY + leaf.ampY * sin(leaf.freqY * CGFloat(theta)))
                    .truncatingRemainder(dividingBy: H + 120) - 60
                let ly = H - lyRaw
                
                let edgeFade = sin(CGFloat.pi * max(0.0, min(1.0, ly / H)))
                
                let leafAngle = leaf.rotOffset + CGFloat(t) * leaf.rotSpeed
                let leafImg = leaf.isGolden ? leafGoldenImage : leafBambooImage
                let lw = CGFloat(leafImg.width) * leaf.scale
                let flutter = 0.50 + 0.50 * abs(cos(CGFloat(theta) * leaf.flutterFreq))
                let lh = CGFloat(leafImg.height) * leaf.scale * flutter
                
                ctx.saveGState()
                ctx.setAlpha(edgeFade * 0.80)
                ctx.translateBy(x: lx, y: ly)
                ctx.rotate(by: leafAngle)
                ctx.draw(leafImg, in: CGRect(x: -lw * 0.5, y: -lh * 0.5, width: lw, height: lh))
                ctx.restoreGState()
            }
            ctx.restoreGState()
            
            // -----------------------------------------------------------------
            // LAYER 3: CULTIVATOR PORTRAIT — RIGID, COMPLETELY STATIONARY FANTASY ARMOR
            // -----------------------------------------------------------------
            // 100% Opaque, normal blend, rock-solid, ZERO movement, rigid & stationary
            ctx.saveGState()
            ctx.setBlendMode(.normal)
            ctx.setAlpha(1.0)
            ctx.draw(characterImage, in: CGRect(x: 0, y: 0, width: W, height: H))
            ctx.restoreGState()
            
            // -----------------------------------------------------------------
            // LAYER 4: METALLIC ARMOR ENGRAVINGS AMBIENT SPECULAR SHIMMER
            // -----------------------------------------------------------------
            ctx.saveGState()
            ctx.setBlendMode(.screen)
            ctx.setAlpha(0.28 * armorSheenPulse)
            ctx.draw(armorGlowImage, in: CGRect(x: 0, y: 0, width: W, height: H))
            ctx.restoreGState()
            
            // -----------------------------------------------------------------
            // LAYER 5: NATURAL ANATOMICAL EYE BLINKING
            // -----------------------------------------------------------------
            if blinkWeight > 0.05 {
                let stageIndex = min(5, max(1, Int(round(blinkWeight * 5.0))))
                ctx.saveGState()
                ctx.setBlendMode(.normal)
                ctx.setAlpha(1.0)
                ctx.draw(eyelidStages[stageIndex], in: CGRect(x: 0, y: 0, width: W, height: H))
                ctx.restoreGState()
            }
            
            // -----------------------------------------------------------------
            // LAYER 6: FLOWING BLACK HAIR STRANDS (Free strands below jawline ONLY)
            // -----------------------------------------------------------------
            // Left front hair strand: anchored below jawline at (760, 530)
            ctx.saveGState()
            ctx.setBlendMode(.normal)
            ctx.setAlpha(1.0)
            let cgHairLeftRoot = CGPoint(x: hairLeftRoot.x, y: H - hairLeftRoot.y)
            ctx.translateBy(x: cgHairLeftRoot.x, y: cgHairLeftRoot.y)
            ctx.rotate(by: hairSwayLeftX * 0.0020)
            ctx.translateBy(x: -cgHairLeftRoot.x + hairSwayLeftX, y: -cgHairLeftRoot.y + hairSwayLeftY)
            ctx.draw(hairLeftImage, in: CGRect(x: 0, y: 0, width: W, height: H))
            ctx.restoreGState()
            
            // Right front hair strand: anchored below jawline at (1160, 530)
            ctx.saveGState()
            ctx.setBlendMode(.normal)
            ctx.setAlpha(1.0)
            let cgHairRightRoot = CGPoint(x: hairRightRoot.x, y: H - hairRightRoot.y)
            ctx.translateBy(x: cgHairRightRoot.x, y: cgHairRightRoot.y)
            ctx.rotate(by: hairSwayRightX * 0.0018)
            ctx.translateBy(x: -cgHairRightRoot.x + hairSwayRightX, y: -cgHairRightRoot.y + hairSwayRightY)
            ctx.draw(hairRightImage, in: CGRect(x: 0, y: 0, width: W, height: H))
            ctx.restoreGState()
            
            // -----------------------------------------------------------------
            // LAYER 7: FOREGROUND SIDE LEAVES (Strictly on outer left and outer right)
            // Past bonsai pine branches and cliffs, never entering character area
            // -----------------------------------------------------------------
            ctx.saveGState()
            for leaf in fgSideLeaves {
                let totalDispX = leaf.speedX * CGFloat(duration)
                let totalDispY = leaf.speedY * CGFloat(duration)
                
                let lx = (leaf.startX + CGFloat(t) * totalDispX)
                let lyRaw = (leaf.startY + CGFloat(t) * totalDispY + leaf.ampY * sin(leaf.freqY * CGFloat(theta)))
                    .truncatingRemainder(dividingBy: H + 120) - 60
                let ly = H - lyRaw
                
                // Extra safety: only draw if strictly outside character width
                if lx >= 460.0 && lx <= 1460.0 {
                    continue
                }
                
                let edgeFade = sin(CGFloat.pi * max(0.0, min(1.0, ly / H)))
                
                let leafAngle = leaf.rotOffset + CGFloat(t) * leaf.rotSpeed
                let leafImg = leaf.isGolden ? leafGoldenImage : leafBambooImage
                let lw = CGFloat(leafImg.width) * leaf.scale
                let flutter = 0.50 + 0.50 * abs(cos(CGFloat(theta) * leaf.flutterFreq))
                let lh = CGFloat(leafImg.height) * leaf.scale * flutter
                
                ctx.saveGState()
                ctx.setAlpha(edgeFade * 0.85)
                ctx.translateBy(x: lx, y: ly)
                ctx.rotate(by: leafAngle)
                ctx.draw(leafImg, in: CGRect(x: -lw * 0.5, y: -lh * 0.5, width: lw, height: lh))
                ctx.restoreGState()
            }
            ctx.restoreGState()
            
            // -----------------------------------------------------------------
            // LAYER 8: ETHEREAL FLOATING QI PARTICLES (Azure & Gold Celestial Orbs)
            // -----------------------------------------------------------------
            ctx.saveGState()
            ctx.setBlendMode(.screen)
            
            for p in particles {
                let totalDisp = p.driftSpeedY * CGFloat(duration)
                let pyRaw = (p.startY + CGFloat(t) * totalDisp).truncatingRemainder(dividingBy: H + 80) - 40
                let py = pyRaw
                let px = p.startX + p.driftAmpX * sin(p.driftFreqX * CGFloat(theta) + p.phaseX)
                
                // Strict facial exclusion zone for particles: keeps face 100% clean and clear
                let dxFace = (px - 960.0) / 220.0
                let dyFace = (py - (H - 420.0)) / 260.0
                if (dxFace * dxFace + dyFace * dyFace) < 1.0 {
                    continue
                }
                
                var pAlpha = p.baseAlpha * (0.75 + 0.25 * sin(CGFloat(theta) * 2.0 + p.phaseX))
                let r = p.radius
                let pColors = p.isGold ? [
                    CGColor(red: 1.0, green: 0.92, blue: 0.60, alpha: pAlpha * 0.90),
                    CGColor(red: 0.95, green: 0.75, blue: 0.25, alpha: pAlpha * 0.40),
                    CGColor(red: 0.95, green: 0.75, blue: 0.25, alpha: 0.0)
                ] : [
                    CGColor(red: 0.75, green: 0.96, blue: 1.0, alpha: pAlpha * 0.90),
                    CGColor(red: 0.25, green: 0.75, blue: 0.95, alpha: pAlpha * 0.40),
                    CGColor(red: 0.15, green: 0.65, blue: 0.90, alpha: 0.0)
                ]
                
                if let pGrad = CGGradient(colorsSpace: rgbColorSpace, colors: pColors as CFArray, locations: [0.0, 0.4, 1.0]) {
                    ctx.drawRadialGradient(
                        pGrad,
                        startCenter: CGPoint(x: px, y: py),
                        startRadius: 0.2,
                        endCenter: CGPoint(x: px, y: py),
                        endRadius: r * 3.5,
                        options: []
                    )
                }
            }
            ctx.restoreGState() // end particles
            
            CVPixelBufferUnlockBaseAddress(buffer, [])
            
            let frameTime = CMTime(value: CMTimeValue(frameIndex), timescale: fps)
            while !writerInput.isReadyForMoreMediaData {
                usleep(1000)
            }
            adaptor.append(buffer, withPresentationTime: frameTime)
            
            if (frameIndex + 1) % 120 == 0 || frameIndex == totalFrames - 1 {
                let pct = Int((Double(frameIndex + 1) / Double(totalFrames)) * 100.0)
                print("Rendered [\(frameIndex + 1)/\(totalFrames)] frames (\(pct)%)...")
            }
        }
        
        writerInput.markAsFinished()
        let semaphore = DispatchSemaphore(value: 0)
        writer.finishWriting {
            semaphore.signal()
        }
        semaphore.wait()
        
        if let err = writer.error {
            throw err
        }
        print("Rendering completed successfully! Output: \(outputURL.path)")
    }
}

// MARK: - Main Execution
let assetsDir = "/Users/arthpratapsingh/Arth Live Wallpaper/assets/cultivator"
let outputURL = URL(fileURLWithPath: "/Users/arthpratapsingh/Arth Live Wallpaper/Cultivator_Donghua_Live_Wallpaper_1080p.mp4")

do {
    let renderer = try CultivatorWallpaperRenderer(assetsDir: assetsDir)
    try renderer.render(to: outputURL)
} catch {
    print("Fatal render error: \(error)")
    exit(1)
}
