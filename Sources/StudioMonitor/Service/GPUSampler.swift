import Foundation
import IOKit
import StudioCore

/// Đọc tải GPU từ IOAccelerator → PerformanceStatistics (không cần quyền admin).
final class GPUSampler {
    private enum Key {
        static let stats = "PerformanceStatistics"
        static let device = "Device Utilization %"
        static let renderer = "Renderer Utilization %"
        static let memory = "In use system memory"
    }

    func sample() -> GPUUsage? {
        var best: GPUUsage?
        SystemAPI.forEachService(matching: "IOAccelerator") { service in
            guard let stats = SystemAPI.dictionaryProperty(service, Key.stats),
                  let device = SystemAPI.number(stats, Key.device) else { return }
            let usage = GPUUsage(
                device: min(1, max(0, device / 100)),
                renderer: SystemAPI.number(stats, Key.renderer).map { min(1, max(0, $0 / 100)) },
                memoryBytes: SystemAPI.uint64(stats, Key.memory))
            if best == nil || usage.device > best!.device { best = usage }
        }
        return best
    }
}
