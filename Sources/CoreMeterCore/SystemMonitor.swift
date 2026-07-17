import Combine
import Foundation

private final class SamplingWorker: @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.coremeter.sampler", qos: .utility)
    private let sampler = SystemSampler()
    private var timer: DispatchSourceTimer?

    func start(handler: @escaping @Sendable (MetricSnapshot) -> Void) {
        guard timer == nil else { return }
        let source = DispatchSource.makeTimerSource(queue: queue)
        source.schedule(deadline: .now(), repeating: 1, leeway: .milliseconds(120))
        source.setEventHandler { [sampler] in
            handler(sampler.sample())
        }
        timer = source
        source.resume()
    }

    func stop() {
        timer?.setEventHandler {}
        timer?.cancel()
        timer = nil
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
    private var desktopTick = 0
    private let historyLimit = 60

    public init() {}

    public func start() {
        guard !isRunning else { return }
        worker.start { [weak self] snapshot in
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

    private func consume(_ snapshot: MetricSnapshot, forceDesktop: Bool = false) {
        liveSnapshot = snapshot
        desktopTick += 1

        if forceDesktop || desktopTick >= 5 || desktopSnapshot.cpuPercent == nil {
            desktopSnapshot = snapshot
            desktopTick = 0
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
