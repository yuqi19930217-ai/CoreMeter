import CoreMeterCore
import Foundation

private var failures: [String] = []

private func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        failures.append(message)
    }
}

check(MetricSnapshot.clamp(-1) == 0, "负数没有限制为 0")
check(MetricSnapshot.clamp(0) == 0, "0 的边界异常")
check(MetricSnapshot.clamp(42.5) == 42.5, "正常百分比被修改")
check(MetricSnapshot.clamp(100) == 100, "100 的边界异常")
check(MetricSnapshot.clamp(101) == 100, "超过 100 没有限制")
check(MetricSnapshot.clamp(.infinity) == 0, "无穷值没有安全降级")
check(MetricSnapshot.clamp(.nan) == 0, "NaN 没有安全降级")

let clampedSnapshot = MetricSnapshot(
    cpuPercent: -10,
    memoryPercent: 135,
    gpuPercent: 48.5,
    usedMemoryBytes: 4,
    totalMemoryBytes: 8,
    memoryPressure: .normal
)
check(clampedSnapshot.cpuPercent == 0, "CPU 快照没有限制下界")
check(clampedSnapshot.memoryPercent == 100, "内存快照没有限制上界")
check(clampedSnapshot.gpuPercent == 48.5, "GPU 正常值被修改")

check(MetricSnapshot.pressure(for: 69.9) == .normal, "正常内存压力边界异常")
check(MetricSnapshot.pressure(for: 70) == .elevated, "偏高内存压力边界异常")
check(MetricSnapshot.pressure(for: 84.9) == .elevated, "偏高内存压力上界异常")
check(MetricSnapshot.pressure(for: 85) == .critical, "紧张内存压力边界异常")

let sampler = SystemSampler()
_ = sampler.sample()
Thread.sleep(forTimeInterval: 0.2)
let sampledSnapshot = sampler.sample()
check(sampledSnapshot.cpuPercent != nil, "CPU 采样不可用")
check(sampledSnapshot.memoryPercent != nil, "内存采样不可用")
check(sampledSnapshot.usedMemoryBytes != nil, "已用内存容量缺失")
check(sampledSnapshot.totalMemoryBytes != nil, "总内存容量缺失")

if let cpu = sampledSnapshot.cpuPercent {
    check((0...100).contains(cpu), "CPU 百分比越界")
}
if let memory = sampledSnapshot.memoryPercent {
    check((0...100).contains(memory), "内存百分比越界")
}

if failures.isEmpty {
    print("CoreMeterSelfTests：全部通过")
} else {
    for failure in failures {
        FileHandle.standardError.write(Data("测试失败：\(failure)\n".utf8))
    }
    exit(1)
}
