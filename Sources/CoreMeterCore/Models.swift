import Foundation

public enum MemoryPressure: String, Sendable, Equatable {
    case normal = "正常"
    case elevated = "偏高"
    case critical = "紧张"
}

public struct MetricSnapshot: Sendable, Equatable {
    public let cpuPercent: Double?
    public let memoryPercent: Double?
    public let gpuPercent: Double?
    public let usedMemoryBytes: UInt64?
    public let totalMemoryBytes: UInt64?
    public let memoryPressure: MemoryPressure
    public let timestamp: Date

    public init(
        cpuPercent: Double?,
        memoryPercent: Double?,
        gpuPercent: Double?,
        usedMemoryBytes: UInt64?,
        totalMemoryBytes: UInt64?,
        memoryPressure: MemoryPressure,
        timestamp: Date = Date()
    ) {
        self.cpuPercent = cpuPercent.map(Self.clamp)
        self.memoryPercent = memoryPercent.map(Self.clamp)
        self.gpuPercent = gpuPercent.map(Self.clamp)
        self.usedMemoryBytes = usedMemoryBytes
        self.totalMemoryBytes = totalMemoryBytes
        self.memoryPressure = memoryPressure
        self.timestamp = timestamp
    }

    public static let unavailable = MetricSnapshot(
        cpuPercent: nil,
        memoryPercent: nil,
        gpuPercent: nil,
        usedMemoryBytes: nil,
        totalMemoryBytes: nil,
        memoryPressure: .normal
    )

    public static func clamp(_ value: Double) -> Double {
        min(100, max(0, value.isFinite ? value : 0))
    }

    public static func usedMemoryBytes(
        totalBytes: UInt64,
        freePageCount: UInt64,
        cachedFilePageCount: UInt64,
        pageSize: UInt64
    ) -> UInt64 {
        guard totalBytes > 0, pageSize > 0 else { return 0 }

        let (reclaimablePages, pageCountOverflow) = freePageCount.addingReportingOverflow(
            cachedFilePageCount
        )
        guard !pageCountOverflow else { return 0 }

        let (reclaimableBytes, byteCountOverflow) = reclaimablePages.multipliedReportingOverflow(
            by: pageSize
        )
        guard !byteCountOverflow else { return 0 }
        return totalBytes > reclaimableBytes ? totalBytes - reclaimableBytes : 0
    }
}

public struct HistoryPoint: Sendable, Equatable, Identifiable {
    public let id = UUID()
    public let timestamp: Date
    public let value: Double

    public init(timestamp: Date, value: Double) {
        self.timestamp = timestamp
        self.value = MetricSnapshot.clamp(value)
    }
}
