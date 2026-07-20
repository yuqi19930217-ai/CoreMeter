import AppKit
import CoreMeterCore
import SwiftUI

struct MenuPopoverView: View {
    @ObservedObject var state: AppState
    @ObservedObject private var monitor: SystemMonitor
    let onClose: (() -> Void)?

    init(state: AppState, onClose: (() -> Void)? = nil) {
        self.state = state
        self.monitor = state.monitor
        self.onClose = onClose
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("COREMETER")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .tracking(1.4)
                        .foregroundStyle(MeterTheme.text)
                    Text("系统性能 · 每秒采样")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(MeterTheme.secondaryText)
                }
                Spacer()
                Circle()
                    .fill(monitor.isRunning ? MeterTheme.signal : MeterTheme.critical)
                    .frame(width: 7, height: 7)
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
            .padding(18)

            Rectangle().fill(MeterTheme.rule).frame(height: 1)

            VStack(spacing: 0) {
                historyRow(title: "CPU", value: monitor.liveSnapshot.cpuPercent, history: monitor.cpuHistory)
                Rectangle().fill(MeterTheme.rule).frame(height: 1)
                historyRow(title: "内存", value: monitor.liveSnapshot.memoryPercent, history: monitor.memoryHistory)
                Rectangle().fill(MeterTheme.rule).frame(height: 1)
                historyRow(title: "GPU", value: monitor.liveSnapshot.gpuPercent, history: monitor.gpuHistory)
            }

            Rectangle().fill(MeterTheme.rule).frame(height: 1)

            VStack(spacing: 10) {
                Toggle("显示桌面卡片", isOn: $state.desktopCardVisible)
                    .toggleStyle(.switch)
                    .tint(MeterTheme.signal)
                    .foregroundStyle(MeterTheme.text)
                Toggle(
                    "登录时启动",
                    isOn: Binding(
                        get: { state.launchAtLoginEnabled },
                        set: { state.setLaunchAtLogin($0) }
                    )
                )
                .toggleStyle(.switch)
                .tint(MeterTheme.signal)
                .foregroundStyle(MeterTheme.text)

                if let error = state.lastSettingsError {
                    Text(error)
                        .font(.system(size: 10))
                        .foregroundStyle(MeterTheme.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack {
                    Button("重置卡片位置") { state.resetCardPosition() }
                    Spacer()
                    Button("退出") { NSApp.terminate(nil) }
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(MeterTheme.secondaryText)
            }
            .padding(16)
        }
        .frame(width: 340)
        .foregroundStyle(MeterTheme.text)
        .background(MeterTheme.surface.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
    }

    private func historyRow(title: String, value: Double?, history: [HistoryPoint]) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(MeterTheme.secondaryText)
                Text(value?.meterText ?? "—")
                    .font(.system(size: 23, weight: .light, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(MeterTheme.text)
            }
            .frame(width: 58, alignment: .leading)

            Sparkline(values: history.map(\.value), color: MeterTheme.signal)
                .frame(height: 38)
        }
        .padding(.horizontal, 18)
        .frame(height: 74)
    }
}
