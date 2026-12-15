# Arth Live Wallpaper (macOS)

A native **macOS SwiftUI** live wallpaper application and companion procedural wallpaper renderer. Built with a dual-process architecture (Control App + Background Wallpaper Runtime Service) supporting layered interactive canvases, video wallpapers, system HUD overlays, power-aware performance modes, and HTML5 interactive previews.

## Architecture & Structure

```text
arth-live-wallpaper/
├── ArthLiveWallpaper/
│   ├── App/            # SwiftUI app entry point, AppDelegate, MenuBarManager
│   ├── Engine/         # DesktopWallpaperWindow, WallpaperEngine, LayeredWallpaperCanvasView, HUD
│   ├── Managers/       # DisplayManager, WallpaperManager, SettingsManager
│   ├── Models/         # Wallpaper presets, scaling & performance mode models
│   ├── Services/       # VideoService, PowerService, SystemStatsService, IPC & runtime agent
│   ├── Views/          # SwiftUI settings and picker views
│   └── Resources/      # Info.plist, entitlements, app icon, preset assets
├── scripts/            # Swift CLI scripts for procedural & anime/scenic loop rendering
├── web-previews/       # Standalone HTML5 interactive live wallpaper previews
└── build.sh            # Build script for Control App + Helper Service bundle
```

## Key Features
- **Native macOS Desktop Rendering:** Renders animated canvases and looping video directly behind desktop icons (`DesktopWallpaperWindow`).
- **Dual-Process Service Architecture:** Separates the menu bar / control UI (`ArthLiveWallpaper`) from the background runtime helper (`ArthLiveWallpaperService`).
- **Power & Performance Aware:** Adapts rendering behavior based on battery/AC power state (`PowerService`, `PerformanceMode`).
- **Procedural Swift Renderers & HTML5 Previews:** Includes standalone Swift scripts and interactive browser previews in `scripts/` and `web-previews/`.

## Build (macOS)

Requires Xcode Command Line Tools (`swiftc`) on macOS:

```bash
chmod +x build.sh
./build.sh
```
