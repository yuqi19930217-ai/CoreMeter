import Darwin
import Dispatch
import Foundation
import IOKit

private final class SystemMemoryPressureMonitor: @unchecked Sendable {
    private let lock = NSLock()
    private var pressure: MemoryPressure = .normal
    private let source: DispatchSourceMemoryPressure

    init() {
        let source = DispatchSource.makeMemoryPressureSource(
            eventMask: [.normal, .warning, .critical],
            queue: DispatchQueue(label: "io.github.coremeter.memory-pressure", qos: .utility)
        )
        self.source = source
        source.setEventHandler { [weak self, weak source] in
            guard let self, let event = source?.data else { return }
            let pressure: MemoryPressure
            if event.contains(.critical) {
                pressure = .critical
            } else if event.contains(.warning) {
                pressure = .elevated
            } else {
                pressure = .normal
            }
            self.lock.withLock {
                self.pressure = pressure
            }
        }
        source.resume()
    }

    deinit {
        source.cancel()
    }

    var current: MemoryPressure {
        lock.withLock { pressure }
    }
}

public final class SystemSampler {
    private struct CPUTicks {
        let busy: UInt64
        let total: UInt64
    }

    private var previousTicks: CPUTicks?
    private let memoryPressureMonitor = SystemMemoryPressureMonitor()

    public init() {
        previousTicks = Self.readCPUTicks()
    }

    public func sample() -> MetricSnapshot {
        let cpu = sampleCPU()
        let memory = sampleMemory()

        return MetricSnapshot(
            cpuPercent: cpu,
            memoryPercent: memory.percent,
            gpuPercent: sampleGPU(),
            usedMemoryBytes: memory.used,
            totalMemoryBytes: memory.total,
            memoryPressure: memoryPressureMonitor.current
        )
    }

    private func sampleCPU() -> Double? {
        guard let current = Self.readCPUTicks() else { return nil }
        defer { previousTicks = current }
        guard let previous = previousTicks else { return nil }

        let totalDelta = current.total >= previous.total ? current.total - previous.total : 0
        let busyDelta = current.busy >= previous.busy ? current.busy - previous.busy : 0
        guard totalDelta > 0 else { return nil }
        return Double(busyDelta) / Double(totalDelta) * 100
    }

    private static func readCPUTicks() -> CPUTicks? {
        var cpuInfo: processor_info_array_t?
        var cpuInfoCount: mach_msg_type_number_t = 0
        var cpuCount: natural_t = 0

        let result = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &cpuCount,
            &cpuInfo,
            &cpuInfoCount
        )

        guard result == KERN_SUCCESS, let info = cpuInfo else { return nil }
        defer {
            let byteCount = vm_size_t(cpuInfoCount) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)), byteCount)
        }

        var busy: UInt64 = 0
        var total: UInt64 = 0
        let statesPerCPU = Int(CPU_STATE_MAX)

        for cpu in 0..<Int(cpuCount) {
            let base = cpu * statesPerCPU
            let user = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_USER)]))
            let system = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)]))
            let nice = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)]))
            let idle = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)]))
            busy += user + system + nice
            total += user + system + nice + idle
        }

        return CPUTicks(busy: busy, total: total)
    }

    private func sampleMemory() -> (percent: Double?, used: UInt64?, total: UInt64?) {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride
        )
        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, rebound, &count)
            }
        }

        guard result == KERN_SUCCESS else { return (nil, nil, nil) }

        let pageSize = UInt64(vm_kernel_page_size)
        let total = ProcessInfo.processInfo.physicalMemory
        guard total > 0 else { return (nil, nil, nil) }
        let used = MetricSnapshot.usedMemoryBytes(
            totalBytes: total,
            freePageCount: UInt64(stats.free_count),
            cachedFilePageCount: UInt64(stats.external_page_count),
            pageSize: pageSize
        )
        return (Double(used) / Double(total) * 100, used, total)
    }

    private func sampleGPU() -> Double? {
        guard let matching = IOServiceMatching("AGXAccelerator") else { return nil }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }

        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            guard let property = IORegistryEntryCreateCFProperty(
                service,
                "PerformanceStatistics" as CFString,
                kCFAllocatorDefault,
                0
            )?.takeRetainedValue(),
            let stats = property as? [String: Any] else {
                continue
            }

            for key in ["Device Utilization %", "Renderer Utilization %"] {
                if let number = stats[key] as? NSNumber {
                    return number.doubleValue
                }
            }
        }

        return nil
    }
}
