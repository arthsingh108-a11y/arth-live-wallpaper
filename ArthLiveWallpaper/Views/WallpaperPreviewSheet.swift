import SwiftUI
import AVKit

/// Modal sheet for previewing video wallpapers with playback controls and metadata.
public struct WallpaperPreviewSheet: View {
    public let wallpaper: Wallpaper
    public let isActive: Bool
    public let onSetWallpaper: () -> Void
    public var onSetLockScreen: (() -> Void)? = nil
    public let onDismiss: () -> Void

    @State private var player: AVQueuePlayer?
    @State private var looper: AVPlayerLooper?
    @State private var isMuted: Bool = true

    public var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(wallpaper.name)
                        .font(.title2.bold())
                        .foregroundColor(.primary)

                    HStack(spacing: 8) {
                        Label(wallpaper.category.displayName, systemImage: wallpaper.category.systemIconName)
                        Text("•")
                        Text(wallpaper.formattedResolution)
                        Text("•")
                        Text(wallpaper.formattedFileSize)
                    }
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                }

                Spacer()

                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title2)
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding()
            .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            // Video Player
            ZStack {
                Color.black

                if let player = player {
                    NativeVideoPlayerView(player: player)
                        .onAppear {
                            player.play()
                        }
                } else {
                    ProgressView("Loading Media...")
                        .foregroundColor(.white)
                }
            }
            .frame(minWidth: 640, minHeight: 400)

            Divider()

            // Action Footer
            HStack {
                Button {
                    isMuted.toggle()
                    player?.isMuted = isMuted
                } label: {
                    Label(isMuted ? "Unmute" : "Mute", systemImage: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                }
                .buttonStyle(.bordered)

                Spacer()

                Button {
                    onDismiss()
                } label: {
                    Text("Close")
                }
                .keyboardShortcut(.cancelAction)

                Button {
                    onSetLockScreen?()
                } label: {
                    Label("Set Lock Screen", systemImage: "lock.desktopcomputer")
                }
                .buttonStyle(.bordered)

                Button {
                    onSetWallpaper()
                    onDismiss()
                } label: {
                    Label(isActive ? "Currently Active Wallpaper" : "Set as Active Wallpaper",
                          systemImage: isActive ? "checkmark.circle.fill" : "play.desktopcomputer")
                        .font(.system(size: 14, weight: .semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(isActive ? .green : .accentColor)
                .disabled(isActive)
            }
            .padding()
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(minWidth: 720, minHeight: 520)
        .onAppear {
            self.isMuted = SettingsManager.shared.muteByDefault
            setupPlayer()
        }
        .onDisappear {
            player?.pause()
            player = nil
            looper = nil
        }
    }

    private func setupPlayer() {
        let mediaURL = StorageService.shared.resolveURL(for: wallpaper.relativeFilePath)
        guard FileManager.default.fileExists(atPath: mediaURL.path) else { return }

        let queuePlayer = AVQueuePlayer()
        queuePlayer.isMuted = isMuted
        queuePlayer.volume = isMuted ? 0.0 : 1.0
        let playerItem = AVPlayerItem(url: mediaURL)
        let playerLooper = AVPlayerLooper(player: queuePlayer, templateItem: playerItem)

        self.looper = playerLooper
        self.player = queuePlayer
        queuePlayer.play()
    }
}

/// Rock-solid AppKit AVPlayerView bridge that avoids the _AVKit_SwiftUI runtime metadata crash.
public struct NativeVideoPlayerView: NSViewRepresentable {
    public let player: AVPlayer?

    public init(player: AVPlayer?) {
        self.player = player
    }

    public func makeNSView(context: Context) -> AVPlayerView {
        let playerView = AVPlayerView()
        playerView.controlsStyle = .none
        playerView.player = player
        playerView.showsFullScreenToggleButton = false
        playerView.showsSharingServiceButton = false
        return playerView
    }

    public func updateNSView(_ nsView: AVPlayerView, context: Context) {
        if nsView.player !== player {
            nsView.player = player
        }
    }
}
