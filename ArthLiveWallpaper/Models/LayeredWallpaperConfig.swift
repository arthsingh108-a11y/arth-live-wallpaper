import Foundation
import CoreGraphics
import AppKit

/// Individual configuration parameters for an independent visual layer.
public struct LayerMotionConfig: Codable, Hashable, Sendable {
    public var speed: Double
    public var directionAngle: Double // in radians
    public var opacity: Double
    public var scale: Double
    public var rotationSpeed: Double
    public var movementRange: Double
    public var isEnabled: Bool

    public init(
        speed: Double = 1.0,
        directionAngle: Double = 0.0,
        opacity: Double = 1.0,
        scale: Double = 1.0,
        rotationSpeed: Double = 0.0,
        movementRange: Double = 20.0,
        isEnabled: Bool = true
    ) {
        self.speed = speed
        self.directionAngle = directionAngle
        self.opacity = opacity
        self.scale = scale
        self.rotationSpeed = rotationSpeed
        self.movementRange = movementRange
        self.isEnabled = isEnabled
    }
}

// MARK: - Layer 1: Background Layer
public struct BackgroundLayerConfig: Codable, Hashable, Sendable {
    public var motion: LayerMotionConfig
    public var imagePath: String
    public var atmosphericColorHex: String
    public var pulsePeriod: Double

    public init(
        motion: LayerMotionConfig = LayerMotionConfig(speed: 0.3, movementRange: 12.0),
        imagePath: String,
        atmosphericColorHex: String = "#0a192f",
        pulsePeriod: Double = 8.0
    ) {
        self.motion = motion
        self.imagePath = imagePath
        self.atmosphericColorHex = atmosphericColorHex
        self.pulsePeriod = pulsePeriod
    }
}

// MARK: - Layer 2: Sky Layer
public struct SkyLayerConfig: Codable, Hashable, Sendable {
    public var motion: LayerMotionConfig
    public var cloudSpeed: Double
    public var cloudDensity: Double
    public var starCount: Int
    public var starTwinkleSpeed: Double
    public var showMoon: Bool
    public var moonNormalizedPos: CGPoint
    public var moonGlowRadius: Double
    public var moonPulseSpeed: Double

    public init(
        motion: LayerMotionConfig = LayerMotionConfig(speed: 0.5, movementRange: 25.0),
        cloudSpeed: Double = 15.0,
        cloudDensity: Double = 0.4,
        starCount: Int = 100,
        starTwinkleSpeed: Double = 2.0,
        showMoon: Bool = true,
        moonNormalizedPos: CGPoint = CGPoint(x: 0.65, y: 0.15),
        moonGlowRadius: Double = 120.0,
        moonPulseSpeed: Double = 4.0
    ) {
        self.motion = motion
        self.cloudSpeed = cloudSpeed
        self.cloudDensity = cloudDensity
        self.starCount = starCount
        self.starTwinkleSpeed = starTwinkleSpeed
        self.showMoon = showMoon
        self.moonNormalizedPos = moonNormalizedPos
        self.moonGlowRadius = moonGlowRadius
        self.moonPulseSpeed = moonPulseSpeed
    }
}

// MARK: - Layer 3: Environment Layer
public struct EnvironmentLayerConfig: Codable, Hashable, Sendable {
    public var motion: LayerMotionConfig
    public var foliageSwayAngle: Double
    public var foliageSpeed: Double
    public var fogSpeed: Double
    public var fogDensity: Double
    public var fogColorHex: String

    public init(
        motion: LayerMotionConfig = LayerMotionConfig(speed: 0.8, movementRange: 35.0),
        foliageSwayAngle: Double = 0.08,
        foliageSpeed: Double = 1.5,
        fogSpeed: Double = 20.0,
        fogDensity: Double = 0.45,
        fogColorHex: String = "#64748b"
    ) {
        self.motion = motion
        self.foliageSwayAngle = foliageSwayAngle
        self.foliageSpeed = foliageSpeed
        self.fogSpeed = fogSpeed
        self.fogDensity = fogDensity
        self.fogColorHex = fogColorHex
    }
}

// MARK: - Layer 4: Lighting Layer
public struct LightingLayerConfig: Codable, Hashable, Sendable {
    public var motion: LayerMotionConfig
    public var primaryNeonHex: String
    public var secondaryNeonHex: String
    public var neonPulseSpeed: Double
    public var reflectionIntensity: Double
    public var lightRayAngle: Double
    public var lightRaySpeed: Double

    public init(
        motion: LayerMotionConfig = LayerMotionConfig(speed: 1.0, movementRange: 15.0),
        primaryNeonHex: String = "#00e5ff",
        secondaryNeonHex: String = "#ff007f",
        neonPulseSpeed: Double = 3.0,
        reflectionIntensity: Double = 0.5,
        lightRayAngle: Double = 0.45,
        lightRaySpeed: Double = 2.5
    ) {
        self.motion = motion
        self.primaryNeonHex = primaryNeonHex
        self.secondaryNeonHex = secondaryNeonHex
        self.neonPulseSpeed = neonPulseSpeed
        self.reflectionIntensity = reflectionIntensity
        self.lightRayAngle = lightRayAngle
        self.lightRaySpeed = lightRaySpeed
    }
}

// MARK: - Layer 5: Foreground Layer
public struct ForegroundLayerConfig: Codable, Hashable, Sendable {
    public var motion: LayerMotionConfig
    public var rainDensity: Int
    public var rainSpeed: Double
    public var rainAngle: Double
    public var particleCount: Int
    public var particleSpeed: Double
    public var particleColorHex: String
    public var particleSize: Double

    public init(
        motion: LayerMotionConfig = LayerMotionConfig(speed: 1.4, movementRange: 50.0),
        rainDensity: Int = 180,
        rainSpeed: Double = 850.0,
        rainAngle: Double = 0.12,
        particleCount: Int = 90,
        particleSpeed: Double = 35.0,
        particleColorHex: String = "#00e5ff",
        particleSize: Double = 2.5
    ) {
        self.motion = motion
        self.rainDensity = rainDensity
        self.rainSpeed = rainSpeed
        self.rainAngle = rainAngle
        self.particleCount = particleCount
        self.particleSpeed = particleSpeed
        self.particleColorHex = particleColorHex
        self.particleSize = particleSize
    }
}

// MARK: - Layer 6: Camera Layer
public struct CameraLayerConfig: Codable, Hashable, Sendable {
    public var zoomAmplitude: Double
    public var panAmplitudeX: Double
    public var panAmplitudeY: Double
    public var breathingPeriod: Double
    public var mouseParallaxIntensity: Double

    public init(
        zoomAmplitude: Double = 0.025,
        panAmplitudeX: Double = 12.0,
        panAmplitudeY: Double = 7.0,
        breathingPeriod: Double = 16.0,
        mouseParallaxIntensity: Double = 1.0
    ) {
        self.zoomAmplitude = zoomAmplitude
        self.panAmplitudeX = panAmplitudeX
        self.panAmplitudeY = panAmplitudeY
        self.breathingPeriod = breathingPeriod
        self.mouseParallaxIntensity = mouseParallaxIntensity
    }
}

// MARK: - Master Layered Wallpaper Specification
public struct LayeredWallpaperSpec: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var category: WallpaperCategory
    public var description: String
    public var background: BackgroundLayerConfig
    public var sky: SkyLayerConfig
    public var environment: EnvironmentLayerConfig
    public var lighting: LightingLayerConfig
    public var foreground: ForegroundLayerConfig
    public var camera: CameraLayerConfig

    public init(
        id: UUID = UUID(),
        name: String,
        category: WallpaperCategory,
        description: String,
        background: BackgroundLayerConfig,
        sky: SkyLayerConfig,
        environment: EnvironmentLayerConfig,
        lighting: LightingLayerConfig,
        foreground: ForegroundLayerConfig,
        camera: CameraLayerConfig = CameraLayerConfig()
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.description = description
        self.background = background
        self.sky = sky
        self.environment = environment
        self.lighting = lighting
        self.foreground = foreground
        self.camera = camera
    }
}
