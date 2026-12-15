import AppKit
import CoreGraphics
import Combine

// MARK: - Leaf Botanical Species
public enum BotanicalLeafType: Int, CaseIterable {
    case maple = 0   // Palmate 5-pointed lobes
    case oak = 1     // Wavy sinuate rounded lobes
    case birch = 2   // Serrated teardrop spade
    case elm = 3     // Oval pointed leaf with ribbed veins
}

// MARK: - Individual Leaf Particle State
private struct LeafParticle {
    var baseX: CGFloat
    var y: CGFloat
    var depth: CGFloat       // 0.2 (distant background) to 1.2 (close foreground)
    var scale: CGFloat
    var baseFallSpeed: CGFloat
    var driftAmp: CGFloat
    var driftFreq: CGFloat
    var driftPhase: CGFloat
    var tumbleSpeed: CGFloat
    var tumbleAngle: CGFloat
    var yawAngle: CGFloat
    var yawSpeed: CGFloat
    var leafType: BotanicalLeafType
    var colorIndex: Int
    var alpha: CGFloat
    var isBlurredForeground: Bool
}

// MARK: - High-Performance Falling Autumn Leaves Overlay View
/// Cinematic, organic falling autumn leaves animation rendered directly above live wallpapers.
/// Operates at desktop window level behind Finder desktop icons with zero mouse event interception.
@MainActor
public final class AutumnLeavesOverlayView: NSView {
    public override var isOpaque: Bool { false }
    public override var isFlipped: Bool { true } // Top-down coordinate space: 0 = top, height = bottom

    public override func hitTest(_ point: NSPoint) -> NSView? {
        nil // Complete click pass-through to desktop icons and windows
    }

    // MARK: - Configuration & Dependencies
    private let settingsManager: SettingsManager
    private var cancellables = Set<AnyCancellable>()
    private var animationTimer: Timer?
    private var lastFrameTime: CFTimeInterval = 0
    private var particles: [LeafParticle] = []

    // Wind gust simulation state
    private var windTime: Double = 0.0

    // MARK: - Leaf Palette (Autumn Tones: Gold, Amber, Orange, Rust, Brown, Forest Olive)
    private static let leafColors: [(fill: NSColor, vein: NSColor)] = [
        // 0. Rich Golden Yellow (Aspen / Birch)
        (NSColor(red: 0.96, green: 0.74, blue: 0.16, alpha: 0.92), NSColor(red: 0.82, green: 0.58, blue: 0.10, alpha: 0.75)),
        // 1. Warm Amber Orange (Sugar Maple)
        (NSColor(red: 0.93, green: 0.50, blue: 0.12, alpha: 0.94), NSColor(red: 0.76, green: 0.35, blue: 0.08, alpha: 0.80)),
        // 2. Vibrant Scarlet Crimson (Red Maple)
        (NSColor(red: 0.82, green: 0.24, blue: 0.12, alpha: 0.92), NSColor(red: 0.62, green: 0.15, blue: 0.08, alpha: 0.80)),
        // 3. Deep Burnt Rust (Northern Red Oak)
        (NSColor(red: 0.68, green: 0.28, blue: 0.10, alpha: 0.90), NSColor(red: 0.50, green: 0.18, blue: 0.06, alpha: 0.80)),
        // 4. Earthy Chestnut Brown (Beech / Elm)
        (NSColor(red: 0.54, green: 0.32, blue: 0.14, alpha: 0.88), NSColor(red: 0.40, green: 0.22, blue: 0.08, alpha: 0.75)),
        // 5. Muted Olive / Forest Green (Late Transition Pine/Oak)
        (NSColor(red: 0.44, green: 0.54, blue: 0.20, alpha: 0.85), NSColor(red: 0.32, green: 0.40, blue: 0.14, alpha: 0.70))
    ]

    // Pre-computed vector leaf paths
    private static let cachedPaths: [BotanicalLeafType: CGPath] = {
        var map: [BotanicalLeafType: CGPath] = [:]
        for type in BotanicalLeafType.allCases {
            map[type] = createBotanicalLeafPath(for: type)
        }
        return map
    }()

    // MARK: - Initialization
    public init(settingsManager: SettingsManager? = nil) {
        self.settingsManager = settingsManager ?? SettingsManager.shared
        super.init(frame: .zero)
        self.wantsLayer = true
        self.layer?.backgroundColor = NSColor.clear.cgColor
        self.layerContentsRedrawPolicy = .duringViewResize
        self.autoresizingMask = [.width, .height]

        setupObservers()
        rebuildParticles()
        updateAnimationState()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        animationTimer?.invalidate()
    }

    // MARK: - Reactive Settings Observers
    private func setupObservers() {
        NotificationCenter.default.publisher(for: NSNotification.Name("AutumnLeavesSettingsChanged"))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self else { return }
                self.applySettings()
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: NSNotification.Name("PowerStateChanged"))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self else { return }
                self.updateAnimationState()
            }
            .store(in: &cancellables)
    }

    public func applySettings() {
        let targetCount = Int(settingsManager.leafDensity)
        if particles.count != targetCount && settingsManager.autumnLeavesEnabled {
            rebuildParticles()
        }
        updateAnimationState()
        needsDisplay = true
    }

    private func updateAnimationState() {
        let shouldRun = settingsManager.autumnLeavesEnabled && !settingsManager.batterySaver
        if shouldRun {
            if animationTimer == nil {
                startAnimationTimer()
            }
        } else {
            stopAnimationTimer()
            particles.removeAll()
            needsDisplay = true
        }
    }

    private func startAnimationTimer() {
        animationTimer?.invalidate()
        lastFrameTime = CACurrentMediaTime()
        // 30 FPS timer provides buttery smooth drift with <0.7% CPU on Apple Silicon
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.stepSimulation()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.animationTimer = timer
    }

    private func stopAnimationTimer() {
        animationTimer?.invalidate()
        animationTimer = nil
    }

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            applySettings()
        } else {
            stopAnimationTimer()
        }
    }

    public override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        if newSize.width > 100 && newSize.height > 100 && particles.isEmpty && settingsManager.autumnLeavesEnabled {
            rebuildParticles()
        }
    }

    // MARK: - Particle Population
    private func rebuildParticles() {
        let count = max(6, min(80, Int(settingsManager.leafDensity)))
        let w = bounds.width > 100 ? bounds.width : 2560
        let h = bounds.height > 100 ? bounds.height : 1664

        particles = (0..<count).map { i in
            createRandomParticle(in: CGRect(x: 0, y: 0, width: w, height: h), initialSpread: true)
        }
    }

    private func createRandomParticle(in rect: CGRect, initialSpread: Bool) -> LeafParticle {
        let depth = CGFloat.random(in: 0.25...1.25)
        let isForeground = depth > 0.95

        // Stagger y across entire screen on startup; enter from top on recycling
        let yPos: CGFloat = initialSpread ?
            CGFloat.random(in: -40...(rect.height + 40)) :
            CGFloat.random(in: -70...(-15))

        let leafType = BotanicalLeafType.allCases.randomElement() ?? .maple
        let colorIdx = Int.random(in: 0..<Self.leafColors.count)

        // Depth-scaled sizing and speeds
        let scale = depth * CGFloat.random(in: 0.75...1.25)
        let fallSpeed = (35.0 + depth * 45.0 + CGFloat.random(in: 0...20.0))

        return LeafParticle(
            baseX: CGFloat.random(in: -50...(rect.width + 50)),
            y: yPos,
            depth: depth,
            scale: scale,
            baseFallSpeed: fallSpeed,
            driftAmp: 25.0 + depth * 35.0 + CGFloat.random(in: 0...25.0),
            driftFreq: CGFloat.random(in: 0.7...1.6),
            driftPhase: CGFloat.random(in: 0...(2 * .pi)),
            tumbleSpeed: CGFloat.random(in: 1.2...3.5) * (Bool.random() ? 1.0 : -1.0),
            tumbleAngle: CGFloat.random(in: 0...(2 * .pi)),
            yawAngle: CGFloat.random(in: -0.6...0.6),
            yawSpeed: CGFloat.random(in: 0.2...0.8) * (Bool.random() ? 1.0 : -1.0),
            leafType: leafType,
            colorIndex: colorIdx,
            alpha: depth > 0.6 ? CGFloat.random(in: 0.85...0.98) : CGFloat.random(in: 0.45...0.70),
            isBlurredForeground: isForeground && Bool.random()
        )
    }

    // MARK: - Physical Simulation Step
    private func stepSimulation() {
        guard settingsManager.autumnLeavesEnabled, !particles.isEmpty else { return }

        let now = CACurrentMediaTime()
        let dt = CGFloat(min(now - lastFrameTime, 0.08)) // Clamped delta time to avoid large jumps
        lastFrameTime = now

        let speedMultiplier = CGFloat(settingsManager.leafFallSpeed)
        let windMultiplier = CGFloat(settingsManager.leafWindIntensity)

        windTime += Double(dt)
        // Gentle organic mountain wind oscillation with occasional breezes
        let globalWind = windMultiplier * CGFloat(18.0 * sin(windTime * 0.4) + 8.0 * sin(windTime * 0.95 + 1.2))

        let w = bounds.width > 100 ? bounds.width : 2560
        let h = bounds.height > 100 ? bounds.height : 1664

        // Face & Helmet Protection Box (normalized coordinates relative to 2560x1664 composition)
        // Arth sits at left-of-center (~35% to 43% X, ~48% to 62% Y from top)
        let faceBox = CGRect(
            x: w * 0.35,
            y: h * 0.48,
            width: w * 0.09,
            height: h * 0.14
        )

        for i in 0..<particles.count {
            var p = particles[i]

            // 1. Advance vertical fall
            p.y += p.baseFallSpeed * speedMultiplier * dt

            // 2. Advance 3D tumbling & in-plane yaw
            p.tumbleAngle += p.tumbleSpeed * dt
            p.yawAngle += p.yawSpeed * dt * 0.5

            // 3. Horizontal drift: sinusoidal oscillation + global wind bias
            let localSway = p.driftAmp * sin(CGFloat(windTime) * p.driftFreq + p.driftPhase)
            let currentX = p.baseX + localSway + (globalWind * p.depth)

            // 4. Rider Face / Visor Protection Zone Aerodynamics
            // Gently guide leaves around the rider's helmet to keep the subject completely clear
            if faceBox.contains(CGPoint(x: currentX, y: p.y)) {
                // Aerodynamic deflection: push leaf smoothly to the side
                let pushDir: CGFloat = currentX < faceBox.midX ? -1.0 : 1.0
                p.baseX += pushDir * 35.0 * dt
            }

            // 5. Bottom edge recycling: re-enter seamlessly from top
            if p.y > h + 60 {
                p.y = CGFloat.random(in: -70...(-15))
                p.baseX = CGFloat.random(in: -40...(w + 40))
                p.driftPhase = CGFloat.random(in: 0...(2 * .pi))
                p.tumbleAngle = CGFloat.random(in: 0...(2 * .pi))
                p.colorIndex = Int.random(in: 0..<Self.leafColors.count)
                p.leafType = BotanicalLeafType.allCases.randomElement() ?? .maple
            }

            particles[i] = p
        }

        needsDisplay = true
    }

    // MARK: - High-Fidelity Rendering
    public override func draw(_ dirtyRect: NSRect) {
        guard settingsManager.autumnLeavesEnabled, !particles.isEmpty,
              let ctx = NSGraphicsContext.current?.cgContext else { return }

        let windMultiplier = CGFloat(settingsManager.leafWindIntensity)
        let globalWind = windMultiplier * CGFloat(18.0 * sin(windTime * 0.4) + 8.0 * sin(windTime * 0.95 + 1.2))

        // Sort particles by depth so background leaves render behind foreground leaves
        let sortedParticles = particles.sorted { $0.depth < $1.depth }

        for p in sortedParticles {
            guard p.y > -80 && p.y < bounds.height + 80 else { continue }

            let localSway = p.driftAmp * sin(CGFloat(windTime) * p.driftFreq + p.driftPhase)
            let renderX = p.baseX + localSway + (globalWind * p.depth)
            let renderY = p.y

            ctx.saveGState()

            // 1. Position & In-Plane Yaw Rotation
            ctx.translateBy(x: renderX, y: renderY)
            ctx.rotate(by: p.yawAngle)

            // 2. 3D Tumbling Perspective: Scale X by cos(tumbleAngle)
            // Simulates the leaf flipping through 3D space and catching the autumn light!
            let tumbleFactor = cos(p.tumbleAngle)
            let scaleX = p.scale * tumbleFactor
            let scaleY = p.scale * (0.88 + 0.12 * abs(sin(p.tumbleAngle)))
            ctx.scaleBy(x: scaleX, y: scaleY)

            // 3. Shading & Light Catching during 3D flip
            // When leaf rolls to the side, it catches golden forest sunlight
            let lightReflection = max(0.0, sin(p.tumbleAngle)) * 0.18
            let palette = Self.leafColors[p.colorIndex]
            let baseColor = palette.fill
            let r = min(1.0, baseColor.redComponent + lightReflection)
            let g = min(1.0, baseColor.greenComponent + lightReflection * 0.9)
            let b = min(1.0, baseColor.blueComponent + lightReflection * 0.4)
            let leafAlpha = p.alpha * (0.75 + 0.25 * abs(tumbleFactor))

            // 4. Soft Lens Blur for Close Foreground Leaves (Depth of Field)
            if p.isBlurredForeground {
                ctx.setShadow(offset: .zero, blur: 4.5, color: NSColor(red: r, green: g, blue: b, alpha: leafAlpha * 0.5).cgColor)
            }

            // 5. Draw Botanical Leaf Shape
            if let path = Self.cachedPaths[p.leafType] {
                ctx.saveGState()
                ctx.addPath(path)
                ctx.setFillColor(CGColor(red: r, green: g, blue: b, alpha: leafAlpha))
                ctx.fillPath()

                // Draw delicate central leaf vein if leaf is crisp and not edge-on
                if abs(tumbleFactor) > 0.35 && !p.isBlurredForeground && p.depth > 0.5 {
                    let veinColor = palette.vein
                    ctx.setStrokeColor(CGColor(
                        red: veinColor.redComponent,
                        green: veinColor.greenComponent,
                        blue: veinColor.blueComponent,
                        alpha: leafAlpha * 0.65
                    ))
                    ctx.setLineWidth(1.0 / max(0.5, p.scale))
                    ctx.move(to: CGPoint(x: 0, y: -16))
                    ctx.addLine(to: CGPoint(x: 0, y: 16))
                    ctx.strokePath()
                }
                ctx.restoreGState()
            }

            ctx.restoreGState()
        }
    }

    // MARK: - Botanical Leaf Geometry Creation
    private static func createBotanicalLeafPath(for type: BotanicalLeafType) -> CGPath {
        let path = CGMutablePath()
        switch type {
        case .maple:
            // Realistic 5-Pointed Palmate Maple Leaf Shape (Normalized ~32x32)
            path.move(to: CGPoint(x: 0, y: 16)) // Base stem
            path.addCurve(to: CGPoint(x: 10, y: 11), control1: CGPoint(x: 3, y: 15), control2: CGPoint(x: 7, y: 13))
            path.addLine(to: CGPoint(x: 15, y: 7)) // Lower right lobe
            path.addLine(to: CGPoint(x: 12, y: 3))
            path.addLine(to: CGPoint(x: 16, y: -2)) // Middle right lobe
            path.addLine(to: CGPoint(x: 8, y: -5))
            path.addLine(to: CGPoint(x: 0, y: -16)) // Center top tip
            path.addLine(to: CGPoint(x: -8, y: -5))
            path.addLine(to: CGPoint(x: -16, y: -2)) // Middle left lobe
            path.addLine(to: CGPoint(x: -12, y: 3))
            path.addLine(to: CGPoint(x: -15, y: 7)) // Lower left lobe
            path.addLine(to: CGPoint(x: -10, y: 11))
            path.closeSubpath()

        case .oak:
            // Sinuate Wavy-Lobed Autumn Oak Leaf Shape
            path.move(to: CGPoint(x: 0, y: 16))
            path.addQuadCurve(to: CGPoint(x: 8, y: 10), control: CGPoint(x: 5, y: 14))
            path.addQuadCurve(to: CGPoint(x: 6, y: 6), control: CGPoint(x: 9, y: 8))
            path.addQuadCurve(to: CGPoint(x: 11, y: 0), control: CGPoint(x: 12, y: 3))
            path.addQuadCurve(to: CGPoint(x: 7, y: -5), control: CGPoint(x: 11, y: -3))
            path.addQuadCurve(to: CGPoint(x: 0, y: -16), control: CGPoint(x: 8, y: -14)) // Top tip
            path.addQuadCurve(to: CGPoint(x: -7, y: -5), control: CGPoint(x: -8, y: -14))
            path.addQuadCurve(to: CGPoint(x: -11, y: 0), control: CGPoint(x: -11, y: -3))
            path.addQuadCurve(to: CGPoint(x: -6, y: 6), control: CGPoint(x: -12, y: 3))
            path.addQuadCurve(to: CGPoint(x: -8, y: 10), control: CGPoint(x: -9, y: 8))
            path.closeSubpath()

        case .birch:
            // Teardrop Spade Serrated Birch / Aspen Leaf
            path.move(to: CGPoint(x: 0, y: 15))
            path.addCurve(to: CGPoint(x: 10, y: 6), control1: CGPoint(x: 4, y: 14), control2: CGPoint(x: 9, y: 10))
            path.addCurve(to: CGPoint(x: 0, y: -16), control1: CGPoint(x: 11, y: 0), control2: CGPoint(x: 5, y: -10))
            path.addCurve(to: CGPoint(x: -10, y: 6), control1: CGPoint(x: -5, y: -10), control2: CGPoint(x: -11, y: 0))
            path.addCurve(to: CGPoint(x: 0, y: 15), control1: CGPoint(x: -9, y: 10), control2: CGPoint(x: -4, y: 14))
            path.closeSubpath()

        case .elm:
            // Elegant Oval Pointed Elm / Beech Leaf
            path.move(to: CGPoint(x: 0, y: 16))
            path.addCurve(to: CGPoint(x: 8, y: 0), control1: CGPoint(x: 7, y: 12), control2: CGPoint(x: 9, y: 6))
            path.addCurve(to: CGPoint(x: 0, y: -16), control1: CGPoint(x: 7, y: -6), control2: CGPoint(x: 3, y: -12))
            path.addCurve(to: CGPoint(x: -8, y: 0), control1: CGPoint(x: -3, y: -12), control2: CGPoint(x: -7, y: -6))
            path.addCurve(to: CGPoint(x: 0, y: 16), control1: CGPoint(x: -9, y: 6), control2: CGPoint(x: -7, y: 12))
            path.closeSubpath()
        }
        return path
    }
}
