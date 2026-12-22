import Darwin
import Foundation
import StudioCore

/// Đọc RAM, swap và mức bộ nhớ trống. Chỉ dùng trên hàng đợi lấy mẫu.
final class MemorySampler {
    private let host = mach_host_self()
    private let pageSize = UInt64(getpagesize())
    private let totalBytes = ProcessInfo.processInfo.physicalMemory

    func sample() -> (usage: MemoryUsage, swapUsed: UInt64, freePercent: Int?, swapOut: UInt64?) {
        let stats = readStats()
        return (stats.map(usage) ?? MemoryUsage(total: totalBytes, used: 0, app: 0, wired: 0, compressed: 0, cached: 0),
                readSwapUsed(),
                SystemAPI.sysctlInt("kern.memorystatus_level"),
                stats.map { $0.swapouts * pageSize })
    }

    private func readStats() -> vm_statistics64? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        return result == KERN_SUCCESS ? stats : nil
    }

    private func usage(_ stats: vm_statistics64) -> MemoryUsage {
        let pages = MemoryPages(
            internalPages: UInt64(stats.internal_page_count),
            purgeable: UInt64(stats.purgeable_count),
            external: UInt64(stats.external_page_count),
            wired: UInt64(stats.wire_count),
            compressed: UInt64(stats.compressor_page_count))
        return MemoryCalculator.usage(pages: pages, pageSize: pageSize, totalBytes: totalBytes)
    }

    private func readSwapUsed() -> UInt64 {
        var swap = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &swap, &size, nil, 0) == 0 else { return 0 }
        return swap.xsu_used
    }
}
