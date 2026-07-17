import AppKit
import Darwin
import Foundation
import SwiftUI

struct ProcessMemoryItem: Identifiable {
    let id: String
    let name: String
    let bytes: UInt64
    let icon: NSImage
}

private enum ProcessMemoryScanner {
    static func scan() -> [String: UInt64] {
        var pids = [pid_t](repeating: 0, count: 4096)
        let byteCount = Int32(pids.count * MemoryLayout<pid_t>.stride)
        let processCount = proc_listallpids(&pids, byteCount)
        guard processCount > 0 else { return [:] }

        var grouped: [String: UInt64] = [:]
        for pid in pids.prefix(Int(processCount)) where pid > 0 {
            guard let bundlePath = applicationBundlePath(for: pid),
                  let residentBytes = residentMemory(for: pid),
                  residentBytes > 0 else { continue }
            grouped[bundlePath, default: 0] += residentBytes
        }
        return grouped
    }

    private static func applicationBundlePath(for pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 4096)
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        let executablePath = String(cString: buffer)
        guard let range = executablePath.range(of: ".app/") else { return nil }
        return String(executablePath[..<range.lowerBound]) + ".app"
    }

    private static func residentMemory(for pid: pid_t) -> UInt64? {
        var info = proc_taskinfo()
        let expectedSize = Int32(MemoryLayout<proc_taskinfo>.stride)
        let actualSize = withUnsafeMutablePointer(to: &info) {
            proc_pidinfo(pid, PROC_PIDTASKINFO, 0, $0, expectedSize)
        }
        guard actualSize == expectedSize else { return nil }
        return info.pti_resident_size
    }
}

@MainActor
final class ProcessMemoryStore: ObservableObject {
    @Published private(set) var items: [ProcessMemoryItem] = []
    @Published private(set) var updatedAt = Date()

    private var timer: Timer?
    private var refreshTask: Task<Void, Never>?
    private var applicationCache: [String: (name: String, icon: NSImage)] = [:]

    func start() {
        guard timer == nil else { return }
        refresh()
        let timer = Timer(timeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        refreshTask?.cancel()
        refreshTask = nil
    }

    func refresh() {
        guard refreshTask == nil else { return }
        refreshTask = Task { [weak self] in
            let grouped = await Task.detached(priority: .utility) {
                ProcessMemoryScanner.scan()
            }.value
            guard !Task.isCancelled, let self else { return }
            self.apply(grouped)
            self.refreshTask = nil
        }
    }

    private func apply(_ grouped: [String: UInt64]) {
        items = grouped.map { path, bytes in
            let application = cachedApplication(for: path)
            return ProcessMemoryItem(
                id: path,
                name: application.name,
                bytes: bytes,
                icon: application.icon
            )
        }
        .sorted { lhs, rhs in
            lhs.bytes == rhs.bytes ? lhs.name < rhs.name : lhs.bytes > rhs.bytes
        }
        updatedAt = Date()
    }

    private func cachedApplication(for path: String) -> (name: String, icon: NSImage) {
        if let cached = applicationCache[path] {
            return cached
        }

        let url = URL(fileURLWithPath: path)
        let bundle = Bundle(url: url)
        let name = (bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? url.deletingPathExtension().lastPathComponent
        let application = (name: name, icon: NSWorkspace.shared.icon(forFile: path))
        applicationCache[path] = application
        return application
    }
}

@MainActor
struct MemoryDetailsView: View {
    @ObservedObject var store: ProcessMemoryStore
    private let totalMemory = ProcessInfo.processInfo.physicalMemory
    let onClose: (() -> Void)?

    init(store: ProcessMemoryStore, onClose: (() -> Void)? = nil) {
        self.store = store
        self.onClose = onClose
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("应用内存")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                    Text("包含应用的辅助进程")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(MeterTheme.secondaryText)
                }
                Spacer()
                HStack(spacing: 13) {
                    Button {
                        store.refresh()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(MeterTheme.signal)

                    if let onClose {
                        Button {
                            onClose()
                        } label: {
                            Image(systemName: "xmark")
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(MeterTheme.secondaryText)
                    }
                }
            }
            .padding(14)

            Rectangle().fill(MeterTheme.rule).frame(height: 1)

            if store.items.isEmpty {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(store.items.prefix(15).enumerated()), id: \.element.id) { index, item in
                            memoryRow(index: index + 1, item: item)
                            if index < min(store.items.count, 15) - 1 {
                                Rectangle().fill(MeterTheme.rule).frame(height: 1)
                            }
                        }
                    }
                }
            }

            Rectangle().fill(MeterTheme.rule).frame(height: 1)
            HStack {
                Text("每 3 秒更新")
                Spacer()
                Text(store.updatedAt, style: .time)
            }
            .font(.system(size: 9, design: .monospaced))
            .foregroundStyle(MeterTheme.secondaryText)
            .padding(.horizontal, 14)
            .frame(height: 30)
        }
        .frame(width: 330, height: 420)
        .background(Color.black.opacity(0.97))
        .preferredColorScheme(.dark)
    }

    private func memoryRow(index: Int, item: ProcessMemoryItem) -> some View {
        HStack(spacing: 10) {
            Text(String(format: "%02d", index))
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(MeterTheme.secondaryText)
                .frame(width: 20, alignment: .leading)
            Image(nsImage: item.icon)
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(item.name)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .lineLimit(1)
                    Spacer()
                    Text(Self.format(bytes: item.bytes))
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                }
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(MeterTheme.inactive)
                        Rectangle()
                            .fill(MeterTheme.signal)
                            .frame(width: proxy.size.width * min(1, Double(item.bytes) / Double(totalMemory)))
                    }
                }
                .frame(height: 2)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 48)
    }

    private static func format(bytes: UInt64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useMB, .useGB]
        formatter.countStyle = .memory
        formatter.includesUnit = true
        formatter.isAdaptive = true
        return formatter.string(fromByteCount: Int64(bytes))
    }
}
