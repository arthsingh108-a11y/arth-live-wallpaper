import SwiftUI
import AppKit

/// Card view representing a multi-layered procedural animated wallpaper in the gallery.
public struct LayeredWallpaperCardView: View {
    public let spec: LayeredWallpaperSpec
    public let isActive: Bool
    public var isFavorite: Bool
    public let onPreview: () -> Void
    public let onApply: () -> Void
    public var onToggleFavorite: (() -> Void)?

    @State private var isHovered: Bool = false
    @State private var thumbnailImage: NSImage?

    public init(
        spec: LayeredWallpaperSpec,
        isActive: Bool,
        isFavorite: Bool = false,
        onPreview: @escaping () -> Void,
        onApply: @escaping () -> Void,
        onToggleFavorite: (() -> Void)? = nil
    ) {
        self.spec = spec
        self.isActive = isActive
        self.isFavorite = isFavorite
        self.onPreview = onPreview
        self.onApply = onApply
        self.onToggleFavorite = onToggleFavorite
    }

    private var strokeColor: Color {
        if isActive {
            return Color.green.opacity(0.6)
        } else if isHovered {
            return Color.cyan.opacity(0.4)
        } else {
            return Color.white.opacity(0.06)
        }
    }

    private var strokeWidth: CGFloat {
        isActive ? 1.5 : 1.0
    }

    private var cardBgColor: Color {
        Color(nsColor: .controlBackgroundColor).opacity(isHovered ? 0.8 : 0.4)
    }

    private var shadowColor: Color {
        isActive ? Color.green.opacity(0.12) : Color.black.opacity(0.1)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            thumbnailSection
            infoSection
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(cardBgColor)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(strokeColor, lineWidth: strokeWidth)
        )
        .shadow(color: shadowColor, radius: 8, x: 0, y: 3)
        .onAppear {
            loadThumbnail()
        }
    }

    // MARK: - Thumbnail Section

    @ViewBuilder
    private var thumbnailSection: some View {
        ZStack(alignment: .topTrailing) {
            ZStack {
                imageContent
                if isHovered {
                    hoverControls
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            if isFavorite {
                HStack {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 11, weight: .black))
                        .foregroundColor(.red)
                        .padding(5)
                        .background(.ultraThinMaterial, in: Circle())
                        .shadow(radius: 2)
                    Spacer()
                }
                .padding(8)
            }

            engineBadge
            if isActive {
                activeBadge
            }
        }
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.18)) {
                isHovered = hovering
            }
        }
    }

    @ViewBuilder
    private var imageContent: some View {
        if let image = thumbnailImage {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(16/9, contentMode: .fill)
                .clipped()
        } else {
            Rectangle()
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.8))
                .aspectRatio(16/9, contentMode: .fit)
                .overlay(ProgressView().scaleEffect(0.8))
        }
    }

    @ViewBuilder
    private var hoverControls: some View {
        ZStack {
            Color.black.opacity(0.4)

            HStack(spacing: 10) {
                if let onToggleFavorite = onToggleFavorite {
                    Button {
                        onToggleFavorite()
                    } label: {
                        Image(systemName: isFavorite ? "heart.fill" : "heart")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(isFavorite ? .red : .white)
                            .frame(width: 36, height: 36)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help(isFavorite ? "Remove from Favorites" : "Add to Favorites")
                }

                Button {
                    onPreview()
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 36, height: 36)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .buttonStyle(.plain)
                .help("Preview & Customize Layers")

                Button {
                    onApply()
                } label: {
                    Image(systemName: isActive ? "checkmark.circle.fill" : "play.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(isActive ? .green : .white)
                        .frame(width: 36, height: 36)
                        .background(isActive ? Color.green.opacity(0.3) : Color.cyan, in: Circle())
                }
                .buttonStyle(.plain)
                .help(isActive ? "Currently Applied" : "Apply as Live Wallpaper")
            }
        }
        .transition(.opacity)
    }

    @ViewBuilder
    private var engineBadge: some View {
        VStack {
            HStack {
                HStack(spacing: 4) {
                    Circle()
                        .fill(Color.cyan)
                        .frame(width: 5, height: 5)
                    Text("60 FPS • 6 LAYERS")
                        .font(.system(size: 9, weight: .black, design: .rounded))
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color.cyan.opacity(0.4), lineWidth: 1))
                .padding(8)

                Spacer()
            }
            Spacer()
        }
    }

    @ViewBuilder
    private var activeBadge: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(Color.green)
                .frame(width: 6, height: 6)
            Text("ACTIVE")
                .font(.system(size: 9, weight: .black, design: .rounded))
                .foregroundColor(.white)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.green.opacity(0.85), in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.4), lineWidth: 1))
        .padding(8)
    }

    // MARK: - Info Section

    @ViewBuilder
    private var infoSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(spec.name)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                    .lineLimit(1)

                Spacer()

                Label(spec.category.displayName, systemImage: spec.category.systemIconName)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.secondary)
            }

            Text(spec.description)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .lineLimit(2)
                .frame(height: 28, alignment: .topLeading)

            HStack(spacing: 8) {
                Button {
                    onPreview()
                } label: {
                    Label("Preview & Adjust", systemImage: "slider.horizontal.3")
                        .font(.system(size: 11, weight: .medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button {
                    onApply()
                } label: {
                    Label(isActive ? "Active" : "Apply", systemImage: isActive ? "checkmark" : "play.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(isActive ? .green : .cyan)
                .controlSize(.small)
            }
            .padding(.top, 4)
        }
    }

    private func loadThumbnail() {
        let path = spec.background.imagePath
        if FileManager.default.fileExists(atPath: path), let img = NSImage(contentsOfFile: path) {
            self.thumbnailImage = img
        }
    }
}
