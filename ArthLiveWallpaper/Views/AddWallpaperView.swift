import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// View providing drag-and-drop import and file-browser selection for videos and GIFs.
public struct AddWallpaperView: View {
    @ObservedObject var wallpaperManager: WallpaperManager
    @State private var selectedCategory: WallpaperCategory = .nature
    @State private var isTargeted: Bool = false

    public var body: some View {
        VStack(spacing: 24) {
            // Header
            VStack(spacing: 6) {
                Text("Add Live Wallpaper")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)

                Text("Import local MP4, MOV, M4V videos or animated GIFs to loop on your desktop.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.top, 24)

            // Category Selection for Import
            HStack(spacing: 12) {
                Text("Default Category:")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.secondary)

                Picker("", selection: $selectedCategory) {
                    ForEach(WallpaperCategory.allCases.filter { $0 != .all }) { category in
                        Label(category.displayName, systemImage: category.systemIconName)
                            .tag(category)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 160)
            }

            // Drop Zone Area
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(
                        isTargeted ? Color.accentColor : Color.secondary.opacity(0.3),
                        style: StrokeStyle(lineWidth: isTargeted ? 2.5 : 1.5, dash: [8])
                    )
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(isTargeted ? Color.accentColor.opacity(0.08) : Color(nsColor: .controlBackgroundColor).opacity(0.3))
                    )

                VStack(spacing: 16) {
                    if wallpaperManager.isImporting {
                        VStack(spacing: 12) {
                            ProgressView(value: wallpaperManager.importProgress) {
                                Text("Importing & Processing Media...")
                                    .font(.headline)
                            }
                            .progressViewStyle(.linear)
                            .frame(maxWidth: 280)

                            Text("Generating thumbnails & optimizing video stream")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    } else {
                        Image(systemName: isTargeted ? "arrow.down.doc.fill" : "square.and.arrow.down.fill")
                            .font(.system(size: 46))
                            .foregroundColor(isTargeted ? .accentColor : .secondary)
                            .scaleEffect(isTargeted ? 1.15 : 1.0)
                            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isTargeted)

                        VStack(spacing: 4) {
                            Text("Drag & Drop Video or GIF Files Here")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.primary)

                            Text("Supports MP4, MOV, M4V, and GIF (up to 4K / 60 FPS)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }

                        Button {
                            showOpenPanel()
                        } label: {
                            Label("Browse Files...", systemImage: "plus.folder.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    }
                }
                .padding(40)
            }
            .frame(maxWidth: 580, minHeight: 260)
            .padding(.horizontal, 24)
            .onDrop(of: [.movie, .quickTimeMovie, .mpeg4Movie, .gif, .fileURL], isTargeted: $isTargeted) { providers in
                handleDroppedProviders(providers)
                return true
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func showOpenPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [
            UTType.movie,
            UTType.video,
            UTType.quickTimeMovie,
            UTType.mpeg4Movie,
            UTType.gif
        ]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.prompt = "Import Wallpaper"
        panel.message = "Select video or GIF files to add to your live wallpaper library."

        if panel.runModal() == .OK {
            let urls = panel.urls
            Task {
                await wallpaperManager.importMedia(from: urls, category: selectedCategory)
            }
        }
    }

    private func handleDroppedProviders(_ providers: [NSItemProvider]) {
        var urlsToImport: [URL] = []
        let lock = NSLock()
        let group = DispatchGroup()

        for provider in providers {
            group.enter()
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    defer { group.leave() }
                    let extractedURL: URL?
                    if let url = item as? URL {
                        extractedURL = url
                    } else if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                        extractedURL = url
                    } else if let str = item as? String, let url = URL(string: str) {
                        extractedURL = url
                    } else {
                        extractedURL = nil
                    }
                    if let validURL = extractedURL {
                        lock.lock()
                        urlsToImport.append(validURL)
                        lock.unlock()
                    }
                }
            } else {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    defer { group.leave() }
                    if let url = url {
                        lock.lock()
                        urlsToImport.append(url)
                        lock.unlock()
                    }
                }
            }
        }

        DispatchQueue.global(qos: .userInitiated).async {
            group.wait()
            DispatchQueue.main.async {
                guard !urlsToImport.isEmpty else { return }
                Task {
                    await wallpaperManager.importMedia(from: urlsToImport, category: selectedCategory)
                }
            }
        }
    }
}
