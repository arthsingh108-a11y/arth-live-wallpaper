import Foundation
import AVFoundation
import AppKit
import CoreGraphics
import CoreVideo

// MARK: - Forest Dust Particle Model (Seamless 12.0s Loop)
struct ForestDustParticle {
    let baseX: CGFloat
    let baseY: CGFloat // in CoreGraphics coordinates (0 = bottom, 1664 = top)
    let ampX1: CGFloat
    let ampX2: CGFloat
    let ampY1: CGFloat
    let ampY2: CGFloat
    let phaseX1: CGFloat
    let phaseX2: CGFloat
    let phaseY1: CGFloat
    let phaseY2: CGFloat
    let harmonicX: CGFloat
    let harmonicY: CGFloat
    let radius: CGFloat
    let baseAlpha: CGFloat
    let pulseHarmonic: CGFloat
    let pulsePhase: CGFloat
}

// MARK: - Falling Pine Needle Model (Seamless 12.0s Loop)
struct FallingPineNeedle {
    let startX: CGFloat
    let ampX: CGFloat
    let phaseX: CGFloat
    let fallDistance: CGFloat // Total vertical distance
    let startY: CGFloat
    let length: CGFloat
    let width: CGFloat
    let rotSpeed: CGFloat
    let baseAngle: CGFloat
    let alpha: CGFloat
}

// MARK: - Botanical Species & Autumn Leaf Model (Seamless 12.0s Mathematical Loop)
enum BotanicalLeafSpecies: Int, CaseIterable {
    case maple = 0   // Palmate 5-lobed
    case oak = 1     // Rounded sinuate lobed
    case birch = 2   // Teardrop serrated
    case elm = 3     // Oval pointed
}

struct FallingAutumnLeaf {
    let species: BotanicalLeafSpecies
    let colorIndex: Int
    let startX: CGFloat
    let ampX1: CGFloat
    let ampX2: CGFloat
    let phaseX1: CGFloat
    let phaseX2: CGFloat
    let phaseProgress: Double        // Staggered cycle start (0.0 to 1.0)
    let fallSpeedHarmonic: Double    // 1.0 or 2.0 full traversals in 12.0s
    let scale: CGFloat
    let depth: CGFloat               // 0.35 (distant background) to 1.30 (foreground)
    let rotHarmonic: Double          // Integer rotation cycles
    let baseAngle: CGFloat
    let tumbleHarmonic: Double       // Integer 3D tumble cycles
    let baseTumble: CGFloat
    let baseAlpha: CGFloat
    let isForegroundBlur: Bool
}

// MARK: - Volumetric Light Ray Model
struct VolumetricRay {
    let targetGroundX: CGFloat
    let widthAtSun: CGFloat
    let widthAtGround: CGFloat
    let baseAlpha: CGFloat
    let pulseAmp: CGFloat
    let pulseHarmonic: CGFloat
    let pulsePhase: CGFloat
}

// MARK: - Main Live Wallpaper Renderer (MacBook Air M2: 2560 x 1664)
class RoyalEnfieldWallpaperRenderer {
    let width: Int = 2560
    let height: Int = 1664
    var W: CGFloat { CGFloat(width) }
    var H: CGFloat { CGFloat(height) }
    
    let duration: Double = 12.0
    let fps: Int32 = 30
    var totalFrames: Int { Int(duration * Double(fps)) } // 360 frames
    
    let bgCGImage: CGImage
    let canopyCGImage: CGImage
    
    var particles: [ForestDustParticle] = []
    var needles: [FallingPineNeedle] = []
    var lightRays: [VolumetricRay] = []
    var autumnLeaves: [FallingAutumnLeaf] = []
    
    static let leafPaths: [BotanicalLeafSpecies: CGPath] = {
        var map: [BotanicalLeafSpecies: CGPath] = [:]
        for species in BotanicalLeafSpecies.allCases {
            map[species] = createBotanicalPath(for: species)
        }
        return map
    }()
    
    static let leafPalette: [(fill: (r: CGFloat, g: CGFloat, b: CGFloat), vein: (r: CGFloat, g: CGFloat, b: CGFloat))] = [
        // 0. Golden Aspen / Yellow Birch
        ((0.96, 0.74, 0.16), (0.82, 0.58, 0.10)),
        // 1. Warm Amber Orange (Sugar Maple)
        ((0.93, 0.50, 0.12), (0.76, 0.35, 0.08)),
        // 2. Vibrant Scarlet Crimson (Red Maple)
        ((0.82, 0.24, 0.12), (0.62, 0.15, 0.08)),
        // 3. Deep Burnt Rust (Northern Red Oak)
        ((0.68, 0.28, 0.10), (0.50, 0.18, 0.06)),
        // 4. Earthy Chestnut Brown (Beech / Elm)
        ((0.54, 0.32, 0.14), (0.40, 0.22, 0.08)),
        // 5. Muted Olive / Forest Green
        ((0.44, 0.54, 0.20), (0.32, 0.40, 0.14))
    ]
    
    init(assetsDir: String) throws {
        func loadCGImage(_ name: String) throws -> CGImage {
            let path = "\(assetsDir)/\(name)"
            guard let nsImg = NSImage(contentsOfFile: path),
                  let cgImg = nsImg.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                throw NSError(domain: "ImageLoadError", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to load \(name)"])
            }
            return cgImg
        }
        
        self.bgCGImage = try loadCGImage("graded_macbook_2560x1664.jpg")
        self.canopyCGImage = try loadCGImage("canopy_layer_2560x1664.png")
        
        setupParticles()
        setupNeedles()
        setupLightRays()
        setupAutumnLeaves()
    }
    
    private func setupParticles() {
        var seed: UInt64 = 0x9876543210ABCDEF
        func rnd() -> CGFloat {
            seed = (seed &* 6364136223846793005 &+ 1442695040888963407)
            let val = Double((seed >> 32) & 0xFFFFFFFF) / Double(0xFFFFFFFF)
            return CGFloat(val)
        }
        
        // 60 floating golden dust motes in atmospheric sunbeams
        for _ in 0..<60 {
            let bx = rnd() * W
            let by = 350.0 + rnd() * (H - 450.0) // mid-to-upper forest
            let r = 1.3 + rnd() * 2.5
            let p = ForestDustParticle(
                baseX: bx,
                baseY: by,
                ampX1: 22.0 + rnd() * 45.0,
                ampX2: 8.0 + rnd() * 16.0,
                ampY1: 18.0 + rnd() * 32.0,
                ampY2: 6.0 + rnd() * 12.0,
                phaseX1: rnd() * .pi * 2,
                phaseX2: rnd() * .pi * 2,
                phaseY1: rnd() * .pi * 2,
                phaseY2: rnd() * .pi * 2,
                harmonicX: rnd() > 0.5 ? 1.0 : 2.0,
                harmonicY: rnd() > 0.5 ? 1.0 : 2.0,
                radius: r,
                baseAlpha: 0.18 + rnd() * 0.32,
                pulseHarmonic: rnd() > 0.6 ? 2.0 : 1.0,
                pulsePhase: rnd() * .pi * 2
            )
            particles.append(p)
        }
    }
    
    private func setupNeedles() {
        // Drifting pine needles falling across 12 seconds
        needles = [
            FallingPineNeedle(startX: 520, ampX: 28, phaseX: 0.5, fallDistance: 1750, startY: 1700, length: 18, width: 2.0, rotSpeed: 2.0, baseAngle: 0.8, alpha: 0.45),
            FallingPineNeedle(startX: 1100, ampX: 32, phaseX: 1.8, fallDistance: 1750, startY: 1700, length: 16, width: 1.8, rotSpeed: -1.0, baseAngle: 0.3, alpha: 0.40),
            FallingPineNeedle(startX: 1650, ampX: 30, phaseX: 3.2, fallDistance: 1750, startY: 1700, length: 20, width: 2.2, rotSpeed: 1.0, baseAngle: 1.2, alpha: 0.50),
            FallingPineNeedle(startX: 2150, ampX: 25, phaseX: 4.5, fallDistance: 1750, startY: 1700, length: 17, width: 1.9, rotSpeed: -2.0, baseAngle: 0.6, alpha: 0.35)
        ]
    }
    
    private func setupLightRays() {
        // Volumetric rays radiating from sun canopy (x=1680, y=1460) downwards across trees
        lightRays = [
            VolumetricRay(targetGroundX: 550, widthAtSun: 24, widthAtGround: 190, baseAlpha: 0.038, pulseAmp: 0.015, pulseHarmonic: 1.0, pulsePhase: 0.0),
            VolumetricRay(targetGroundX: 900, widthAtSun: 28, widthAtGround: 210, baseAlpha: 0.045, pulseAmp: 0.018, pulseHarmonic: 1.0, pulsePhase: 1.2),
            VolumetricRay(targetGroundX: 1250, widthAtSun: 32, widthAtGround: 230, baseAlpha: 0.050, pulseAmp: 0.020, pulseHarmonic: 2.0, pulsePhase: 2.4),
            VolumetricRay(targetGroundX: 1600, widthAtSun: 30, widthAtGround: 220, baseAlpha: 0.048, pulseAmp: 0.018, pulseHarmonic: 1.0, pulsePhase: 3.8),
            VolumetricRay(targetGroundX: 1950, widthAtSun: 26, widthAtGround: 200, baseAlpha: 0.042, pulseAmp: 0.016, pulseHarmonic: 2.0, pulsePhase: 5.0),
            VolumetricRay(targetGroundX: 2300, widthAtSun: 22, widthAtGround: 170, baseAlpha: 0.035, pulseAmp: 0.014, pulseHarmonic: 1.0, pulsePhase: 0.7)
        ]
    }
    
    static func createBotanicalPath(for species: BotanicalLeafSpecies) -> CGPath {
        let path = CGMutablePath()
        switch species {
        case .maple:
            path.move(to: CGPoint(x: 0, y: -16))
            path.addCurve(to: CGPoint(x: 10, y: -11), control1: CGPoint(x: 3, y: -15), control2: CGPoint(x: 7, y: -13))
            path.addLine(to: CGPoint(x: 15, y: -7))
            path.addLine(to: CGPoint(x: 12, y: -3))
            path.addLine(to: CGPoint(x: 16, y: 2))
            path.addLine(to: CGPoint(x: 8, y: 5))
            path.addLine(to: CGPoint(x: 0, y: 16))
            path.addLine(to: CGPoint(x: -8, y: 5))
            path.addLine(to: CGPoint(x: -16, y: 2))
            path.addLine(to: CGPoint(x: -12, y: -3))
            path.addLine(to: CGPoint(x: -15, y: -7))
            path.addLine(to: CGPoint(x: -10, y: -11))
            path.closeSubpath()
        case .oak:
            path.move(to: CGPoint(x: 0, y: -16))
            path.addQuadCurve(to: CGPoint(x: 8, y: -10), control: CGPoint(x: 5, y: -14))
            path.addQuadCurve(to: CGPoint(x: 6, y: -6), control: CGPoint(x: 9, y: -8))
            path.addQuadCurve(to: CGPoint(x: 11, y: 0), control: CGPoint(x: 12, y: -3))
            path.addQuadCurve(to: CGPoint(x: 7, y: 5), control: CGPoint(x: 11, y: 3))
            path.addQuadCurve(to: CGPoint(x: 0, y: 16), control: CGPoint(x: 8, y: 14))
            path.addQuadCurve(to: CGPoint(x: -7, y: 5), control: CGPoint(x: -8, y: 14))
            path.addQuadCurve(to: CGPoint(x: -11, y: 0), control: CGPoint(x: -11, y: 3))
            path.addQuadCurve(to: CGPoint(x: -6, y: -6), control: CGPoint(x: -12, y: -3))
            path.addQuadCurve(to: CGPoint(x: -8, y: -10), control: CGPoint(x: -9, y: -8))
            path.closeSubpath()
        case .birch:
            path.move(to: CGPoint(x: 0, y: -15))
            path.addCurve(to: CGPoint(x: 10, y: -6), control1: CGPoint(x: 4, y: -14), control2: CGPoint(x: 9, y: -10))
            path.addCurve(to: CGPoint(x: 0, y: 16), control1: CGPoint(x: 11, y: 0), control2: CGPoint(x: 5, y: 10))
            path.addCurve(to: CGPoint(x: -10, y: -6), control1: CGPoint(x: -5, y: 10), control2: CGPoint(x: -11, y: 0))
            path.addCurve(to: CGPoint(x: 0, y: -15), control1: CGPoint(x: -9, y: -10), control2: CGPoint(x: -4, y: -14))
            path.closeSubpath()
        case .elm:
            path.move(to: CGPoint(x: 0, y: -16))
            path.addCurve(to: CGPoint(x: 8, y: 0), control1: CGPoint(x: 7, y: -12), control2: CGPoint(x: 9, y: -6))
            path.addCurve(to: CGPoint(x: 0, y: 16), control1: CGPoint(x: 7, y: 6), control2: CGPoint(x: 3, y: 12))
            path.addCurve(to: CGPoint(x: -8, y: 0), control1: CGPoint(x: -3, y: 12), control2: CGPoint(x: -7, y: 6))
            path.addCurve(to: CGPoint(x: 0, y: -16), control1: CGPoint(x: -9, y: -6), control2: CGPoint(x: -7, y: -12))
            path.closeSubpath()
        }
        return path
    }
    
    private func setupAutumnLeaves() {
        // 28 Falling Autumn Leaves distributed throughout the forest scene
        // Golden Yellow, Warm Amber, Scarlet, Burnt Rust, Chestnut Brown, Olive Green
        // Staggered phaseProgress guarantees leaves are continuously present at all elevations
        autumnLeaves = [
            // Left Pine Corridor (X: 80 - 750)
            FallingAutumnLeaf(species: .maple, colorIndex: 1, startX: 180, ampX1: 35, ampX2: 12, phaseX1: 0.2, phaseX2: 1.5, phaseProgress: 0.05, fallSpeedHarmonic: 1.0, scale: 0.95, depth: 0.9, rotHarmonic: 1.0, baseAngle: 0.5, tumbleHarmonic: 2.0, baseTumble: 0.3, baseAlpha: 0.92, isForegroundBlur: false),
            FallingAutumnLeaf(species: .oak, colorIndex: 3, startX: 320, ampX1: 28, ampX2: 10, phaseX1: 1.8, phaseX2: 3.1, phaseProgress: 0.38, fallSpeedHarmonic: 1.0, scale: 0.85, depth: 0.8, rotHarmonic: -1.0, baseAngle: 1.2, tumbleHarmonic: 3.0, baseTumble: 1.8, baseAlpha: 0.88, isForegroundBlur: false),
            FallingAutumnLeaf(species: .birch, colorIndex: 0, startX: 120, ampX1: 42, ampX2: 15, phaseX1: 3.4, phaseX2: 0.8, phaseProgress: 0.72, fallSpeedHarmonic: 2.0, scale: 1.25, depth: 1.2, rotHarmonic: 2.0, baseAngle: 2.1, tumbleHarmonic: 4.0, baseTumble: 0.7, baseAlpha: 0.85, isForegroundBlur: true),
            FallingAutumnLeaf(species: .elm, colorIndex: 4, startX: 450, ampX1: 22, ampX2: 8, phaseX1: 4.9, phaseX2: 2.2, phaseProgress: 0.21, fallSpeedHarmonic: 1.0, scale: 0.65, depth: 0.5, rotHarmonic: 1.0, baseAngle: 0.8, tumbleHarmonic: 2.0, baseTumble: 2.5, baseAlpha: 0.70, isForegroundBlur: false),
            FallingAutumnLeaf(species: .maple, colorIndex: 2, startX: 250, ampX1: 38, ampX2: 14, phaseX1: 2.5, phaseX2: 4.0, phaseProgress: 0.54, fallSpeedHarmonic: 1.0, scale: 0.90, depth: 0.85, rotHarmonic: -2.0, baseAngle: 1.7, tumbleHarmonic: 3.0, baseTumble: 1.1, baseAlpha: 0.90, isForegroundBlur: false),
            FallingAutumnLeaf(species: .birch, colorIndex: 0, startX: 620, ampX1: 30, ampX2: 11, phaseX1: 0.9, phaseX2: 2.8, phaseProgress: 0.88, fallSpeedHarmonic: 1.0, scale: 0.75, depth: 0.7, rotHarmonic: 1.0, baseAngle: 2.9, tumbleHarmonic: 2.0, baseTumble: 0.5, baseAlpha: 0.82, isForegroundBlur: false),
            FallingAutumnLeaf(species: .oak, colorIndex: 5, startX: 520, ampX1: 26, ampX2: 9, phaseX1: 5.2, phaseX2: 1.1, phaseProgress: 0.16, fallSpeedHarmonic: 1.0, scale: 0.70, depth: 0.6, rotHarmonic: -1.0, baseAngle: 0.4, tumbleHarmonic: 2.0, baseTumble: 3.0, baseAlpha: 0.75, isForegroundBlur: false),
            FallingAutumnLeaf(species: .elm, colorIndex: 0, startX: 700, ampX1: 34, ampX2: 12, phaseX1: 3.1, phaseX2: 5.0, phaseProgress: 0.63, fallSpeedHarmonic: 2.0, scale: 1.15, depth: 1.15, rotHarmonic: 2.0, baseAngle: 1.5, tumbleHarmonic: 3.0, baseTumble: 1.4, baseAlpha: 0.88, isForegroundBlur: true),

            // High Canopy & Background behind Motorcycle (X: 780 - 1100, depth < 0.65 or high start)
            FallingAutumnLeaf(species: .birch, colorIndex: 0, startX: 840, ampX1: 20, ampX2: 7, phaseX1: 1.2, phaseX2: 3.7, phaseProgress: 0.10, fallSpeedHarmonic: 1.0, scale: 0.55, depth: 0.45, rotHarmonic: 1.0, baseAngle: 0.9, tumbleHarmonic: 2.0, baseTumble: 0.8, baseAlpha: 0.65, isForegroundBlur: false),
            FallingAutumnLeaf(species: .maple, colorIndex: 1, startX: 1040, ampX1: 24, ampX2: 8, phaseX1: 4.1, phaseX2: 1.9, phaseProgress: 0.45, fallSpeedHarmonic: 1.0, scale: 0.60, depth: 0.50, rotHarmonic: -1.0, baseAngle: 2.3, tumbleHarmonic: 3.0, baseTumble: 2.1, baseAlpha: 0.70, isForegroundBlur: false),
            FallingAutumnLeaf(species: .oak, colorIndex: 3, startX: 790, ampX1: 25, ampX2: 9, phaseX1: 2.8, phaseX2: 0.4, phaseProgress: 0.82, fallSpeedHarmonic: 1.0, scale: 0.62, depth: 0.52, rotHarmonic: 1.0, baseAngle: 1.1, tumbleHarmonic: 2.0, baseTumble: 1.6, baseAlpha: 0.68, isForegroundBlur: false),

            // Center-Right Sunlit Road & Pine Trees (X: 1150 - 1850)
            FallingAutumnLeaf(species: .maple, colorIndex: 0, startX: 1200, ampX1: 40, ampX2: 15, phaseX1: 0.6, phaseX2: 2.4, phaseProgress: 0.12, fallSpeedHarmonic: 1.0, scale: 1.05, depth: 1.0, rotHarmonic: 1.0, baseAngle: 0.7, tumbleHarmonic: 3.0, baseTumble: 0.4, baseAlpha: 0.95, isForegroundBlur: false),
            FallingAutumnLeaf(species: .oak, colorIndex: 1, startX: 1350, ampX1: 32, ampX2: 11, phaseX1: 3.7, phaseX2: 5.1, phaseProgress: 0.42, fallSpeedHarmonic: 1.0, scale: 0.90, depth: 0.85, rotHarmonic: -1.0, baseAngle: 1.8, tumbleHarmonic: 2.0, baseTumble: 2.8, baseAlpha: 0.90, isForegroundBlur: false),
            FallingAutumnLeaf(species: .birch, colorIndex: 0, startX: 1480, ampX1: 45, ampX2: 16, phaseX1: 1.9, phaseX2: 3.8, phaseProgress: 0.78, fallSpeedHarmonic: 2.0, scale: 1.30, depth: 1.25, rotHarmonic: 2.0, baseAngle: 2.5, tumbleHarmonic: 4.0, baseTumble: 1.0, baseAlpha: 0.82, isForegroundBlur: true),
            FallingAutumnLeaf(species: .elm, colorIndex: 2, startX: 1280, ampX1: 28, ampX2: 10, phaseX1: 5.0, phaseX2: 1.7, phaseProgress: 0.28, fallSpeedHarmonic: 1.0, scale: 0.80, depth: 0.75, rotHarmonic: 1.0, baseAngle: 0.3, tumbleHarmonic: 3.0, baseTumble: 0.9, baseAlpha: 0.88, isForegroundBlur: false),
            FallingAutumnLeaf(species: .maple, colorIndex: 1, startX: 1600, ampX1: 36, ampX2: 13, phaseX1: 2.2, phaseX2: 4.5, phaseProgress: 0.60, fallSpeedHarmonic: 1.0, scale: 1.00, depth: 0.95, rotHarmonic: -2.0, baseAngle: 2.0, tumbleHarmonic: 2.0, baseTumble: 2.2, baseAlpha: 0.94, isForegroundBlur: false),
            FallingAutumnLeaf(species: .oak, colorIndex: 4, startX: 1720, ampX1: 24, ampX2: 8, phaseX1: 0.4, phaseX2: 2.9, phaseProgress: 0.92, fallSpeedHarmonic: 1.0, scale: 0.68, depth: 0.58, rotHarmonic: 1.0, baseAngle: 1.4, tumbleHarmonic: 2.0, baseTumble: 1.7, baseAlpha: 0.72, isForegroundBlur: false),
            FallingAutumnLeaf(species: .birch, colorIndex: 0, startX: 1820, ampX1: 38, ampX2: 14, phaseX1: 4.3, phaseX2: 0.7, phaseProgress: 0.25, fallSpeedHarmonic: 1.0, scale: 0.88, depth: 0.82, rotHarmonic: -1.0, baseAngle: 2.8, tumbleHarmonic: 3.0, baseTumble: 0.6, baseAlpha: 0.89, isForegroundBlur: false),
            FallingAutumnLeaf(species: .elm, colorIndex: 5, startX: 1420, ampX1: 30, ampX2: 11, phaseX1: 3.0, phaseX2: 5.3, phaseProgress: 0.70, fallSpeedHarmonic: 1.0, scale: 0.72, depth: 0.65, rotHarmonic: 1.0, baseAngle: 0.6, tumbleHarmonic: 2.0, baseTumble: 3.1, baseAlpha: 0.78, isForegroundBlur: false),

            // Right Distant Pines & Sunlit Slope (X: 1900 - 2500)
            FallingAutumnLeaf(species: .maple, colorIndex: 1, startX: 1960, ampX1: 34, ampX2: 12, phaseX1: 1.1, phaseX2: 3.3, phaseProgress: 0.08, fallSpeedHarmonic: 1.0, scale: 0.92, depth: 0.88, rotHarmonic: 1.0, baseAngle: 1.0, tumbleHarmonic: 2.0, baseTumble: 1.3, baseAlpha: 0.91, isForegroundBlur: false),
            FallingAutumnLeaf(species: .oak, colorIndex: 3, startX: 2100, ampX1: 29, ampX2: 10, phaseX1: 4.7, phaseX2: 1.4, phaseProgress: 0.48, fallSpeedHarmonic: 1.0, scale: 0.82, depth: 0.78, rotHarmonic: -1.0, baseAngle: 2.2, tumbleHarmonic: 3.0, baseTumble: 2.7, baseAlpha: 0.86, isForegroundBlur: false),
            FallingAutumnLeaf(species: .birch, colorIndex: 0, startX: 2280, ampX1: 44, ampX2: 15, phaseX1: 2.7, phaseX2: 4.8, phaseProgress: 0.85, fallSpeedHarmonic: 2.0, scale: 1.22, depth: 1.20, rotHarmonic: 2.0, baseAngle: 0.4, tumbleHarmonic: 4.0, baseTumble: 0.9, baseAlpha: 0.84, isForegroundBlur: true),
            FallingAutumnLeaf(species: .elm, colorIndex: 0, startX: 2020, ampX1: 26, ampX2: 9, phaseX1: 0.8, phaseX2: 2.6, phaseProgress: 0.33, fallSpeedHarmonic: 1.0, scale: 0.74, depth: 0.70, rotHarmonic: 1.0, baseAngle: 1.6, tumbleHarmonic: 2.0, baseTumble: 1.8, baseAlpha: 0.80, isForegroundBlur: false),
            FallingAutumnLeaf(species: .maple, colorIndex: 2, startX: 2200, ampX1: 36, ampX2: 13, phaseX1: 5.4, phaseX2: 1.8, phaseProgress: 0.66, fallSpeedHarmonic: 1.0, scale: 0.96, depth: 0.92, rotHarmonic: -2.0, baseAngle: 2.7, tumbleHarmonic: 3.0, baseTumble: 0.2, baseAlpha: 0.93, isForegroundBlur: false),
            FallingAutumnLeaf(species: .oak, colorIndex: 1, startX: 2380, ampX1: 25, ampX2: 8, phaseX1: 3.5, phaseX2: 5.6, phaseProgress: 0.97, fallSpeedHarmonic: 1.0, scale: 0.66, depth: 0.55, rotHarmonic: 1.0, baseAngle: 0.8, tumbleHarmonic: 2.0, baseTumble: 2.4, baseAlpha: 0.72, isForegroundBlur: false),
            FallingAutumnLeaf(species: .birch, colorIndex: 0, startX: 2460, ampX1: 32, ampX2: 11, phaseX1: 1.6, phaseX2: 3.9, phaseProgress: 0.30, fallSpeedHarmonic: 1.0, scale: 0.86, depth: 0.80, rotHarmonic: -1.0, baseAngle: 1.9, tumbleHarmonic: 2.0, baseTumble: 1.5, baseAlpha: 0.88, isForegroundBlur: false),
            FallingAutumnLeaf(species: .elm, colorIndex: 4, startX: 2150, ampX1: 27, ampX2: 9, phaseX1: 4.2, phaseX2: 0.5, phaseProgress: 0.75, fallSpeedHarmonic: 1.0, scale: 0.70, depth: 0.62, rotHarmonic: 1.0, baseAngle: 2.6, tumbleHarmonic: 3.0, baseTumble: 3.2, baseAlpha: 0.76, isForegroundBlur: false),
            FallingAutumnLeaf(species: .maple, colorIndex: 0, startX: 2500, ampX1: 30, ampX2: 10, phaseX1: 2.1, phaseX2: 4.3, phaseProgress: 0.18, fallSpeedHarmonic: 1.0, scale: 0.80, depth: 0.75, rotHarmonic: 1.0, baseAngle: 0.2, tumbleHarmonic: 2.0, baseTumble: 0.7, baseAlpha: 0.85, isForegroundBlur: false)
        ]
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
                AVVideoAverageBitRateKey: 14_000_000,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoExpectedSourceFrameRateKey: fps,
                AVVideoMaxKeyFrameIntervalKey: fps * 2
            ]
        ]
        
        let writerInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        writerInput.expectsMediaDataInRealTime = false
        
        let sourcePixelBufferAttributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32ARGB),
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ]
        
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: writerInput,
            sourcePixelBufferAttributes: sourcePixelBufferAttributes
        )
        
        guard writer.canAdd(writerInput) else {
            throw NSError(domain: "AVAssetWriter", code: 1, userInfo: nil)
        }
        writer.add(writerInput)
        
        guard writer.startWriting() else {
            throw writer.error ?? NSError(domain: "AVAssetWriter", code: 2, userInfo: nil)
        }
        writer.startSession(atSourceTime: .zero)
        
        guard let pool = adaptor.pixelBufferPool else {
            throw NSError(domain: "AVAssetWriter", code: 3, userInfo: nil)
        }
        
        let rgbColorSpace = CGColorSpaceCreateDeviceRGB()
        let omega = 2.0 * Double.pi / duration
        
        print("Rendering \(totalFrames) frames (\(duration)s @ \(fps) FPS, \(width)x\(height)) -> \(outputURL.lastPathComponent)...")
        
        for frameIndex in 0..<totalFrames {
            let t = Double(frameIndex) / Double(fps)
            let progress = t / duration // 0.0 to 1.0
            
            var pixelBuffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixelBuffer)
            guard let buffer = pixelBuffer else {
                throw NSError(domain: "PixelBufferError", code: 4, userInfo: nil)
            }
            
            CVPixelBufferLockBaseAddress(buffer, [])
            guard let pxData = CVPixelBufferGetBaseAddress(buffer) else {
                fatalError("Failed to get pixel buffer address")
            }
            let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
            
            // CoreGraphics Context in standard bottom-left coordinates (0 = ground, 1664 = canopy)
            // Format: 32ARGB with noneSkipFirst (strictly preserves native R, G, B channels)
            guard let ctx = CGContext(
                data: pxData,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: rgbColorSpace,
                bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
            ) else {
                fatalError("Failed to create frame CGContext")
            }
            
            // -----------------------------------------------------------------
            // STEP 1: DRAW BASE BACKGROUND (Ground, Rider, Motorcycle 100% Rock-Solid)
            // -----------------------------------------------------------------
            ctx.draw(bgCGImage, in: CGRect(x: 0, y: 0, width: W, height: H))
            
            // -----------------------------------------------------------------
            // STEP 2: GENTLE CANOPY BRANCH BREEZE SWAY (Upper Pine Needles Only)
            // -----------------------------------------------------------------
            let branchSwayX = CGFloat(3.8 * sin(omega * t) + 1.2 * sin(2.0 * omega * t + 1.2))
            let branchSwayY = CGFloat(1.0 * cos(omega * t))
            ctx.draw(canopyCGImage, in: CGRect(x: branchSwayX, y: branchSwayY, width: W, height: H))
            
            // -----------------------------------------------------------------
            // STEP 3: VOLUMETRIC GOD RAYS (Warm Golden Sunlight Through Pine Trunks)
            // -----------------------------------------------------------------
            let sunX = CGFloat(1680.0 + 30.0 * sin(omega * t))
            let sunY = CGFloat(1460.0 + 10.0 * cos(omega * t))
            
            ctx.saveGState()
            ctx.setBlendMode(.screen)
            
            for ray in lightRays {
                let currentPulse = CGFloat(ray.baseAlpha + ray.pulseAmp * CGFloat(sin(omega * t * Double(ray.pulseHarmonic) + Double(ray.pulsePhase))))
                let groundTarget = CGPoint(x: ray.targetGroundX, y: 180)
                
                let vx = groundTarget.x - sunX
                let vy = groundTarget.y - sunY
                let len = hypot(vx, vy)
                let dirX = vx / len
                let dirY = vy / len
                let normX = -dirY
                let normY = dirX
                
                let p1 = CGPoint(x: sunX - normX * (ray.widthAtSun * 0.5), y: sunY - normY * (ray.widthAtSun * 0.5))
                let p2 = CGPoint(x: sunX + normX * (ray.widthAtSun * 0.5), y: sunY + normY * (ray.widthAtSun * 0.5))
                let p3 = CGPoint(x: groundTarget.x + normX * (ray.widthAtGround * 0.5), y: groundTarget.y + normY * (ray.widthAtGround * 0.5))
                let p4 = CGPoint(x: groundTarget.x - normX * (ray.widthAtGround * 0.5), y: groundTarget.y - normY * (ray.widthAtGround * 0.5))
                
                let path = CGMutablePath()
                path.move(to: p1)
                path.addLine(to: p2)
                path.addLine(to: p3)
                path.addLine(to: p4)
                path.closeSubpath()
                
                ctx.saveGState()
                ctx.addPath(path)
                ctx.clip()
                
                let rayColors = [
                    CGColor(red: 1.00, green: 0.94, blue: 0.80, alpha: currentPulse * 1.1),
                    CGColor(red: 1.00, green: 0.90, blue: 0.72, alpha: currentPulse * 0.6),
                    CGColor(red: 0.98, green: 0.85, blue: 0.60, alpha: 0.0)
                ] as CFArray
                if let rayGrad = CGGradient(colorsSpace: rgbColorSpace, colors: rayColors, locations: [0.0, 0.45, 1.0]) {
                    ctx.drawLinearGradient(rayGrad, start: CGPoint(x: sunX, y: sunY), end: groundTarget, options: [])
                }
                ctx.restoreGState()
            }
            ctx.restoreGState() // end rays
            
            // -----------------------------------------------------------------
            // STEP 4: SOFT SUNLIGHT BLOOM IN CANOPY (Breathing Golden Hour Glow)
            // -----------------------------------------------------------------
            ctx.saveGState()
            ctx.setBlendMode(.screen)
            let bloomAlpha = CGFloat(0.12 + 0.04 * sin(omega * t))
            let bloomRadius = CGFloat(420.0 + 35.0 * sin(omega * t))
            let bloomColors = [
                CGColor(red: 1.00, green: 0.96, blue: 0.86, alpha: bloomAlpha),
                CGColor(red: 1.00, green: 0.90, blue: 0.72, alpha: bloomAlpha * 0.5),
                CGColor(red: 0.98, green: 0.84, blue: 0.58, alpha: 0.0)
            ] as CFArray
            if let bloomGrad = CGGradient(colorsSpace: rgbColorSpace, colors: bloomColors, locations: [0.0, 0.35, 1.0]) {
                ctx.drawRadialGradient(bloomGrad, startCenter: CGPoint(x: sunX, y: sunY), startRadius: 0, endCenter: CGPoint(x: sunX, y: sunY), endRadius: bloomRadius, options: [])
            }
            ctx.restoreGState()
            
            // -----------------------------------------------------------------
            // STEP 5: FLOATING FOREST PARTICLES (Golden Sunlit Dust Motes)
            // -----------------------------------------------------------------
            ctx.saveGState()
            ctx.setBlendMode(.screen)
            for p in particles {
                let px = p.baseX + p.ampX1 * CGFloat(sin(omega * t * Double(p.harmonicX) + Double(p.phaseX1))) + p.ampX2 * CGFloat(sin(2.0 * omega * t + Double(p.phaseX2)))
                let py = p.baseY + p.ampY1 * CGFloat(cos(omega * t * Double(p.harmonicY) + Double(p.phaseY1))) + p.ampY2 * CGFloat(sin(2.0 * omega * t + Double(p.phaseY2)))
                
                let distToSun = hypot(px - sunX, py - sunY)
                let sunBoost = max(0.0, 1.0 - distToSun / 1000.0) * 0.35
                let pAlpha = (p.baseAlpha + CGFloat(0.08 * sin(omega * t * Double(p.pulseHarmonic) + Double(p.pulsePhase))) + sunBoost)
                
                let pColors = [
                    CGColor(red: 1.00, green: 0.95, blue: 0.80, alpha: min(1.0, pAlpha)),
                    CGColor(red: 1.00, green: 0.88, blue: 0.60, alpha: min(1.0, pAlpha * 0.45)),
                    CGColor(red: 0.95, green: 0.80, blue: 0.45, alpha: 0.0)
                ] as CFArray
                if let pGrad = CGGradient(colorsSpace: rgbColorSpace, colors: pColors, locations: [0.0, 0.45, 1.0]) {
                    ctx.drawRadialGradient(pGrad, startCenter: CGPoint(x: px, y: py), startRadius: 0, endCenter: CGPoint(x: px, y: py), endRadius: p.radius * 2.5, options: [])
                }
            }
            ctx.restoreGState()
            
            // -----------------------------------------------------------------
            // STEP 6: DRIFTING PINE NEEDLES (Seamless Periodic Drift & Flutter)
            // -----------------------------------------------------------------
            ctx.saveGState()
            for needle in needles {
                let nx = needle.startX + needle.ampX * CGFloat(sin(omega * t + Double(needle.phaseX)))
                let relY = CGFloat(fmod(Double(needle.fallDistance) * progress, Double(needle.fallDistance)))
                let ny = needle.startY - relY
                let angle = needle.baseAngle + CGFloat(omega * t * Double(needle.rotSpeed))
                
                // Edge fading for 100% seamless transition
                let fade = min(relY / 90.0, (needle.fallDistance - relY) / 90.0, 1.0)
                let currentAlpha = needle.alpha * max(0.0, fade)
                
                if currentAlpha > 0.01 {
                    ctx.saveGState()
                    ctx.translateBy(x: nx, y: ny)
                    ctx.rotate(by: angle)
                    
                    ctx.setFillColor(CGColor(red: 0.42, green: 0.32, blue: 0.18, alpha: currentAlpha))
                    let needleRect = CGRect(x: -needle.width * 0.5, y: -needle.length * 0.5, width: needle.width, height: needle.length)
                    ctx.fillEllipse(in: needleRect)
                    ctx.restoreGState()
                }
            }
            ctx.restoreGState()
            
            // -----------------------------------------------------------------
            // STEP 6B: REALISTIC FALLING AUTUMN LEAVES (Depth Tiers, 3D Tumble, Sunlight Catch)
            // -----------------------------------------------------------------
            ctx.saveGState()
            let sortedLeaves = autumnLeaves.sorted { $0.depth < $1.depth }
            
            for leaf in sortedLeaves {
                let relProgress = fmod(progress * leaf.fallSpeedHarmonic + leaf.phaseProgress, 1.0)
                let startY: CGFloat = 1750.0
                let fallRange: CGFloat = 1850.0
                let ny = startY - CGFloat(relProgress) * fallRange
                let nx = leaf.startX + leaf.ampX1 * CGFloat(sin(omega * t + Double(leaf.phaseX1))) + leaf.ampX2 * CGFloat(sin(2.0 * omega * t + Double(leaf.phaseX2)))
                
                // Helmet & Visor Clearance Aerodynamics
                let helmetDist = hypot(nx - 980.0, ny - 800.0)
                var drawX = nx
                if helmetDist < 140.0 {
                    let push = (140.0 - helmetDist) * (nx < 980.0 ? -1.0 : 1.0)
                    drawX += push * 0.9
                }
                
                // Edge fading for seamless top and bottom boundary crossing
                let fadeTop = min(1.0, max(0.0, (1750.0 - ny) / 100.0))
                let fadeBottom = min(1.0, max(0.0, (ny - (-100.0)) / 100.0))
                let currentAlpha = leaf.baseAlpha * (fadeTop * fadeBottom)
                
                guard currentAlpha > 0.01 else { continue }
                
                ctx.saveGState()
                ctx.translateBy(x: drawX, y: ny)
                
                // 1. In-plane yaw rotation (exact integer harmonic)
                let yawAngle = leaf.baseAngle + CGFloat(omega * t * Double(leaf.rotHarmonic))
                ctx.rotate(by: yawAngle)
                
                // 2. 3D Tumbling Perspective: scale X by cos(tumbleAngle)
                let tumbleAngle = leaf.baseTumble + CGFloat(omega * t * Double(leaf.tumbleHarmonic))
                let tumbleFactor = cos(tumbleAngle)
                let scaleX = leaf.scale * tumbleFactor
                let scaleY = leaf.scale * (0.88 + 0.12 * abs(sin(tumbleAngle)))
                ctx.scaleBy(x: scaleX, y: scaleY)
                
                // 3. Shading & Forest Sunlight Reflection
                let lightCatch = max(0.0, sin(tumbleAngle)) * 0.18
                let palette = Self.leafPalette[leaf.colorIndex]
                let r = min(1.0, palette.fill.r + lightCatch)
                let g = min(1.0, palette.fill.g + lightCatch * 0.9)
                let b = min(1.0, palette.fill.b + lightCatch * 0.4)
                let finalAlpha = currentAlpha * (0.75 + 0.25 * abs(tumbleFactor))
                
                // 4. Soft Lens Blur for Close Foreground Bokeh Leaves
                if leaf.isForegroundBlur {
                    ctx.setShadow(offset: .zero, blur: 5.5, color: CGColor(red: r, green: g, blue: b, alpha: finalAlpha * 0.6))
                }
                
                // 5. Draw Botanical Leaf
                if let path = Self.leafPaths[leaf.species] {
                    ctx.saveGState()
                    ctx.addPath(path)
                    ctx.setFillColor(CGColor(red: r, green: g, blue: b, alpha: finalAlpha))
                    ctx.fillPath()
                    
                    // Central vein for crisp midground and background leaves
                    if abs(tumbleFactor) > 0.35 && !leaf.isForegroundBlur && leaf.depth > 0.5 {
                        let vr = palette.vein.r
                        let vg = palette.vein.g
                        let vb = palette.vein.b
                        ctx.setStrokeColor(CGColor(red: vr, green: vg, blue: vb, alpha: finalAlpha * 0.65))
                        ctx.setLineWidth(1.2 / max(0.5, leaf.scale))
                        ctx.move(to: CGPoint(x: 0, y: -16))
                        ctx.addLine(to: CGPoint(x: 0, y: 16))
                        ctx.strokePath()
                    }
                    ctx.restoreGState()
                }
                
                ctx.restoreGState()
            }
            ctx.restoreGState()
            
            // -----------------------------------------------------------------
            // STEP 7: DESKTOP ICON & MENU BAR LEGIBILITY GRADIENT
            // -----------------------------------------------------------------
            ctx.saveGState()
            let topVignette = CGRect(x: 0, y: H - 90, width: W, height: 90)
            ctx.clip(to: topVignette)
            let vigColors = [
                CGColor(red: 0.02, green: 0.03, blue: 0.02, alpha: 0.0),
                CGColor(red: 0.02, green: 0.03, blue: 0.02, alpha: 0.10),
                CGColor(red: 0.02, green: 0.03, blue: 0.02, alpha: 0.25)
            ] as CFArray
            if let vigGrad = CGGradient(colorsSpace: rgbColorSpace, colors: vigColors, locations: [0.0, 0.5, 1.0]) {
                ctx.drawLinearGradient(vigGrad, start: CGPoint(x: 0, y: H - 90), end: CGPoint(x: 0, y: H), options: [])
            }
            ctx.restoreGState()
            
            CVPixelBufferUnlockBaseAddress(buffer, [])
            
            // Append frame to hardware H.264 writer
            var spin = 0
            while !writerInput.isReadyForMoreMediaData && spin < 300 {
                Thread.sleep(forTimeInterval: 0.003)
                spin += 1
            }
            
            let presentationTime = CMTime(value: Int64(frameIndex), timescale: fps)
            adaptor.append(buffer, withPresentationTime: presentationTime)
            
            if frameIndex % 60 == 0 || frameIndex == totalFrames - 1 {
                let pct = Int(Double(frameIndex + 1) / Double(totalFrames) * 100.0)
                print("  Rendering progress: \(pct)% (\(frameIndex + 1)/\(totalFrames) frames)")
            }
        }
        
        writerInput.markAsFinished()
        let sema = DispatchSemaphore(value: 0)
        writer.finishWriting {
            sema.signal()
        }
        sema.wait()
        
        if writer.status == .failed {
            throw writer.error ?? NSError(domain: "AVAssetWriter", code: 5, userInfo: [NSLocalizedDescriptionKey: "Encoding failed"])
        }
        
        let fileSize = (try? FileManager.default.attributesOfItem(atPath: outputURL.path)[.size] as? NSNumber)?.int64Value ?? 0
        let mb = Double(fileSize) / (1024.0 * 1024.0)
        print("✅ SUCCESS: Exported live wallpaper to \(outputURL.path) (\(String(format: "%.2f", mb)) MB)")
    }
}

// MARK: - Main Execution
let assetsDir = "/Users/arthpratapsingh/Arth Live Wallpaper/assets/royal_enfield"
let outputURL = URL(fileURLWithPath: "/Users/arthpratapsingh/Arth Live Wallpaper/RoyalEnfield_PineForest_Live_Wallpaper_2560x1664.mp4")

do {
    let renderer = try RoyalEnfieldWallpaperRenderer(assetsDir: assetsDir)
    try renderer.render(to: outputURL)
} catch {
    print("❌ Error rendering wallpaper: \(error)")
    exit(1)
}
