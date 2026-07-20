import Combine
import Foundation
import OSLog

private final class SamplingWorker: @unchecked Sendable {
    private let queue = DispatchQueue(label: "io.github.coremeter.sampler", qos: .utility)
    private let sampler = SystemSampler()
    private var timer: DispatchSourceTimer?

    func start(interval: TimeInterval, handler: @escaping @Sendable (MetricSnapshot) -> Void) {
        queue.sync {
            guard timer == nil else { return }
            let source = DispatchSource.makeTimerSource(queue: queue)
            source.schedule(
                deadline: .now(),
                repeating: interval,
                leeway: .milliseconds(120)
            )
            source.setEventHandler { [sampler] in
                handler(sampler.sample())
            }
            timer = source
            source.resume()
        }
    }

    func stop() {
        queue.sync {
            timer?.setEventHandler {}
            timer?.cancel()
            timer = nil
        }
    }

    func setInterval(_ interval: TimeInterval) {
        queue.async { [weak self] in
            self?.timer?.schedule(
                deadline: .now(),
                repeating: interval,
                leeway: .milliseconds(120)
            )
        }
    }

    func refresh(handler: @escaping @Sendable (MetricSnapshot) -> Void) {
        queue.async { [sampler] in
            handler(sampler.sample())
        }
    }
}

@MainActor
public final class SystemMonitor: ObservableObject {
    @Published public private(set) var liveSnapshot = MetricSnapshot.unavailable
    @Published public private(set) var desktopSnapshot = MetricSnapshot.unavailable
    @Published public private(set) var cpuHistory: [HistoryPoint] = []
    @Published public private(set) var memoryHistory: [HistoryPoint] = []
    @Published public private(set) var gpuHistory: [HistoryPoint] = []
    @Published public private(set) var isRunning = false

    private let worker = SamplingWorker()
    private let logger = Logger(
        subsystem: "io.github.yuqi19930217-ai.CoreMeter",
        category: "sampling"
    )
    private var lastDesktopUpdate: Date?
    private var interactiveSamplingRequests = 0
    private let historyLimit = 60
    private let backgroundInterval: TimeInterval = 5
    private let interactiveInterval: TimeInterval = 1

    public init() {}

    public func start() {
        guard !isRunning else { return }
        worker.start(interval: backgroundInterval) { [weak self] snapshot in
            Task { @MainActor [weak self] in
                self?.consume(snapshot)
            }
        }
        isRunning = true
    }

    public func stop() {
        worker.stop()
        isRunning = false
    }

    public func refreshNow() {
        worker.refresh { [weak self] snapshot in
            Task { @MainActor [weak self] in
                self?.consume(snapshot, forceDesktop: true)
            }
        }
    }

    public func beginInteractiveSampling() {
        interactiveSamplingRequests += 1
        guard interactiveSamplingRequests == 1 else { return }
        cpuHistory.removeAll(keepingCapacity: true)
        memoryHistory.removeAll(keepingCapacity: true)
        gpuHistory.removeAll(keepingCapacity: true)
        worker.setInterval(interactiveInterval)
        logger.debug("Switched to one-second interactive sampling")
    }

    public func endInteractiveSampling() {
        interactiveSamplingRequests = max(0, interactiveSamplingRequests - 1)
        guard interactiveSamplingRequests == 0 else { return }
        worker.setInterval(backgroundInterval)
        logger.debug("Switched to five-second background sampling")
    }

    private func consume(_ snapshot: MetricSnapshot, forceDesktop: Bool = false) {
        liveSnapshot = snapshot

        let desktopRefreshDue = lastDesktopUpdate.map {
            snapshot.timestamp.timeIntervalSince($0) >= 4.8
        } ?? true
        if forceDesktop || desktopSnapshot.cpuPercent == nil || desktopRefreshDue {
            desktopSnapshot = snapshot
            lastDesktopUpdate = snapshot.timestamp
        }

        append(snapshot.cpuPercent, at: snapshot.timestamp, to: &cpuHistory)
        append(snapshot.memoryPercent, at: snapshot.timestamp, to: &memoryHistory)
        append(snapshot.gpuPercent, at: snapshot.timestamp, to: &gpuHistory)
    }

    private func append(_ value: Double?, at date: Date, to history: inout [HistoryPoint]) {
        guard let value else { return }
        history.append(HistoryPoint(timestamp: date, value: value))
        if history.count > historyLimit {
            history.removeFirst(history.count - historyLimit)
        }
    }
}
