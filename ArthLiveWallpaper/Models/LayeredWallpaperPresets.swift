import Foundation
import CoreGraphics

public enum LayeredWallpaperPresets {
    public static func resolvePresetImagePath(filename: String) -> String {
        let fileManager = FileManager.default

        // 1. Check in StorageService presets directory (~/Library/Application Support/ArthLiveWallpaper/Presets/)
        let appSupportPreset = StorageService.shared.presetsDirectory.appendingPathComponent(filename).path
        if fileManager.fileExists(atPath: appSupportPreset) {
            return appSupportPreset
        }

        // 2. Check in user home Application Support directly
        let userHomePreset = fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/ArthLiveWallpaper/Presets/\(filename)").path
        if fileManager.fileExists(atPath: userHomePreset) {
            return userHomePreset
        }

        // 3. Check sandbox container Application Support
        let containerPath = ("~/Library/Containers/com.arth.livewallpaper/Data/Library/Application Support/ArthLiveWallpaper/Presets/\(filename)" as NSString).expandingTildeInPath
        if fileManager.fileExists(atPath: containerPath) {
            return containerPath
        }

        // 4. Bundle resource fallback (check Presets subdirectory then top-level Resources)
        let name = (filename as NSString).deletingPathExtension
        let ext = (filename as NSString).pathExtension
        if let bundlePath = Bundle.main.path(forResource: name, ofType: ext, inDirectory: "Presets") {
            return bundlePath
        }
        if let bundlePath = Bundle.main.path(forResource: name, ofType: ext) {
            return bundlePath
        }

        // 5. Parent App bundle fallback (if running from helper bundle Contents/Helpers/ArthLiveWallpaperService.app)
        let helperParentPreset = Bundle.main.bundleURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/Presets/\(filename)").path
        if fileManager.fileExists(atPath: helperParentPreset) {
            return helperParentPreset
        }

        // 6. Installed /Applications path fallback
        let mainAppPresetPath = "/Applications/Arth Live Wallpaper.app/Contents/Resources/Presets/\(filename)"
        if fileManager.fileExists(atPath: mainAppPresetPath) {
            return mainAppPresetPath
        }

        return appSupportPreset
    }

    public static let all: [LayeredWallpaperSpec] = [
        // 1. Cyberpunk City
        LayeredWallpaperSpec(
            id: UUID(uuidString: "9A010000-0000-0000-0000-000000000001")!,
            name: "Cyberpunk City",
            category: .cyberpunk,
            description: "Towering neon metropolis with moving skyway vehicles, pulsing billboards, street fog, and electric cyber-rain.",
            background: BackgroundLayerConfig(
                motion: LayerMotionConfig(speed: 0.25, movementRange: 15.0),
                imagePath: resolvePresetImagePath(filename: "cyberpunk_city.jpg"),
                atmosphericColorHex: "#030612",
                pulsePeriod: 6.0
            ),
            sky: SkyLayerConfig(
                motion: LayerMotionConfig(speed: 0.45, movementRange: 20.0),
                cloudSpeed: 18.0,
                cloudDensity: 0.35,
                starCount: 85,
                starTwinkleSpeed: 2.2,
                showMoon: true,
                moonNormalizedPos: CGPoint(x: 0.61, y: 0.17),
                moonGlowRadius: 130.0,
                moonPulseSpeed: 3.5
            ),
            environment: EnvironmentLayerConfig(
                motion: LayerMotionConfig(speed: 0.75, movementRange: 30.0),
                foliageSwayAngle: 0.05,
                foliageSpeed: 1.2,
                fogSpeed: 16.0,
                fogDensity: 0.45,
                fogColorHex: "#38bdf8"
            ),
            lighting: LightingLayerConfig(
                motion: LayerMotionConfig(speed: 1.0, movementRange: 18.0),
                primaryNeonHex: "#00e5ff",
                secondaryNeonHex: "#ff007f",
                neonPulseSpeed: 2.8,
                reflectionIntensity: 0.65,
                lightRayAngle: 0.35,
                lightRaySpeed: 3.0
            ),
            foreground: ForegroundLayerConfig(
                motion: LayerMotionConfig(speed: 1.35, movementRange: 45.0),
                rainDensity: 200,
                rainSpeed: 920.0,
                rainAngle: 0.14,
                particleCount: 95,
                particleSpeed: 40.0,
                particleColorHex: "#00e5ff",
                particleSize: 2.8
            ),
            camera: CameraLayerConfig(
                zoomAmplitude: 0.024,
                panAmplitudeX: 14.0,
                panAmplitudeY: 8.0,
                breathingPeriod: 16.0,
                mouseParallaxIntensity: 1.0
            )
        ),

        // 2. Rainy Tokyo Street
        LayeredWallpaperSpec(
            id: UUID(uuidString: "9A020000-0000-0000-0000-000000000002")!,
            name: "Rainy Tokyo Street",
            category: .city,
            description: "Rain-swept Shibuya alleyway with warm lantern glow, drifting pavement steam, and soothing droplet ripples.",
            background: BackgroundLayerConfig(
                motion: LayerMotionConfig(speed: 0.2, movementRange: 12.0),
                imagePath: resolvePresetImagePath(filename: "rainy_tokyo.jpg"),
                atmosphericColorHex: "#090d16",
                pulsePeriod: 7.0
            ),
            sky: SkyLayerConfig(
                motion: LayerMotionConfig(speed: 0.35, movementRange: 18.0),
                cloudSpeed: 12.0,
                cloudDensity: 0.55,
                starCount: 25,
                starTwinkleSpeed: 1.5,
                showMoon: false
            ),
            environment: EnvironmentLayerConfig(
                motion: LayerMotionConfig(speed: 0.7, movementRange: 28.0),
                foliageSwayAngle: 0.12,
                foliageSpeed: 1.8,
                fogSpeed: 14.0,
                fogDensity: 0.50,
                fogColorHex: "#64748b"
            ),
            lighting: LightingLayerConfig(
                motion: LayerMotionConfig(speed: 0.9, movementRange: 15.0),
                primaryNeonHex: "#f59e0b",
                secondaryNeonHex: "#0ea5e9",
                neonPulseSpeed: 2.2,
                reflectionIntensity: 0.80,
                lightRayAngle: 0.20,
                lightRaySpeed: 2.0
            ),
            foreground: ForegroundLayerConfig(
                motion: LayerMotionConfig(speed: 1.4, movementRange: 50.0),
                rainDensity: 260,
                rainSpeed: 1050.0,
                rainAngle: 0.18,
                particleCount: 60,
                particleSpeed: 25.0,
                particleColorHex: "#94a3b8",
                particleSize: 2.2
            ),
            camera: CameraLayerConfig(
                zoomAmplitude: 0.020,
                panAmplitudeX: 10.0,
                panAmplitudeY: 6.0,
                breathingPeriod: 14.0,
                mouseParallaxIntensity: 0.85
            )
        ),

        // 3. Space Galaxy
        LayeredWallpaperSpec(
            id: UUID(uuidString: "9A030000-0000-0000-0000-000000000003")!,
            name: "Space Galaxy",
            category: .scifi,
            description: "Deep cosmic spiral nebula with multi-colored twinkling stars, pulsating core flares, and floating quantum stardust.",
            background: BackgroundLayerConfig(
                motion: LayerMotionConfig(speed: 0.15, movementRange: 8.0),
                imagePath: resolvePresetImagePath(filename: "space_galaxy.jpg"),
                atmosphericColorHex: "#03000c",
                pulsePeriod: 12.0
            ),
            sky: SkyLayerConfig(
                motion: LayerMotionConfig(speed: 0.3, movementRange: 15.0),
                cloudSpeed: 8.0,
                cloudDensity: 0.25,
                starCount: 160,
                starTwinkleSpeed: 3.5,
                showMoon: false
            ),
            environment: EnvironmentLayerConfig(
                motion: LayerMotionConfig(speed: 0.5, movementRange: 20.0),
                foliageSwayAngle: 0.0,
                foliageSpeed: 0.0,
                fogSpeed: 10.0,
                fogDensity: 0.20,
                fogColorHex: "#8b5cf6"
            ),
            lighting: LightingLayerConfig(
                motion: LayerMotionConfig(speed: 0.8, movementRange: 12.0),
                primaryNeonHex: "#c084fc",
                secondaryNeonHex: "#38bdf8",
                neonPulseSpeed: 1.8,
                reflectionIntensity: 0.30,
                lightRayAngle: 0.70,
                lightRaySpeed: 1.5
            ),
            foreground: ForegroundLayerConfig(
                motion: LayerMotionConfig(speed: 1.1, movementRange: 35.0),
                rainDensity: 0,
                rainSpeed: 0.0,
                rainAngle: 0.0,
                particleCount: 140,
                particleSpeed: 18.0,
                particleColorHex: "#e879f9",
                particleSize: 3.2
            ),
            camera: CameraLayerConfig(
                zoomAmplitude: 0.035,
                panAmplitudeX: 16.0,
                panAmplitudeY: 10.0,
                breathingPeriod: 20.0,
                mouseParallaxIntensity: 1.2
            )
        ),

        // 4. Ocean / Aquarium
        LayeredWallpaperSpec(
            id: UUID(uuidString: "9A040000-0000-0000-0000-000000000004")!,
            name: "Ocean Aquarium",
            category: .nature,
            description: "Luminescent marine abyss with swaying coral reef, dancing sunbeams, floating turtles, and rising bubbles.",
            background: BackgroundLayerConfig(
                motion: LayerMotionConfig(speed: 0.2, movementRange: 10.0),
                imagePath: resolvePresetImagePath(filename: "ocean_aquarium.jpg"),
                atmosphericColorHex: "#021d30",
                pulsePeriod: 9.0
            ),
            sky: SkyLayerConfig(
                motion: LayerMotionConfig(speed: 0.3, movementRange: 14.0),
                cloudSpeed: 10.0,
                cloudDensity: 0.20,
                starCount: 0,
                starTwinkleSpeed: 0.0,
                showMoon: false
            ),
            environment: EnvironmentLayerConfig(
                motion: LayerMotionConfig(speed: 0.65, movementRange: 26.0),
                foliageSwayAngle: 0.16, // swaying sea kelp
                foliageSpeed: 1.4,
                fogSpeed: 12.0,
                fogDensity: 0.30,
                fogColorHex: "#06b6d4"
            ),
            lighting: LightingLayerConfig(
                motion: LayerMotionConfig(speed: 1.1, movementRange: 16.0),
                primaryNeonHex: "#22d3ee",
                secondaryNeonHex: "#f43f5e",
                neonPulseSpeed: 2.0,
                reflectionIntensity: 0.70,
                lightRayAngle: 0.15, // vertical surface caustics
                lightRaySpeed: 2.2
            ),
            foreground: ForegroundLayerConfig(
                motion: LayerMotionConfig(speed: 1.2, movementRange: 40.0),
                rainDensity: 0,
                rainSpeed: 0.0,
                rainAngle: 0.0,
                particleCount: 110, // rising sea bubbles & plankton
                particleSpeed: 45.0,
                particleColorHex: "#67e8f9",
                particleSize: 3.5
            ),
            camera: CameraLayerConfig(
                zoomAmplitude: 0.022,
                panAmplitudeX: 8.0,
                panAmplitudeY: 12.0, // vertical aquatic buoyancy
                breathingPeriod: 15.0,
                mouseParallaxIntensity: 0.9
            )
        ),

        // 5. Neon Abstract
        LayeredWallpaperSpec(
            id: UUID(uuidString: "9A050000-0000-0000-0000-000000000005")!,
            name: "Neon Abstract",
            category: .abstract,
            description: "Retro-futuristic synthwave wireframe with rotating glass polyhedra, electric laser waves, and iridescent reflections.",
            background: BackgroundLayerConfig(
                motion: LayerMotionConfig(speed: 0.3, movementRange: 16.0),
                imagePath: resolvePresetImagePath(filename: "neon_abstract.jpg"),
                atmosphericColorHex: "#0b001a",
                pulsePeriod: 5.0
            ),
            sky: SkyLayerConfig(
                motion: LayerMotionConfig(speed: 0.5, movementRange: 22.0),
                cloudSpeed: 15.0,
                cloudDensity: 0.20,
                starCount: 120,
                starTwinkleSpeed: 4.0,
                showMoon: true,
                moonNormalizedPos: CGPoint(x: 0.50, y: 0.22),
                moonGlowRadius: 150.0,
                moonPulseSpeed: 2.5
            ),
            environment: EnvironmentLayerConfig(
                motion: LayerMotionConfig(speed: 0.8, movementRange: 32.0),
                foliageSwayAngle: 0.25, // rotating polyhedra
                foliageSpeed: 2.0,
                fogSpeed: 22.0,
                fogDensity: 0.35,
                fogColorHex: "#d946ef"
            ),
            lighting: LightingLayerConfig(
                motion: LayerMotionConfig(speed: 1.3, movementRange: 22.0),
                primaryNeonHex: "#06b6d4",
                secondaryNeonHex: "#e11d48",
                neonPulseSpeed: 3.8,
                reflectionIntensity: 0.90,
                lightRayAngle: 0.50,
                lightRaySpeed: 4.0
            ),
            foreground: ForegroundLayerConfig(
                motion: LayerMotionConfig(speed: 1.5, movementRange: 55.0),
                rainDensity: 0,
                rainSpeed: 0.0,
                rainAngle: 0.0,
                particleCount: 130, // floating laser sparks
                particleSpeed: 50.0,
                particleColorHex: "#f0abfc",
                particleSize: 3.0
            ),
            camera: CameraLayerConfig(
                zoomAmplitude: 0.030,
                panAmplitudeX: 18.0,
                panAmplitudeY: 10.0,
                breathingPeriod: 12.0,
                mouseParallaxIntensity: 1.3
            )
        ),

        // 6. Mountain Sunrise
        LayeredWallpaperSpec(
            id: UUID(uuidString: "9A060000-0000-0000-0000-000000000006")!,
            name: "Mountain Sunrise",
            category: .nature,
            description: "Majestic alpine summits touched by golden dawn rays, rolling mountain valley mist, and wind-blown forest leaves.",
            background: BackgroundLayerConfig(
                motion: LayerMotionConfig(speed: 0.18, movementRange: 10.0),
                imagePath: resolvePresetImagePath(filename: "mountain_sunrise.jpg"),
                atmosphericColorHex: "#1a0f0a",
                pulsePeriod: 10.0
            ),
            sky: SkyLayerConfig(
                motion: LayerMotionConfig(speed: 0.35, movementRange: 16.0),
                cloudSpeed: 14.0,
                cloudDensity: 0.45,
                starCount: 30, // fading morning stars
                starTwinkleSpeed: 1.2,
                showMoon: false
            ),
            environment: EnvironmentLayerConfig(
                motion: LayerMotionConfig(speed: 0.65, movementRange: 25.0),
                foliageSwayAngle: 0.14, // pine trees swaying in morning breeze
                foliageSpeed: 1.3,
                fogSpeed: 15.0,
                fogDensity: 0.40,
                fogColorHex: "#fef08a" // golden dawn mist
            ),
            lighting: LightingLayerConfig(
                motion: LayerMotionConfig(speed: 0.9, movementRange: 14.0),
                primaryNeonHex: "#fbbf24", // golden hour sun
                secondaryNeonHex: "#f97316", // warm orange dawn
                neonPulseSpeed: 1.5,
                reflectionIntensity: 0.60,
                lightRayAngle: 0.40,
                lightRaySpeed: 1.8
            ),
            foreground: ForegroundLayerConfig(
                motion: LayerMotionConfig(speed: 1.25, movementRange: 42.0),
                rainDensity: 0,
                rainSpeed: 0.0,
                rainAngle: 0.0,
                particleCount: 80, // floating golden pollen / leaves
                particleSpeed: 28.0,
                particleColorHex: "#fef08a",
                particleSize: 2.6
            ),
            camera: CameraLayerConfig(
                zoomAmplitude: 0.020,
                panAmplitudeX: 12.0,
                panAmplitudeY: 6.0,
                breathingPeriod: 18.0,
                mouseParallaxIntensity: 0.8
            )
        )
    ]
}
