import AppKit
import CoreMeterCore
import SwiftUI

struct DesktopCardView: View {
    @ObservedObject var monitor: SystemMonitor
    let setSize: (DesktopCardSize) -> Void
    let toggleMemoryDetails: () -> Void
    let toggleControlPanel: () -> Void

    private var snapshot: MetricSnapshot { monitor.desktopSnapshot }

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.width < 280 || proxy.size.height < 132
            VStack(spacing: 0) {
                header(compact: compact)
                    .padding(.horizontal, compact ? 10 : 14)
                    .frame(height: compact ? 27 : 34)

                Rectangle().fill(MeterTheme.rule).frame(height: 1)

                HStack(spacing: 0) {
                    metric(title: "CPU", icon: "cpu", value: snapshot.cpuPercent, compact: compact)
                    divider
                    Button {
                        toggleMemoryDetails()
                    } label: {
                        metricContent(title: "内存", icon: "memorychip", value: snapshot.memoryPercent, compact: compact)
                    }
                    .buttonStyle(.plain)
                    divider
                    metric(title: "GPU", icon: "square.3.layers.3d", value: snapshot.gpuPercent, compact: compact)
                }
                .padding(.vertical, compact ? 7 : 10)
            }
            .background(ChamferedRectangle(cut: compact ? 8 : 10).fill(MeterTheme.surface))
            .overlay(ChamferedRectangle(cut: compact ? 8 : 10).stroke(MeterTheme.rule, lineWidth: 1))
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 7, weight: .medium))
                    .foregroundStyle(MeterTheme.secondaryText.opacity(0.55))
                    .padding(5)
                    .allowsHitTesting(false)
            }
        }
        .padding(3)
        .contentShape(Rectangle())
        .contextMenu {
            Button("立即刷新") { monitor.refreshNow() }
            Button("打开控制面板") { toggleControlPanel() }
            Menu("卡片大小") {
                Button("紧凑") { setSize(.compact) }
                Button("标准") { setSize(.standard) }
                Button("大号") { setSize(.large) }
            }
            Divider()
            Button("退出 CoreMeter") { NSApplication.shared.terminate(nil) }
        }
    }

    private func header(compact: Bool) -> some View {
        HStack(spacing: 7) {
            Circle().fill(MeterTheme.signal).frame(width: 5, height: 5)
            if !compact {
                Text("COREMETER")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .tracking(1.2)
                    .foregroundStyle(MeterTheme.text)
            }
            Spacer()
            Text(compact ? "5S" : "5 秒")
                .font(.system(size: 8, weight: .medium, design: .monospaced))
                .foregroundStyle(MeterTheme.secondaryText)
            Text(snapshot.timestamp, style: .time)
                .font(.system(size: 8, weight: .medium, design: .monospaced))
                .foregroundStyle(MeterTheme.secondaryText)
        }
    }

    private var divider: some View {
        Rectangle().fill(MeterTheme.rule).frame(width: 1).padding(.vertical, 1)
    }

    private func metric(title: String, icon: String, value: Double?, compact: Bool) -> some View {
        metricContent(title: title, icon: icon, value: value, compact: compact)
    }

    private func metricContent(title: String, icon: String, value: Double?, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 5 : 7) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: compact ? 8 : 10, weight: .medium))
                Text(title)
                    .font(.system(size: compact ? 8 : 10, weight: .semibold, design: .monospaced))
                Spacer(minLength: 0)
            }
            .foregroundStyle(MeterTheme.secondaryText)

            Text(value?.meterText ?? "—")
                .font(.system(size: compact ? 21 : 27, weight: .light, design: .monospaced))
                .minimumScaleFactor(0.7)
                .lineLimit(1)
                .monospacedDigit()
                .foregroundStyle(MeterTheme.text)

            SegmentRail(value: value, segmentCount: compact ? 7 : 10)

            if !compact {
                HStack {
                    Text("0")
                    Spacer()
                    Text("100")
                }
                .font(.system(size: 6, design: .monospaced))
                .foregroundStyle(MeterTheme.secondaryText)
            }
        }
        .padding(.horizontal, compact ? 8 : 11)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
    }
}
