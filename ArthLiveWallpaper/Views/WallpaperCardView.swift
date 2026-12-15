import SwiftUI
import AppKit

/// Card view representing a wallpaper in the library grid.
public struct WallpaperCardView: View {
    public let wallpaper: Wallpaper
    public let isActive: Bool
    public let isMissing: Bool
    public let onSelect: () -> Void
    public let onPreview: () -> Void
    public let onSetWallpaper: () -> Void
    public var onSetLockScreen: (() -> Void)? = nil
    public var onToggleFavorite: (() -> Void)? = nil
    public let onDelete: () -> Void
    public let onRename: (String) -> Void
    public let onCategoryChange: (WallpaperCategory) -> Void

    @State private var isHovered: Bool = false
    @State private var thumbnailImage: NSImage?
    @State private var isRenaming: Bool = false
    @State private var newName: String = ""

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Thumbnail Area
            ZStack(alignment: .topTrailing) {
                ZStack {
                    if let image = thumbnailImage {
                        Image(nsImage: image)
                            .resizable()
                            .aspectRatio(16/9, contentMode: .fill)
                            .clipped()
                    } else {
                        Rectangle()
                            .fill(Color(nsColor: .controlBackgroundColor).opacity(0.8))
                            .aspectRatio(16/9, contentMode: .fit)
                            .overlay {
                                ProgressView()
                                    .scaleEffect(0.8)
                            }
                    }

                    // Hover Quick Action Overlay
                    if isHovered && !isMissing {
                        Color.black.opacity(0.4)
                            .transition(.opacity)

                        HStack(spacing: 10) {
                            if let onToggleFavorite = onToggleFavorite {
                                Button {
                                    onToggleFavorite()
                                } label: {
                                    Image(systemName: wallpaper.isFavorite ? "heart.fill" : "heart")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(wallpaper.isFavorite ? .red : .white)
                                        .frame(width: 32, height: 32)
                                        .background(.ultraThinMaterial, in: Circle())
                                }
                                .buttonStyle(.plain)
                                .help(wallpaper.isFavorite ? "Remove Favorite" : "Add to Favorites")
                            }

                            Button {
                                onPreview()
                            } label: {
                                Image(systemName: "eye.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(.white)
                                    .frame(width: 32, height: 32)
                                    .background(.ultraThinMaterial, in: Circle())
                            }
                            .buttonStyle(.plain)
                            .help("Preview Wallpaper")

                            Button {
                                onSetWallpaper()
                            } label: {
                                Image(systemName: isActive ? "checkmark.circle.fill" : "play.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(isActive ? .green : .white)
                                    .frame(width: 32, height: 32)
                                    .background(isActive ? Color.green.opacity(0.2) : Color.accentColor, in: Circle())
                            }
                            .buttonStyle(.plain)
                            .help(isActive ? "Active Wallpaper" : "Set as Active Wallpaper")
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                // Favorite Badge (Top Leading)
                if wallpaper.isFavorite {
                    HStack {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 10, weight: .black))
                            .foregroundColor(.red)
                            .padding(5)
                            .background(.ultraThinMaterial, in: Circle())
                            .shadow(radius: 2)
                        Spacer()
                    }
                    .padding(8)
                }

                // Active Badge
                if isActive {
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
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(
                        Capsule().stroke(Color.green.opacity(0.6), lineWidth: 1)
                    )
                    .padding(8)
                }

                // Missing File Badge
                if isMissing {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 9))
                            .foregroundColor(.yellow)
                        Text("MISSING")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.red.opacity(0.85), in: Capsule())
                    .padding(8)
                }

                // Duration Tag
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Text(wallpaper.formattedDuration)
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundColor(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 4))
                            .padding(6)
                    }
                }
            }
            .aspectRatio(16/9, contentMode: .fit)

            // Wallpaper Info Footer
            VStack(alignment: .leading, spacing: 3) {
                if isRenaming {
                    TextField("Name", text: $newName, onCommit: {
                        onRename(newName)
                        isRenaming = false
                    })
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 13, weight: .semibold))
                } else {
                    Text(wallpaper.name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                }

                HStack {
                    Label(wallpaper.category.displayName, systemImage: wallpaper.category.systemIconName)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)

                    Spacer()

                    Text(wallpaper.formattedResolution)
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundColor(.secondary)
                }

                // Dedicated Card Actions (Set Wallpaper & Delete)
                HStack(spacing: 8) {
                    Button {
                        onSetWallpaper()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: isActive ? "checkmark.circle.fill" : "play.desktopcomputer")
                                .font(.system(size: 10, weight: .bold))
                            Text(isActive ? "ACTIVE" : "SET LIVE WALLPAPER")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(isActive ? .green : .accentColor)
                    .disabled(isActive || isMissing)

                    Button {
                        onDelete()
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.bordered)
                    .help("Delete from Library")
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 2)
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isHovered ? Color(nsColor: .controlBackgroundColor).opacity(0.7) : Color(nsColor: .windowBackgroundColor).opacity(0.4))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isActive ? Color.accentColor : (isHovered ? Color.white.opacity(0.15) : Color.clear), lineWidth: isActive ? 2 : 1)
        )
        .scaleEffect(isHovered ? 1.02 : 1.0)
        .animation(.spring(response: 0.25, dampingFraction: 0.75), value: isHovered)
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture {
            onPreview()
        }
        .task(id: wallpaper.thumbnailPath) {
            loadThumbnail()
        }
        .contextMenu {
            Button {
                onSetWallpaper()
            } label: {
                Label(isActive ? "Currently Active" : "Set as Active Wallpaper", systemImage: isActive ? "checkmark" : "play.fill")
            }
            .disabled(isActive || isMissing)

            Button {
                onSetLockScreen?()
            } label: {
                Label("Set as Lock Screen Wallpaper", systemImage: "lock.desktopcomputer")
            }
            .disabled(isMissing)

            Button {
                onPreview()
            } label: {
                Label("Preview Media", systemImage: "eye")
            }

            Divider()

            Menu("Category") {
                ForEach(WallpaperCategory.allCases.filter { $0 != .all }) { category in
                    Button {
                        onCategoryChange(category)
                    } label: {
                        HStack {
                            Text(category.displayName)
                            if wallpaper.category == category {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }

            Button {
                newName = wallpaper.name
                isRenaming = true
            } label: {
                Label("Rename", systemImage: "pencil")
            }

            Button {
                revealInFinder()
            } label: {
                Label("Reveal in Finder", systemImage: "folder")
            }

            Divider()

            Button(role: .destructive) {
                onDelete()
            } label: {
                Label("Delete from Library", systemImage: "trash")
            }
        }
    }

    private func loadThumbnail() {
        let fullURL = StorageService.shared.resolveURL(for: wallpaper.thumbnailPath)
        Task.detached(priority: .userInitiated) {
            if let data = try? Data(contentsOf: fullURL) {
                await MainActor.run {
                    self.thumbnailImage = NSImage(data: data)
                }
            }
        }
    }

    private func revealInFinder() {
        let fullURL = StorageService.shared.resolveURL(for: wallpaper.relativeFilePath)
        NSWorkspace.shared.activateFileViewerSelecting([fullURL])
    }
}
