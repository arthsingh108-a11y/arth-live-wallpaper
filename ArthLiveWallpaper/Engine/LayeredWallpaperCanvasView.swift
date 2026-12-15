import AppKit
import CoreGraphics
import QuartzCore

/// High-performance hardware-accelerated NSView rendering a multi-layered procedural animated wallpaper.
/// Leverages CoreAnimation (CALayer, CAEmitterLayer, CAGradientLayer) running directly inside the
/// macOS GPU compositor at 60/120 FPS with minimal CPU/battery footprint.
public final class LayeredWallpaperCanvasView: NSView {
    public override var isOpaque: Bool { false }

    // MARK: - Specification
    public var spec: LayeredWallpaperSpec {
        didSet {
            rebuildLayers()
        }
    }

    // MARK: - Layer Hierarchy
    private let cameraLayer = CALayer()
    private let backgroundLayer = CALayer()
    private let skyLayer = CALayer()
    private let environmentLayer = CALayer()
    private let lightingLayer = CALayer()
    private let foregroundLayer = CALayer()

    // Sub-elements
    private var cloudLayer1 = CALayer()
    private var cloudLayer2 = CALayer()
    private var moonHaloLayer = CALayer()
    private var fogLayer = CAGradientLayer()
    private var neonGlowLayer1 = CALayer()
    private var neonGlowLayer2 = CALayer()
    private var rainEmitter = CAEmitterLayer()
    private var particleEmitter = CAEmitterLayer()

    // Parallax & Interactive Tracking
    private var trackingArea: NSTrackingArea?
    private var targetMouseOffset: CGPoint = .zero
    private var currentMouseOffset: CGPoint = .zero
    public private(set) var isPaused: Bool = false

    // MARK: - Initialization
    public init(spec: LayeredWallpaperSpec, frame frameRect: NSRect = .zero) {
        self.spec = spec
        super.init(frame: frameRect)
        self.wantsLayer = true
        self.layerContentsRedrawPolicy = .onSetNeedsDisplay
        setupLayerHierarchy()
        rebuildLayers()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        self.trackingArea = area
    }

    public override func mouseMoved(with event: NSEvent) {
        let loc = convert(event.locationInWindow, from: nil)
        let normX = (loc.x / max(1.0, bounds.width)) - 0.5
        let normY = (loc.y / max(1.0, bounds.height)) - 0.5
        self.targetMouseOffset = CGPoint(x: normX * 30.0, y: normY * 18.0)
        applyInteractiveParallax()
    }

    /// Updates parallax layer offsets based on global screen cursor coordinates.
    public func updateMouseOffset(screenLocation: CGPoint, screenBounds: CGRect) {
        guard !isPaused, spec.camera.mouseParallaxIntensity > 0 else { return }
        let relX = screenLocation.x - screenBounds.origin.x
        let relY = screenLocation.y - screenBounds.origin.y
        let clampedX = max(0, min(screenBounds.width, relX))
        let clampedY = max(0, min(screenBounds.height, relY))

        let normX = (clampedX / max(1.0, screenBounds.width)) - 0.5
        let normY = (clampedY / max(1.0, screenBounds.height)) - 0.5
        let intensity = CGFloat(spec.camera.mouseParallaxIntensity)
        self.targetMouseOffset = CGPoint(x: normX * 36.0 * intensity, y: normY * 22.0 * intensity)
        applyInteractiveParallax()
    }

    // MARK: - Setup
    private func setupLayerHierarchy() {
        guard let root = self.layer else { return }
        root.backgroundColor = NSColor.clear.cgColor
        root.masksToBounds = true

        // 6. Camera Root Container Layer
        cameraLayer.frame = root.bounds
        cameraLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        root.addSublayer(cameraLayer)

        // 1. Background Layer
        backgroundLayer.frame = cameraLayer.bounds
        backgroundLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        backgroundLayer.contentsGravity = .resizeAspectFill
        cameraLayer.addSublayer(backgroundLayer)

        // 2. Sky Layer
        skyLayer.frame = cameraLayer.bounds
        skyLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        cameraLayer.addSublayer(skyLayer)

        // 3. Environment Layer
        environmentLayer.frame = cameraLayer.bounds
        environmentLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        cameraLayer.addSublayer(environmentLayer)

        // 4. Lighting Layer
        lightingLayer.frame = cameraLayer.bounds
        lightingLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        cameraLayer.addSublayer(lightingLayer)

        // 5. Foreground Layer
        foregroundLayer.frame = cameraLayer.bounds
        foregroundLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        cameraLayer.addSublayer(foregroundLayer)
    }

    public override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let b = bounds
        cameraLayer.frame = b
        backgroundLayer.frame = b
        skyLayer.frame = b
        environmentLayer.frame = b
        lightingLayer.frame = b
        foregroundLayer.frame = b

        // Adjust emitters
        rainEmitter.frame = b
        rainEmitter.emitterPosition = CGPoint(x: b.width / 2.0, y: b.height + 20)
        rainEmitter.emitterSize = CGSize(width: b.width * 1.5, height: 10)

        particleEmitter.frame = b
        particleEmitter.emitterPosition = CGPoint(x: b.width / 2.0, y: 0)
        particleEmitter.emitterSize = CGSize(width: b.width, height: 10)

        fogLayer.frame = CGRect(x: 0, y: 0, width: b.width, height: b.height * 0.35)
        CATransaction.commit()
    }

    // MARK: - Rebuild Animations & Visual Nodes
    public func rebuildLayers() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        // 1. Background Layer
        if let nsImg = NSImage(contentsOfFile: spec.background.imagePath) {
            backgroundLayer.contents = nsImg.cgImage(forProposedRect: nil, context: nil, hints: nil)
        }
        setupBackgroundAnimation()

        // 2. Sky Layer (Clouds, Stars, Moon)
        setupSkyAnimation()

        // 3. Environment Layer (Fog, Foliage sway)
        setupEnvironmentAnimation()

        // 4. Lighting Layer (Neon Pulses, Specular Sheen)
        setupLightingAnimation()

        // 5. Foreground Layer (Rain, Particles, Depth)
        setupForegroundAnimation()

        // 6. Camera Layer (Subtle zoom/pan breathing)
        setupCameraBreathing()

        CATransaction.commit()
    }

    // MARK: - 1. Background Animation
    private func setupBackgroundAnimation() {
        backgroundLayer.removeAllAnimations()
        guard spec.background.motion.isEnabled else { return }

        let range = spec.background.motion.movementRange
        let dur = 16.0 / max(0.1, spec.background.motion.speed)

        let panAnim = CAKeyframeAnimation(keyPath: "transform.translation.x")
        panAnim.values = [0, range, 0, -range, 0]
        panAnim.keyTimes = [0.0, 0.25, 0.5, 0.75, 1.0]
        panAnim.duration = dur
        panAnim.repeatCount = .infinity
        panAnim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        backgroundLayer.add(panAnim, forKey: "bgParallax")
    }

    // MARK: - 2. Sky Animation (Clouds, Stars, Moon)
    private func setupSkyAnimation() {
        skyLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
        guard spec.sky.motion.isEnabled else { return }

        let b = bounds.isEmpty ? CGRect(x: 0, y: 0, width: 1920, height: 1080) : bounds

        // Twinkling Stars
        if spec.sky.starCount > 0 {
            let starsLayer = CALayer()
            starsLayer.frame = b
            for _ in 0..<spec.sky.starCount {
                let star = CAShapeLayer()
                let rx = CGFloat.random(in: 0...b.width)
                let ry = CGFloat.random(in: (b.height * 0.45)...b.height)
                let sz = CGFloat.random(in: 1.0...2.5)
                star.frame = CGRect(x: rx, y: ry, width: sz, height: sz)
                star.path = CGPath(ellipseIn: CGRect(x: 0, y: 0, width: sz, height: sz), transform: nil)
                star.fillColor = NSColor.white.cgColor
                star.opacity = Float.random(in: 0.3...0.7)

                let twinkle = CABasicAnimation(keyPath: "opacity")
                twinkle.fromValue = Float.random(in: 0.1...0.3)
                twinkle.toValue = Float.random(in: 0.8...1.0)
                twinkle.duration = Double.random(in: 1.5...4.0) / max(0.1, spec.sky.starTwinkleSpeed)
                twinkle.autoreverses = true
                twinkle.repeatCount = .infinity
                twinkle.timeOffset = Double.random(in: 0...5)
                star.add(twinkle, forKey: "twinkle")
                starsLayer.addSublayer(star)
            }
            skyLayer.addSublayer(starsLayer)
        }

        // Drifting Cloud Veils
        cloudLayer1 = CALayer()
        cloudLayer1.frame = CGRect(x: -b.width, y: b.height * 0.6, width: b.width * 2, height: b.height * 0.35)
        cloudLayer1.backgroundColor = NSColor(white: 0.8, alpha: CGFloat(spec.sky.cloudDensity * 0.25)).cgColor
        cloudLayer1.cornerRadius = 60

        let cloudAnim = CABasicAnimation(keyPath: "transform.translation.x")
        cloudAnim.fromValue = 0
        cloudAnim.toValue = b.width
        cloudAnim.duration = 45.0 / max(0.1, spec.sky.cloudSpeed / 10.0)
        cloudAnim.repeatCount = .infinity
        cloudLayer1.add(cloudAnim, forKey: "cloudDrift")
        skyLayer.addSublayer(cloudLayer1)

        // Moon Glow
        if spec.sky.showMoon {
            let moonX = b.width * spec.sky.moonNormalizedPos.x
            let moonY = b.height * spec.sky.moonNormalizedPos.y
            let moonRadius = CGFloat(spec.sky.moonGlowRadius)

            moonHaloLayer = CALayer()
            moonHaloLayer.frame = CGRect(x: moonX - moonRadius, y: moonY - moonRadius, width: moonRadius * 2, height: moonRadius * 2)
            moonHaloLayer.cornerRadius = moonRadius
            moonHaloLayer.backgroundColor = NSColor(red: 0.9, green: 0.95, blue: 1.0, alpha: 0.18).cgColor
            moonHaloLayer.shadowColor = NSColor.white.cgColor
            moonHaloLayer.shadowOpacity = 0.6
            moonHaloLayer.shadowRadius = 40.0
            moonHaloLayer.shadowOffset = .zero

            let moonPulse = CABasicAnimation(keyPath: "transform.scale")
            moonPulse.fromValue = 0.94
            moonPulse.toValue = 1.08
            moonPulse.duration = spec.sky.moonPulseSpeed
            moonPulse.autoreverses = true
            moonPulse.repeatCount = .infinity
            moonPulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            moonHaloLayer.add(moonPulse, forKey: "moonGlow")
            skyLayer.addSublayer(moonHaloLayer)
        }
    }

    // MARK: - 3. Environment Animation (Rolling Fog, Foliage)
    private func setupEnvironmentAnimation() {
        environmentLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
        guard spec.environment.motion.isEnabled else { return }

        let b = bounds.isEmpty ? CGRect(x: 0, y: 0, width: 1920, height: 1080) : bounds

        // Rolling Street Fog
        fogLayer = CAGradientLayer()
        fogLayer.frame = CGRect(x: 0, y: 0, width: b.width, height: b.height * 0.35)
        let fogColor = NSColor(hex: spec.environment.fogColorHex)?.withAlphaComponent(CGFloat(spec.environment.fogDensity * 0.35)) ?? NSColor(white: 0.5, alpha: 0.2)
        fogLayer.colors = [NSColor.clear.cgColor, fogColor.cgColor, fogColor.withAlphaComponent(0.0).cgColor]
        fogLayer.locations = [0.0, 0.45, 1.0]

        let fogSlide = CAKeyframeAnimation(keyPath: "transform.translation.x")
        fogSlide.values = [-40.0, 40.0, -40.0]
        fogSlide.duration = 20.0 / max(0.1, spec.environment.fogSpeed / 10.0)
        fogSlide.repeatCount = .infinity
        fogSlide.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        fogLayer.add(fogSlide, forKey: "fogWave")
        environmentLayer.addSublayer(fogLayer)

        // Swaying Foliage Node
        if spec.environment.foliageSwayAngle > 0 {
            let swayNode = CALayer()
            swayNode.frame = CGRect(x: 20, y: 20, width: b.width * 0.4, height: b.height * 0.5)
            let swayAnim = CABasicAnimation(keyPath: "transform.rotation.z")
            swayAnim.fromValue = -spec.environment.foliageSwayAngle
            swayAnim.toValue = spec.environment.foliageSwayAngle
            swayAnim.duration = 3.5 / max(0.1, spec.environment.foliageSpeed)
            swayAnim.autoreverses = true
            swayAnim.repeatCount = .infinity
            swayAnim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            swayNode.add(swayAnim, forKey: "foliageWind")
            environmentLayer.addSublayer(swayNode)
        }
    }

    // MARK: - 4. Lighting Animation (Neon Lights, Reflections)
    private func setupLightingAnimation() {
        lightingLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
        guard spec.lighting.motion.isEnabled else { return }

        let b = bounds.isEmpty ? CGRect(x: 0, y: 0, width: 1920, height: 1080) : bounds

        // Primary Neon Pulse Node
        let neonColor1 = NSColor(hex: spec.lighting.primaryNeonHex) ?? .cyan
        neonGlowLayer1 = CALayer()
        neonGlowLayer1.frame = CGRect(x: b.width * 0.15, y: b.height * 0.35, width: b.width * 0.3, height: b.height * 0.35)
        neonGlowLayer1.backgroundColor = neonColor1.withAlphaComponent(0.08).cgColor
        neonGlowLayer1.cornerRadius = 30
        neonGlowLayer1.shadowColor = neonColor1.cgColor
        neonGlowLayer1.shadowRadius = 35.0
        neonGlowLayer1.shadowOpacity = 0.7

        let neonPulse1 = CABasicAnimation(keyPath: "opacity")
        neonPulse1.fromValue = 0.4
        neonPulse1.toValue = 1.0
        neonPulse1.duration = 2.0 / max(0.1, spec.lighting.neonPulseSpeed)
        neonPulse1.autoreverses = true
        neonPulse1.repeatCount = .infinity
        neonGlowLayer1.add(neonPulse1, forKey: "neon1")
        lightingLayer.addSublayer(neonGlowLayer1)

        // Secondary Neon Billboard Node
        let neonColor2 = NSColor(hex: spec.lighting.secondaryNeonHex) ?? .magenta
        neonGlowLayer2 = CALayer()
        neonGlowLayer2.frame = CGRect(x: b.width * 0.65, y: b.height * 0.30, width: b.width * 0.28, height: b.height * 0.4)
        neonGlowLayer2.backgroundColor = neonColor2.withAlphaComponent(0.08).cgColor
        neonGlowLayer2.cornerRadius = 25
        neonGlowLayer2.shadowColor = neonColor2.cgColor
        neonGlowLayer2.shadowRadius = 40.0
        neonGlowLayer2.shadowOpacity = 0.8

        let neonPulse2 = CABasicAnimation(keyPath: "opacity")
        neonPulse2.fromValue = 0.5
        neonPulse2.toValue = 1.0
        neonPulse2.duration = 2.8 / max(0.1, spec.lighting.neonPulseSpeed)
        neonPulse2.autoreverses = true
        neonPulse2.repeatCount = .infinity
        neonGlowLayer2.add(neonPulse2, forKey: "neon2")
        lightingLayer.addSublayer(neonGlowLayer2)
    }

    // MARK: - 5. Foreground Animation (Rain, Particles, Depth)
    private func setupForegroundAnimation() {
        foregroundLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
        guard spec.foreground.motion.isEnabled else { return }

        let b = bounds.isEmpty ? CGRect(x: 0, y: 0, width: 1920, height: 1080) : bounds

        // Rain Droplets Emitter
        if spec.foreground.rainDensity > 0 {
            rainEmitter = CAEmitterLayer()
            rainEmitter.frame = b
            rainEmitter.emitterPosition = CGPoint(x: b.width / 2.0, y: b.height + 20)
            rainEmitter.emitterShape = .line
            rainEmitter.emitterSize = CGSize(width: b.width * 1.4, height: 10)

            let rainCell = CAEmitterCell()
            rainCell.birthRate = Float(spec.foreground.rainDensity)
            rainCell.lifetime = Float((b.height + 40) / CGFloat(spec.foreground.rainSpeed))
            rainCell.velocity = CGFloat(spec.foreground.rainSpeed)
            rainCell.velocityRange = 80.0
            rainCell.emissionLongitude = .pi * 1.5 - CGFloat(spec.foreground.rainAngle)
            rainCell.emissionRange = 0.04
            rainCell.scale = 0.5
            rainCell.scaleRange = 0.2
            rainCell.alphaRange = 0.2
            rainCell.color = NSColor(white: 0.92, alpha: 0.35).cgColor

            // Create rain streak image
            let rainImg = createRainStreakImage()
            rainCell.contents = rainImg

            rainEmitter.emitterCells = [rainCell]
            foregroundLayer.addSublayer(rainEmitter)
        }

        // Ambient Floating Particles / Dust / Embers
        if spec.foreground.particleCount > 0 {
            particleEmitter = CAEmitterLayer()
            particleEmitter.frame = b
            particleEmitter.emitterPosition = CGPoint(x: b.width / 2.0, y: 0)
            particleEmitter.emitterShape = .line
            particleEmitter.emitterSize = CGSize(width: b.width, height: 10)

            let pColor = NSColor(hex: spec.foreground.particleColorHex) ?? .cyan

            let particleCell = CAEmitterCell()
            particleCell.birthRate = Float(spec.foreground.particleCount / 4)
            particleCell.lifetime = Float(b.height / CGFloat(spec.foreground.particleSpeed))
            particleCell.velocity = CGFloat(spec.foreground.particleSpeed)
            particleCell.velocityRange = 15.0
            particleCell.emissionLongitude = .pi * 0.5 // upwards
            particleCell.emissionRange = 0.4
            particleCell.scale = CGFloat(spec.foreground.particleSize / 4.0)
            particleCell.scaleRange = 0.4
            particleCell.alphaSpeed = -0.05
            particleCell.color = pColor.withAlphaComponent(0.7).cgColor

            let dotImg = createDotImage(size: 6.0)
            particleCell.contents = dotImg

            particleEmitter.emitterCells = [particleCell]
            foregroundLayer.addSublayer(particleEmitter)
        }
    }

    // MARK: - 6. Camera Breathing (Pan & Zoom)
    private func setupCameraBreathing() {
        cameraLayer.removeAllAnimations()
        guard spec.camera.breathingPeriod > 0 else { return }

        let zoomAnim = CABasicAnimation(keyPath: "transform.scale")
        zoomAnim.fromValue = 1.00
        zoomAnim.toValue = 1.00 + spec.camera.zoomAmplitude
        zoomAnim.duration = spec.camera.breathingPeriod / 2.0
        zoomAnim.autoreverses = true
        zoomAnim.repeatCount = .infinity
        zoomAnim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        cameraLayer.add(zoomAnim, forKey: "cameraZoom")

        let panAnim = CAKeyframeAnimation(keyPath: "transform.translation")
        let px = CGFloat(spec.camera.panAmplitudeX)
        let py = CGFloat(spec.camera.panAmplitudeY)
        panAnim.values = [
            NSValue(point: .zero),
            NSValue(point: CGPoint(x: px, y: py * 0.5)),
            NSValue(point: .zero),
            NSValue(point: CGPoint(x: -px, y: -py * 0.5)),
            NSValue(point: .zero)
        ]
        panAnim.duration = spec.camera.breathingPeriod
        panAnim.repeatCount = .infinity
        panAnim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        cameraLayer.add(panAnim, forKey: "cameraPan")
    }

    // MARK: - Interactive Parallax Update
    private func applyInteractiveParallax() {
        guard !isPaused, spec.camera.mouseParallaxIntensity > 0 else { return }
        let intensity = CGFloat(spec.camera.mouseParallaxIntensity)

        CATransaction.begin()
        CATransaction.setAnimationDuration(0.35)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))

        // Background: moves slowest (0.2x)
        backgroundLayer.transform = CATransform3DMakeTranslation(
            targetMouseOffset.x * 0.2 * intensity,
            targetMouseOffset.y * 0.2 * intensity,
            0
        )

        // Sky: 0.4x
        skyLayer.transform = CATransform3DMakeTranslation(
            targetMouseOffset.x * 0.4 * intensity,
            targetMouseOffset.y * 0.4 * intensity,
            0
        )

        // Environment: 0.7x
        environmentLayer.transform = CATransform3DMakeTranslation(
            targetMouseOffset.x * 0.7 * intensity,
            targetMouseOffset.y * 0.7 * intensity,
            0
        )

        // Lighting: 0.9x
        lightingLayer.transform = CATransform3DMakeTranslation(
            targetMouseOffset.x * 0.9 * intensity,
            targetMouseOffset.y * 0.9 * intensity,
            0
        )

        // Foreground: moves fastest (1.3x)
        foregroundLayer.transform = CATransform3DMakeTranslation(
            targetMouseOffset.x * 1.3 * intensity,
            targetMouseOffset.y * 1.3 * intensity,
            0
        )

        CATransaction.commit()
    }

    // MARK: - Playback Lifecycle Controls (Zero CPU when paused)
    public func pauseAnimations() {
        guard !isPaused else { return }
        isPaused = true
        let pausedTime = cameraLayer.convertTime(CACurrentMediaTime(), from: nil)
        cameraLayer.speed = 0.0
        cameraLayer.timeOffset = pausedTime
        rainEmitter.birthRate = 0.0
        particleEmitter.birthRate = 0.0
    }

    public func resumeAnimations() {
        guard isPaused else { return }
        isPaused = false
        let pausedTime = cameraLayer.timeOffset
        cameraLayer.speed = 1.0
        cameraLayer.timeOffset = 0.0
        cameraLayer.beginTime = 0.0
        let timeSincePause = cameraLayer.convertTime(CACurrentMediaTime(), from: nil) - pausedTime
        cameraLayer.beginTime = timeSincePause
        rainEmitter.birthRate = 1.0
        particleEmitter.birthRate = 1.0
    }

    // MARK: - Procedural Particle Textures
    private func createRainStreakImage() -> CGImage? {
        let width = 4
        let height = 28
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.setFillColor(NSColor(white: 0.95, alpha: 0.6).cgColor)
        ctx.fill(CGRect(x: 1, y: 0, width: 2, height: height))
        return ctx.makeImage()
    }

    private func createDotImage(size: CGFloat) -> CGImage? {
        let dim = max(1, Int(size.rounded()))
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: dim,
            height: dim,
            bitsPerComponent: 8,
            bytesPerRow: dim * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fillEllipse(in: CGRect(x: 0, y: 0, width: dim, height: dim))
        return ctx.makeImage()
    }
}

// MARK: - Hex Color Utility
extension NSColor {
    convenience init?(hex: String) {
        var cleanHex = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if cleanHex.hasPrefix("#") {
            cleanHex.removeFirst()
        }
        guard cleanHex.count == 6, let rgbValue = UInt32(cleanHex, radix: 16) else {
            return nil
        }
        self.init(
            red: CGFloat((rgbValue & 0xFF0000) >> 16) / 255.0,
            green: CGFloat((rgbValue & 0x00FF00) >> 8) / 255.0,
            blue: CGFloat(rgbValue & 0x0000FF) / 255.0,
            alpha: 1.0
        )
    }
}
