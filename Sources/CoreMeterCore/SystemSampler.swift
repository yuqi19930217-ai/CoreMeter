import Darwin
import Foundation
import IOKit

public final class SystemSampler {
    private struct CPUTicks {
        let busy: UInt64
        let total: UInt64
    }

    private var previousTicks: CPUTicks?

    public init() {}

    public func sample() -> MetricSnapshot {
        let cpu = sampleCPU()
        let memory = sampleMemory()

        return MetricSnapshot(
            cpuPercent: cpu,
            memoryPercent: memory.percent,
            gpuPercent: sampleGPU(),
            usedMemoryBytes: memory.used,
            totalMemoryBytes: memory.total,
            memoryPressure: MetricSnapshot.pressure(for: memory.percent ?? 0)
        )
    }

    private func sampleCPU() -> Double? {
        guard let current = readCPUTicks() else { return nil }
        defer { previousTicks = current }
        guard let previous = previousTicks else { return nil }

        let totalDelta = current.total >= previous.total ? current.total - previous.total : 0
        let busyDelta = current.busy >= previous.busy ? current.busy - previous.busy : 0
        guard totalDelta > 0 else { return nil }
        return Double(busyDelta) / Double(totalDelta) * 100
    }

    private func readCPUTicks() -> CPUTicks? {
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
            let user = UInt64(info[base + Int(CPU_STATE_USER)])
            let system = UInt64(info[base + Int(CPU_STATE_SYSTEM)])
            let nice = UInt64(info[base + Int(CPU_STATE_NICE)])
            let idle = UInt64(info[base + Int(CPU_STATE_IDLE)])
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
        let active = UInt64(stats.active_count) * pageSize
        let wired = UInt64(stats.wire_count) * pageSize
        let compressed = UInt64(stats.compressor_page_count) * pageSize
        let used = active + wired + compressed
        let total = ProcessInfo.processInfo.physicalMemory
        guard total > 0 else { return (nil, used, nil) }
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
