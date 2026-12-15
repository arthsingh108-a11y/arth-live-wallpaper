import AppKit
import Combine

/// Futuristic glassmorphism / minimal desktop HUD widget rendered directly above live wallpapers.
/// Always sits at desktop window level behind desktop icons and completely passes through mouse clicks.
@MainActor
public final class DesktopHUDView: NSView {
    public override func hitTest(_ point: NSPoint) -> NSView? {
        nil // Pass all mouse clicks through to desktop icons
    }

    // MARK: - UI Components
    private let containerBox = NSVisualEffectView()
    private let timeLabel = NSTextField(labelWithString: "12:00:00")
    private let dateLabel = NSTextField(labelWithString: "FRIDAY, OCTOBER 9")
    
    // Stats Pills
    private let statsContainer = NSStackView()
    private let cpuBadge = NSView()
    private let cpuLabel = NSTextField(labelWithString: "CPU 0%")
    private let cpuBar = CALayer()
    
    private let ramBadge = NSView()
    private let ramLabel = NSTextField(labelWithString: "RAM 0.0G")
    
    private let batBadge = NSView()
    private let batLabel = NSTextField(labelWithString: "BAT 100%")

    // MARK: - Dependencies & State
    private let settingsManager: SettingsManager
    private var cancellables = Set<AnyCancellable>()
    private var clockTimer: Timer?
    private var currentStats: SystemStatsSnapshot = .initial
    private var hudWidth: CGFloat = 340
    private var hudHeight: CGFloat = 135

    public init(settingsManager: SettingsManager? = nil) {
        self.settingsManager = settingsManager ?? SettingsManager.shared
        super.init(frame: .zero)
        self.wantsLayer = true
        self.layer?.backgroundColor = NSColor.clear.cgColor
        setupSubviews()
        setupBindings()
        startClock()
        applySettings()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        clockTimer?.invalidate()
    }

    // MARK: - Setup
    private func setupSubviews() {
        // Container Glass Panel
        containerBox.wantsLayer = true
        containerBox.material = .hudWindow
        containerBox.blendingMode = .withinWindow
        containerBox.state = .active
        containerBox.layer?.cornerRadius = 20
        containerBox.layer?.masksToBounds = true
        containerBox.layer?.borderWidth = 1.0
        containerBox.layer?.borderColor = NSColor(red: 0.0, green: 0.9, blue: 1.0, alpha: 0.28).cgColor
        addSubview(containerBox)

        // Time Label
        timeLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 42, weight: .bold)
        timeLabel.textColor = .white
        timeLabel.alignment = .center
        timeLabel.isBordered = false
        timeLabel.isEditable = false
        timeLabel.drawsBackground = false
        containerBox.addSubview(timeLabel)

        // Date Label
        dateLabel.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        dateLabel.textColor = NSColor(red: 0.6, green: 0.8, blue: 1.0, alpha: 0.85)
        dateLabel.alignment = .center
        dateLabel.isBordered = false
        dateLabel.isEditable = false
        dateLabel.drawsBackground = false
        containerBox.addSubview(dateLabel)

        // Stats Container Stack
        statsContainer.orientation = .horizontal
        statsContainer.spacing = 8
        statsContainer.alignment = .centerY
        statsContainer.distribution = .fillEqually
        containerBox.addSubview(statsContainer)

        setupBadge(badge: cpuBadge, label: cpuLabel, text: "CPU 12%", iconColor: NSColor.cyan)
        setupBadge(badge: ramBadge, label: ramLabel, text: "RAM 4.2G", iconColor: NSColor.systemPurple)
        setupBadge(badge: batBadge, label: batLabel, text: "BAT 94%", iconColor: NSColor.systemGreen)

        statsContainer.addArrangedSubview(cpuBadge)
        statsContainer.addArrangedSubview(ramBadge)
        statsContainer.addArrangedSubview(batBadge)
    }

    private func setupBadge(badge: NSView, label: NSTextField, text: String, iconColor: NSColor) {
        badge.wantsLayer = true
        badge.layer?.cornerRadius = 8
        badge.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.35).cgColor
        badge.layer?.borderWidth = 0.5
        badge.layer?.borderColor = iconColor.withAlphaComponent(0.4).cgColor

        label.font = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .medium)
        label.textColor = NSColor.white.withAlphaComponent(0.9)
        label.stringValue = text
        label.alignment = .center
        label.isBordered = false
        label.isEditable = false
        label.drawsBackground = false

        badge.translatesAutoresizingMaskIntoConstraints = false
        label.translatesAutoresizingMaskIntoConstraints = false
        badge.addSubview(label)

        NSLayoutConstraint.activate([
            badge.heightAnchor.constraint(equalToConstant: 26),
            label.leadingAnchor.constraint(equalTo: badge.leadingAnchor, constant: 4),
            label.trailingAnchor.constraint(equalTo: badge.trailingAnchor, constant: -4),
            label.centerYAnchor.constraint(equalTo: badge.centerYAnchor)
        ])
    }

    private func setupBindings() {
        // System Stats Updates
        SystemStatsService.shared.statsSubject
            .receive(on: DispatchQueue.main)
            .sink { [weak self] stats in
                self?.currentStats = stats
                self?.updateStatsUI()
            }
            .store(in: &cancellables)

        // Settings Changes
        NotificationCenter.default.publisher(for: NSNotification.Name("DesktopHUDSettingsChanged"))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.applySettings()
            }
            .store(in: &cancellables)
    }

    private func startClock() {
        clockTimer?.invalidate()
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            DispatchQueue.main.async {
                self?.updateClockUI()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.clockTimer = timer
        updateClockUI()
    }

    // MARK: - UI Updates
    private func updateClockUI() {
        let now = Date()
        let formatter = DateFormatter()
        formatter.locale = Locale.current

        if settingsManager.hudTimeFormat24H {
            formatter.dateFormat = "HH:mm:ss"
        } else {
            formatter.dateFormat = "hh:mm:ss a"
        }
        timeLabel.stringValue = formatter.string(from: now)

        let dateFmt = DateFormatter()
        dateFmt.locale = Locale(identifier: "en_US")
        dateFmt.dateFormat = "EEEE • MMMM d, yyyy"
        dateLabel.stringValue = dateFmt.string(from: now).uppercased()
    }

    private func updateStatsUI() {
        let cpuVal = Int(currentStats.cpuUsagePercent.rounded())
        cpuLabel.stringValue = "⚡ CPU \(cpuVal)%"

        let ramVal = String(format: "%.1f", currentStats.ramUsedGB)
        let totalVal = String(format: "%.0f", currentStats.ramTotalGB)
        ramLabel.stringValue = "🧠 RAM \(ramVal)/\(totalVal)G"

        if let bat = currentStats.batteryPercent {
            let symbol = currentStats.isOnBattery ? "🔋" : "⚡"
            batLabel.stringValue = "\(symbol) BAT \(bat)%"
        } else {
            batLabel.stringValue = "⚡ AC PWR"
        }
    }

    public func applySettings() {
        let isVisible = settingsManager.showDesktopHUD
        let hasContent = settingsManager.hudShowClock || settingsManager.hudShowSystemStats
        self.isHidden = !isVisible || !hasContent
        guard isVisible && hasContent else { return }

        // Styling
        switch settingsManager.hudStyle {
        case .futuristicGlass:
            containerBox.material = .hudWindow
            containerBox.layer?.backgroundColor = NSColor(red: 0.02, green: 0.05, blue: 0.12, alpha: 0.72).cgColor
            containerBox.layer?.borderColor = NSColor(red: 0.0, green: 0.94, blue: 1.0, alpha: 0.35).cgColor
            timeLabel.textColor = .white
            dateLabel.textColor = NSColor(red: 0.0, green: 0.94, blue: 1.0, alpha: 0.85)
        case .minimalClean:
            containerBox.material = .popover
            containerBox.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.35).cgColor
            containerBox.layer?.borderColor = NSColor.white.withAlphaComponent(0.12).cgColor
            timeLabel.textColor = .white
            dateLabel.textColor = NSColor.white.withAlphaComponent(0.65)
        case .neonPulse:
            containerBox.material = .hudWindow
            containerBox.layer?.backgroundColor = NSColor(red: 0.04, green: 0.01, blue: 0.08, alpha: 0.82).cgColor
            containerBox.layer?.borderColor = NSColor(red: 1.0, green: 0.0, blue: 0.5, alpha: 0.45).cgColor
            timeLabel.textColor = NSColor(red: 0.0, green: 1.0, blue: 0.95, alpha: 1.0)
            dateLabel.textColor = NSColor(red: 1.0, green: 0.3, blue: 0.7, alpha: 0.9)
        }

        // Sub-elements visibility
        timeLabel.isHidden = !settingsManager.hudShowClock
        dateLabel.isHidden = !settingsManager.hudShowClock

        // Individual stats badges visibility
        let masterStatsOn = settingsManager.hudShowSystemStats
        let showCPU = masterStatsOn && settingsManager.hudShowCPU
        let showRAM = masterStatsOn && settingsManager.hudShowRAM
        let showBAT = masterStatsOn && settingsManager.hudShowBattery

        cpuBadge.isHidden = !showCPU
        ramBadge.isHidden = !showRAM
        batBadge.isHidden = !showBAT

        let anyStatsVisible = showCPU || showRAM || showBAT
        statsContainer.isHidden = !anyStatsVisible

        if settingsManager.hudShowClock && anyStatsVisible {
            hudHeight = 135
        } else if settingsManager.hudShowClock {
            hudHeight = 86
        } else if anyStatsVisible {
            hudHeight = 56
        } else {
            hudHeight = 0
        }

        if let superview = self.superview {
            reposition(in: superview.bounds, position: settingsManager.hudPosition)
        }
    }

    // MARK: - Dynamic Positioning
    public func reposition(in containerBounds: CGRect, position: DesktopHUDPosition) {
        guard containerBounds.width > 0 && containerBounds.height > 0 else { return }

        let marginX: CGFloat = 36.0
        let marginTop: CGFloat = 50.0 // Clearance below native macOS Menu Bar
        let marginBottom: CGFloat = 85.0 // Clearance above native macOS Dock

        var x: CGFloat = 0
        var y: CGFloat = 0

        switch position {
        case .topRight:
            x = containerBounds.width - hudWidth - marginX
            y = containerBounds.height - hudHeight - marginTop
        case .topLeft:
            x = marginX
            y = containerBounds.height - hudHeight - marginTop
        case .center:
            x = (containerBounds.width - hudWidth) / 2.0
            y = (containerBounds.height - hudHeight) / 2.0
        case .bottomCenter:
            x = (containerBounds.width - hudWidth) / 2.0
            y = marginBottom
        case .bottomRight:
            x = containerBounds.width - hudWidth - marginX
            y = marginBottom
        }

        let hudRect = CGRect(x: x, y: y, width: hudWidth, height: hudHeight)
        self.frame = hudRect
        containerBox.frame = CGRect(origin: .zero, size: hudRect.size)

        // Layout internal elements
        let masterStatsOn = settingsManager.hudShowSystemStats
        let anyStatsVisible = masterStatsOn && (settingsManager.hudShowCPU || settingsManager.hudShowRAM || settingsManager.hudShowBattery)

        if settingsManager.hudShowClock && anyStatsVisible {
            timeLabel.frame = CGRect(x: 10, y: hudHeight - 56, width: hudWidth - 20, height: 48)
            dateLabel.frame = CGRect(x: 10, y: hudHeight - 78, width: hudWidth - 20, height: 18)
            statsContainer.frame = CGRect(x: 14, y: 12, width: hudWidth - 28, height: 32)
        } else if settingsManager.hudShowClock {
            timeLabel.frame = CGRect(x: 10, y: hudHeight - 54, width: hudWidth - 20, height: 48)
            dateLabel.frame = CGRect(x: 10, y: 12, width: hudWidth - 20, height: 18)
        } else if anyStatsVisible {
            statsContainer.frame = CGRect(x: 14, y: (hudHeight - 32) / 2.0, width: hudWidth - 28, height: 32)
        }

        // Layout badge labels
        for badge in [cpuBadge, ramBadge, batBadge] {
            if let label = badge.subviews.first as? NSTextField {
                label.frame = CGRect(x: 2, y: 2, width: badge.bounds.width - 4, height: badge.bounds.height - 4)
            }
        }
    }
}
