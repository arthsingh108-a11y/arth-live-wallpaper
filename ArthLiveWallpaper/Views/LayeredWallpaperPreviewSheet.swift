import SwiftUI
import AppKit

/// Comprehensive Live Wallpaper Preview Screen allowing real-time interactive 60 FPS previews,
/// orientation toggling (Landscape vs Portrait), independent layer parameter controls,
/// and direct desktop wallpaper registration and application.
public struct LayeredWallpaperPreviewSheet: View {
    @State public var spec: LayeredWallpaperSpec
    public let isActive: Bool
    public let onApplyWallpaper: (LayeredWallpaperSpec) -> Void
    public let onDismiss: () -> Void

    @State private var activeTab: LayerTab = .allLayers
    @State private var isPortraitMode: Bool = false
    @State private var showExportSuccess: Bool = false

    public enum LayerTab: String, CaseIterable, Identifiable {
        case allLayers = "Overview"
        case background = "Background"
        case sky = "Sky"
        case environment = "Environment"
        case lighting = "Lighting"
        case foreground = "Foreground"
        case camera = "Camera"

        public var id: String { rawValue }

        public var systemIcon: String {
            switch self {
            case .allLayers: return "slider.horizontal.3"
            case .background: return "photo.fill"
            case .sky: return "cloud.sun.fill"
            case .environment: return "leaf.fill"
            case .lighting: return "bolt.fill"
            case .foreground: return "drop.fill"
            case .camera: return "camera.fill"
            }
        }
    }

    public init(
        spec: LayeredWallpaperSpec,
        isActive: Bool,
        onApplyWallpaper: @escaping (LayeredWallpaperSpec) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self._spec = State(initialValue: spec)
        self.isActive = isActive
        self.onApplyWallpaper = onApplyWallpaper
        self.onDismiss = onDismiss
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Header Bar
            headerBar

            Divider()

            // Main Preview & Controls Split
            HSplitView {
                // Left: Real-Time 60 FPS Interactive Canvas
                previewCanvasArea
                    .frame(minWidth: 500)

                // Right: Layer Parameter Controls Inspector
                inspectorPanel
                    .frame(minWidth: 320, idealWidth: 360, maxWidth: 420)
            }

            Divider()

            // Bottom Action Footer
            footerBar
        }
        .frame(minWidth: 920, idealWidth: 1040, minHeight: 620, idealHeight: 700)
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles.tv.fill")
                .font(.system(size: 20))
                .foregroundColor(.cyan)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(spec.name)
                        .font(.title2.bold())
                        .foregroundColor(.primary)

                    Text("LIVE 60 FPS")
                        .font(.system(size: 10, weight: .black, design: .rounded))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.cyan.opacity(0.2))
                        .foregroundColor(.cyan)
                        .clipShape(Capsule())
                }

                Text(spec.description)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            // Orientation Preview Toggle
            Picker("Orientation", selection: $isPortraitMode) {
                Label("Desktop 16:9", systemImage: "display").tag(false)
                Label("Mobile 9:16", systemImage: "iphone").tag(true)
            }
            .pickerStyle(.segmented)
            .frame(width: 210)

            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Preview Canvas Area

    private var previewCanvasArea: some View {
        ZStack {
            Color.black

            // Canvas container with orientation sizing
            NativeLayeredCanvasRepresentable(spec: spec)
                .aspectRatio(isPortraitMode ? 9/16 : 16/9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )
                .shadow(color: .cyan.opacity(0.15), radius: 20, x: 0, y: 10)
                .padding(20)

            // Live Telemetry Badge
            VStack {
                HStack {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 7, height: 7)
                        Text("60 FPS • Metal Hardware Compositor • Mouse Parallax Active")
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.15), lineWidth: 1))
                    .padding(28)

                    Spacer()
                }
                Spacer()
            }
        }
    }

    // MARK: - Inspector Panel

    private var inspectorPanel: some View {
        VStack(spacing: 0) {
            // Layer Tab Picker
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(LayerTab.allCases) { tab in
                        Button {
                            activeTab = tab
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: tab.systemIcon)
                                Text(tab.rawValue)
                            }
                            .font(.system(size: 11, weight: activeTab == tab ? .bold : .regular))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(activeTab == tab ? Color.cyan.opacity(0.2) : Color.clear)
                            .foregroundColor(activeTab == tab ? .cyan : .secondary)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .background(Color(nsColor: .controlBackgroundColor).opacity(0.5))

            Divider()

            // Parameters ScrollView
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch activeTab {
                    case .allLayers:
                        overviewSection
                    case .background:
                        backgroundControls
                    case .sky:
                        skyControls
                    case .environment:
                        environmentControls
                    case .lighting:
                        lightingControls
                    case .foreground:
                        foregroundControls
                    case .camera:
                        cameraControls
                    }
                }
                .padding(16)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Layer Control Views

    private var overviewSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Layer Architecture")
                .font(.headline)
                .foregroundColor(.primary)

            layerStatusRow(title: "Layer 1: Background", desc: "Atmosphere & Deep Parallax", isEnabled: $spec.background.motion.isEnabled)
            layerStatusRow(title: "Layer 2: Sky", desc: "Clouds, Stars, Moon Glow", isEnabled: $spec.sky.motion.isEnabled)
            layerStatusRow(title: "Layer 3: Environment", desc: "Wind, Swaying Foliage, Fog", isEnabled: $spec.environment.motion.isEnabled)
            layerStatusRow(title: "Layer 4: Lighting", desc: "Neon Pulses, Specular Sheen", isEnabled: $spec.lighting.motion.isEnabled)
            layerStatusRow(title: "Layer 5: Foreground", desc: "Rain Drops & Floating Particles", isEnabled: $spec.foreground.motion.isEnabled)
            layerStatusRow(title: "Layer 6: Camera", desc: "Breathing Motion & Gyro Parallax", isEnabled: .constant(true))
        }
    }

    private func layerStatusRow(title: String, desc: String, isEnabled: Binding<Bool>) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                Text(desc)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            Spacer()
            Toggle("", isOn: isEnabled)
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .padding(10)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var backgroundControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Layer 1: Background Settings")
                .font(.headline)

            parameterSlider(label: "Parallax Speed", value: $spec.background.motion.speed, range: 0.1...2.0, unit: "x")
            parameterSlider(label: "Parallax Movement Range", value: $spec.background.motion.movementRange, range: 0.0...40.0, unit: "px")
            parameterSlider(label: "Atmospheric Pulse Period", value: $spec.background.pulsePeriod, range: 2.0...20.0, unit: "s")
        }
    }

    private var skyControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Layer 2: Sky Settings")
                .font(.headline)

            parameterSlider(label: "Cloud Speed", value: $spec.sky.cloudSpeed, range: 2.0...40.0, unit: "px/s")
            parameterSlider(label: "Cloud Density", value: $spec.sky.cloudDensity, range: 0.0...1.0, unit: "")
            parameterIntSlider(label: "Star Count", value: $spec.sky.starCount, range: 0...200)
            parameterSlider(label: "Star Twinkle Frequency", value: $spec.sky.starTwinkleSpeed, range: 0.5...5.0, unit: "x")

            Toggle("Show Moon / Celestial Orb", isOn: $spec.sky.showMoon)
                .font(.system(size: 12, weight: .medium))

            if spec.sky.showMoon {
                parameterSlider(label: "Moon Glow Radius", value: $spec.sky.moonGlowRadius, range: 40.0...200.0, unit: "px")
                parameterSlider(label: "Moon Pulse Period", value: $spec.sky.moonPulseSpeed, range: 1.0...8.0, unit: "s")
            }
        }
    }

    private var environmentControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Layer 3: Environment Settings")
                .font(.headline)

            parameterSlider(label: "Foliage Sway Angle", value: $spec.environment.foliageSwayAngle, range: 0.0...0.3, unit: "rad")
            parameterSlider(label: "Foliage Wind Speed", value: $spec.environment.foliageSpeed, range: 0.2...3.0, unit: "x")
            parameterSlider(label: "Fog Drift Speed", value: $spec.environment.fogSpeed, range: 5.0...50.0, unit: "px/s")
            parameterSlider(label: "Fog Density", value: $spec.environment.fogDensity, range: 0.0...1.0, unit: "")
        }
    }

    private var lightingControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Layer 4: Lighting Settings")
                .font(.headline)

            parameterSlider(label: "Neon Pulse Frequency", value: $spec.lighting.neonPulseSpeed, range: 0.5...6.0, unit: "Hz")
            parameterSlider(label: "Reflection Sheen Intensity", value: $spec.lighting.reflectionIntensity, range: 0.0...1.0, unit: "")
            parameterSlider(label: "Light Ray Drift Speed", value: $spec.lighting.lightRaySpeed, range: 0.5...5.0, unit: "x")
        }
    }

    private var foregroundControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Layer 5: Foreground Settings")
                .font(.headline)

            parameterIntSlider(label: "Rain Density", value: $spec.foreground.rainDensity, range: 0...400)
            parameterSlider(label: "Rain Droplet Speed", value: $spec.foreground.rainSpeed, range: 400.0...1400.0, unit: "px/s")
            parameterIntSlider(label: "Floating Particles / Embers", value: $spec.foreground.particleCount, range: 0...200)
            parameterSlider(label: "Particle Float Speed", value: $spec.foreground.particleSpeed, range: 10.0...80.0, unit: "px/s")
            parameterSlider(label: "Particle Size", value: $spec.foreground.particleSize, range: 1.0...6.0, unit: "px")
        }
    }

    private var cameraControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Layer 6: Camera & Depth Settings")
                .font(.headline)

            parameterSlider(label: "Breathing Zoom Amplitude", value: $spec.camera.zoomAmplitude, range: 0.005...0.06, unit: "")
            parameterSlider(label: "Pan Drift Range", value: $spec.camera.panAmplitudeX, range: 2.0...30.0, unit: "px")
            parameterSlider(label: "Breathing Period", value: $spec.camera.breathingPeriod, range: 6.0...30.0, unit: "s")
            parameterSlider(label: "Mouse Parallax Intensity", value: $spec.camera.mouseParallaxIntensity, range: 0.0...2.5, unit: "x")
        }
    }

    private func parameterSlider(label: String, value: Binding<Double>, range: ClosedRange<Double>, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.primary)
                Spacer()
                Text("\(String(format: "%.2f", value.wrappedValue)) \(unit)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.secondary)
            }
            Slider(value: value, in: range)
        }
    }

    private func parameterIntSlider(label: String, value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.primary)
                Spacer()
                Text("\(value.wrappedValue)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.secondary)
            }
            Slider(
                value: Binding(
                    get: { Double(value.wrappedValue) },
                    set: { value.wrappedValue = Int($0) }
                ),
                in: Double(range.lowerBound)...Double(range.upperBound)
            )
        }
    }

    // MARK: - Footer Bar

    private var footerBar: some View {
        HStack(spacing: 12) {
            // Export / Save Custom Preset
            Button {
                exportPreset()
            } label: {
                Label("Export Preset (.json)", systemImage: "square.and.arrow.up")
                    .font(.system(size: 12))
            }
            .buttonStyle(.bordered)

            // Reset to Defaults
            Button {
                if let original = LayeredWallpaperPresets.all.first(where: { $0.id == spec.id }) {
                    self.spec = original
                }
            } label: {
                Text("Reset Defaults")
                    .font(.system(size: 12))
            }
            .buttonStyle(.bordered)

            Spacer()

            Button {
                onDismiss()
            } label: {
                Text("Close")
            }
            .keyboardShortcut(.cancelAction)

            // Apply Wallpaper Button
            Button {
                onApplyWallpaper(spec)
                onDismiss()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: isActive ? "checkmark.circle.fill" : "play.desktopcomputer")
                    Text(isActive ? "Currently Applied Wallpaper" : "Apply as Live Wallpaper")
                        .font(.system(size: 14, weight: .bold))
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
            }
            .buttonStyle(.borderedProminent)
            .tint(isActive ? .green : .cyan)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func exportPreset() {
        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.json]
        savePanel.nameFieldStringValue = "\(spec.name.replacingOccurrences(of: " ", with: "_").lowercased())_wallpaper.json"
        savePanel.begin { response in
            if response == .OK, let url = savePanel.url {
                WallpaperManager.shared.exportLayeredWallpaper(spec, to: url)
            }
        }
    }
}

/// AppKit NSViewRepresentable hosting the high-performance LayeredWallpaperCanvasView.
public struct NativeLayeredCanvasRepresentable: NSViewRepresentable {
    public let spec: LayeredWallpaperSpec

    public init(spec: LayeredWallpaperSpec) {
        self.spec = spec
    }

    public func makeNSView(context: Context) -> LayeredWallpaperCanvasView {
        let view = LayeredWallpaperCanvasView(spec: spec)
        view.resumeAnimations()
        return view
    }

    public func updateNSView(_ nsView: LayeredWallpaperCanvasView, context: Context) {
        nsView.spec = spec
    }
}
