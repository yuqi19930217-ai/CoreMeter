import CoreMeterCore
import Darwin
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("诊断失败：\(message)\n".utf8))
    exit(1)
}

guard MetricSnapshot.clamp(-1) == 0,
      MetricSnapshot.clamp(150) == 100,
      MetricSnapshot.usedMemoryBytes(
          totalBytes: 16_384,
          freePageCount: 1,
          cachedFilePageCount: 1,
          pageSize: 4_096
      ) == 8_192,
      ProcessResourceReader.physicalFootprintBytes(for: getpid()) != nil else {
    fail("数值边界逻辑异常")
}

let sampler = SystemSampler()
_ = sampler.sample()
Thread.sleep(forTimeInterval: 0.2)
let snapshot = sampler.sample()

guard let cpu = snapshot.cpuPercent else { fail("无法读取 CPU") }
guard let memory = snapshot.memoryPercent else { fail("无法读取内存") }
guard let gpu = snapshot.gpuPercent else { fail("无法读取 M3 GPU") }
guard snapshot.usedMemoryBytes != nil, snapshot.totalMemoryBytes != nil else {
    fail("内存容量数据缺失")
}

print("CPU \(Int(cpu.rounded()))%")
print("内存 \(Int(memory.rounded()))%")
print("GPU \(Int(gpu.rounded()))%")
print("诊断通过")
