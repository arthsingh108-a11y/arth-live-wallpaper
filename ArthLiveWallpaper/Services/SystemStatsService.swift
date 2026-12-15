import Foundation
import Darwin
import Combine

/// Real-time snapshot of system resource utilization (CPU, RAM, Battery).
public struct SystemStatsSnapshot: Sendable {
    public let cpuUsagePercent: Double
    public let ramUsedGB: Double
    public let ramTotalGB: Double
    public let ramUsagePercent: Double
    public let batteryPercent: Int?
    public let isOnBattery: Bool

    public static let initial = SystemStatsSnapshot(
        cpuUsagePercent: 0.0,
        ramUsedGB: 0.0,
        ramTotalGB: 0.0,
        ramUsagePercent: 0.0,
        batteryPercent: nil,
        isOnBattery: false
    )
}

/// Lightweight service querying Darwin host statistics and IOKit battery states
/// to feed desktop widgets and HUD with near-zero CPU footprint.
public final class SystemStatsService: @unchecked Sendable {
    public static let shared = SystemStatsService()

    public let statsSubject = CurrentValueSubject<SystemStatsSnapshot, Never>(.initial)
    private var timer: DispatchSourceTimer?
    private var previousCPULoad: host_cpu_load_info?
    private let queue = DispatchQueue(label: "com.arth.systemstats", qos: .utility)
    private var isRunning: Bool = false

    public init() {
        start()
    }

    public func start() {
        guard !isRunning else { return }
        isRunning = true
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now(), repeating: .seconds(2))
        t.setEventHandler { [weak self] in
            self?.refreshStats()
        }
        t.resume()
        self.timer = t
    }

    public func stop() {
        isRunning = false
        timer?.cancel()
        timer = nil
    }

    private func refreshStats() {
        let cpu = computeCPUUsage()
        let (usedRAM, totalRAM) = computeRAMUsage()
        let ramPercent = totalRAM > 0 ? (usedRAM / totalRAM) * 100.0 : 0.0
        let bat = PowerService.shared.batteryLevel
        let onBat = PowerService.shared.isOnBattery

        let snapshot = SystemStatsSnapshot(
            cpuUsagePercent: cpu,
            ramUsedGB: usedRAM,
            ramTotalGB: totalRAM,
            ramUsagePercent: ramPercent,
            batteryPercent: bat,
            isOnBattery: onBat
        )
        statsSubject.send(snapshot)
    }

    private func computeCPUUsage() -> Double {
        var cpuLoad = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &cpuLoad) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0.0 }

        if let prev = previousCPULoad {
            let userDiff = Double(cpuLoad.cpu_ticks.0 - prev.cpu_ticks.0)
            let systemDiff = Double(cpuLoad.cpu_ticks.1 - prev.cpu_ticks.1)
            let idleDiff = Double(cpuLoad.cpu_ticks.2 - prev.cpu_ticks.2)
            let niceDiff = Double(cpuLoad.cpu_ticks.3 - prev.cpu_ticks.3)
            let total = userDiff + systemDiff + idleDiff + niceDiff
            previousCPULoad = cpuLoad
            if total > 0 {
                let usage = ((userDiff + systemDiff + niceDiff) / total) * 100.0
                return max(0.0, min(100.0, usage))
            }
            return 0.0
        } else {
            previousCPULoad = cpuLoad
            return 0.0
        }
    }

    private func computeRAMUsage() -> (usedGB: Double, totalGB: Double) {
        var vmStats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let hostPort = mach_host_self()
        let result = withUnsafeMutablePointer(to: &vmStats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(hostPort, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return (0, 0) }

        let pageSize = UInt64(vm_kernel_page_size)
        let active = UInt64(vmStats.active_count) * pageSize
        let wired = UInt64(vmStats.wire_count) * pageSize
        let compressed = UInt64(vmStats.compressor_page_count) * pageSize
        let usedBytes = active + wired + compressed
        let totalBytes = ProcessInfo.processInfo.physicalMemory

        let usedGB = Double(usedBytes) / 1_073_741_824.0
        let totalGB = Double(totalBytes) / 1_073_741_824.0
        return (usedGB, totalGB)
    }
}
