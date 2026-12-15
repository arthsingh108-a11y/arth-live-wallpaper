import AppKit
import AVFoundation
import Combine

/// Custom NSView hosting an AVPlayerLayer directly as its primary backing layer.
/// Operates in non-opaque transparent mode to guarantee that neither black flashes
/// nor blank rectangle artifacts are drawn during window re-compositing.
public final class WallpaperPlayerView: NSView {
    public override var isOpaque: Bool { false }

    public override func makeBackingLayer() -> CALayer {
        let layer = AVPlayerLayer()
        layer.backgroundColor = NSColor.clear.cgColor
        layer.videoGravity = .resizeAspectFill
        layer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        return layer
    }

    public var playerLayer: AVPlayerLayer? {
        layer as? AVPlayerLayer
    }

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        self.wantsLayer = true
        self.layer?.backgroundColor = NSColor.clear.cgColor
        self.layerContentsRedrawPolicy = .onSetNeedsDisplay
        self.autoresizingMask = [.width, .height]
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer?.frame = bounds
        CATransaction.commit()
    }

    public func attachPlayer(_ player: AVQueuePlayer, gravity: AVLayerVideoGravity) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let playerLayer = playerLayer {
            playerLayer.player = player
            playerLayer.videoGravity = gravity
            playerLayer.frame = bounds
            playerLayer.backgroundColor = NSColor.clear.cgColor
        }
        CATransaction.commit()
    }

    public func updateGravity(_ gravity: AVLayerVideoGravity) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer?.videoGravity = gravity
        CATransaction.commit()
    }

    public func detachPlayer() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer?.player = nil
        playerLayer?.backgroundColor = NSColor.clear.cgColor
        CATransaction.commit()
    }
}

/// Borderless desktop window subclass configured to remain locked directly beneath desktop icons
/// on the native macOS desktop level.
/// Guarantees:
/// 1. Sits at kCGDesktopWindowLevel behind Finder icons and normal applications.
/// 2. Overrides constrainFrameRect to cover the complete display without border clipping.
/// 3. Transparent clear background (never black) so that native desktop is never occluded.
/// 4. Click pass-through (ignoresMouseEvents = true).
/// 5. Global mouse parallax tracking and desktop widgets HUD overlay.
public final class DesktopWallpaperWindow: NSWindow {
    public var displayID: CGDirectDisplayID
    private let rootContainer = NSView()
    private let wallpaperContainer = NSView()
    private var playerView: WallpaperPlayerView
    private var layeredCanvasView: LayeredWallpaperCanvasView?
    private let leavesOverlayView = AutumnLeavesOverlayView(settingsManager: .shared)
    private let hudView: DesktopHUDView
    private var mouseTrackingTimer: Timer?
    private var cancellables = Set<AnyCancellable>()

    public init(screen: NSScreen, displayID: CGDirectDisplayID) {
        self.displayID = displayID
        let contentRect = CGRect(origin: .zero, size: screen.frame.size)
        self.playerView = WallpaperPlayerView(frame: contentRect)
        self.hudView = DesktopHUDView(settingsManager: .shared)

        super.init(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )

        configureDesktopWindow()
    }

    public override init(
        contentRect: NSRect,
        styleMask style: NSWindow.StyleMask,
        backing backingStoreType: NSWindow.BackingStoreType,
        defer flag: Bool
    ) {
        self.displayID = 0
        let zeroOriginRect = CGRect(origin: .zero, size: contentRect.size)
        self.playerView = WallpaperPlayerView(frame: zeroOriginRect)
        self.hudView = DesktopHUDView(settingsManager: .shared)
        super.init(contentRect: contentRect, styleMask: [.borderless], backing: backingStoreType, defer: flag)
        configureDesktopWindow()
    }

    private func configureDesktopWindow() {
        // Desktop window level: sits directly beneath Finder desktop icons and above system wallpaper
        let desktopLevel = Int(CGWindowLevelForKey(.desktopIconWindow)) - 1
        self.level = NSWindow.Level(rawValue: desktopLevel)

        // Behaviors: visible on all Spaces, stationary, excluded from window cycling & Mission Control
        self.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]

        // Pass-through interaction and visual properties
        self.ignoresMouseEvents = true
        self.hasShadow = false
        self.isOpaque = false
        self.backgroundColor = .clear
        self.isReleasedWhenClosed = false

        // Root View Structure
        rootContainer.frame = CGRect(origin: .zero, size: self.frame.size)
        rootContainer.autoresizingMask = [.width, .height]
        rootContainer.wantsLayer = true
        rootContainer.layer?.backgroundColor = NSColor.clear.cgColor

        wallpaperContainer.frame = rootContainer.bounds
        wallpaperContainer.autoresizingMask = [.width, .height]
        wallpaperContainer.wantsLayer = true
        wallpaperContainer.layer?.backgroundColor = NSColor.clear.cgColor

        leavesOverlayView.frame = rootContainer.bounds
        leavesOverlayView.autoresizingMask = [.width, .height]

        rootContainer.addSubview(wallpaperContainer)
        rootContainer.addSubview(leavesOverlayView)
        rootContainer.addSubview(hudView)

        self.contentView = rootContainer

        setupObservers()
    }

    private func setupObservers() {
        NotificationCenter.default.publisher(for: NSNotification.Name("DesktopHUDSettingsChanged"))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self else { return }
                self.hudView.applySettings()
                self.hudView.reposition(in: self.rootContainer.bounds, position: SettingsManager.shared.hudPosition)
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: NSNotification.Name("AutumnLeavesSettingsChanged"))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self else { return }
                self.leavesOverlayView.applySettings()
            }
            .store(in: &cancellables)
    }

    /// Prevent AppKit from insetting or shrinking the window frame for rounded corners or safe areas.
    /// Ensures 100% full-display edge-to-edge coverage.
    public override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    public override var canBecomeKey: Bool { false }
    public override var canBecomeMain: Bool { false }

    public func showWallpaper() {
        self.orderFrontRegardless()
        hudView.reposition(in: rootContainer.bounds, position: SettingsManager.shared.hudPosition)
        leavesOverlayView.applySettings()
    }

    public func attachPlayer(_ player: AVQueuePlayer, gravity: AVLayerVideoGravity) {
        stopMouseTracking()
        if let canvas = layeredCanvasView {
            canvas.pauseAnimations()
            canvas.removeFromSuperview()
            layeredCanvasView = nil
        }
        wallpaperContainer.subviews.forEach { $0.removeFromSuperview() }
        playerView.frame = wallpaperContainer.bounds
        playerView.autoresizingMask = [.width, .height]
        wallpaperContainer.addSubview(playerView)
        playerView.attachPlayer(player, gravity: gravity)
        showWallpaper()
    }

    public func attachLayeredWallpaper(_ spec: LayeredWallpaperSpec) {
        playerView.detachPlayer()
        playerView.removeFromSuperview()

        wallpaperContainer.subviews.forEach { $0.removeFromSuperview() }
        let targetFrame = wallpaperContainer.bounds
        let canvas = LayeredWallpaperCanvasView(spec: spec, frame: targetFrame)
        canvas.autoresizingMask = [.width, .height]
        wallpaperContainer.addSubview(canvas)
        self.layeredCanvasView = canvas
        canvas.resumeAnimations()

        startMouseTracking()
        showWallpaper()
    }

    // MARK: - Global Mouse Parallax Tracking
    private func startMouseTracking() {
        stopMouseTracking()
        guard SettingsManager.shared.mouseParallaxEnabled else { return }

        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self = self else { return }
                guard let canvas = self.layeredCanvasView, !canvas.isPaused else { return }
                let globalMouse = NSEvent.mouseLocation
                canvas.updateMouseOffset(screenLocation: globalMouse, screenBounds: self.frame)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.mouseTrackingTimer = timer
    }

    private func stopMouseTracking() {
        mouseTrackingTimer?.invalidate()
        mouseTrackingTimer = nil
    }

    public func pause() {
        playerView.playerLayer?.player?.pause()
        layeredCanvasView?.pauseAnimations()
        stopMouseTracking()
    }

    public func resume() {
        playerView.playerLayer?.player?.playImmediately(atRate: 1.0)
        layeredCanvasView?.resumeAnimations()
        if layeredCanvasView != nil {
            startMouseTracking()
        }
    }

    public func updateGravity(_ gravity: AVLayerVideoGravity) {
        playerView.updateGravity(gravity)
    }

    public func updateFrame(_ newFrame: CGRect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.setFrame(newFrame, display: true)
        self.rootContainer.frame = CGRect(origin: .zero, size: newFrame.size)
        self.wallpaperContainer.frame = rootContainer.bounds
        self.playerView.frame = wallpaperContainer.bounds
        self.playerView.playerLayer?.frame = wallpaperContainer.bounds
        self.layeredCanvasView?.frame = wallpaperContainer.bounds
        self.hudView.reposition(in: rootContainer.bounds, position: SettingsManager.shared.hudPosition)
        CATransaction.commit()
    }

    public func detachPlayer() {
        playerView.detachPlayer()
    }

    public func detachAll() {
        stopMouseTracking()
        playerView.detachPlayer()
        layeredCanvasView?.pauseAnimations()
        layeredCanvasView?.removeFromSuperview()
        layeredCanvasView = nil
        hudView.removeFromSuperview()
        self.orderOut(nil)
        self.close()
    }
}
