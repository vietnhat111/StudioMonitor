import Darwin
import Foundation
import StudioCore

/// Liệt kê tiến trình với % CPU, % GPU, bộ nhớ. Tiến trình của hệ thống không đọc được bằng API thường
/// thì lấy qua `SystemProcessSampler`.
final class ProcessSampler {
    private var previousCPU: [pid_t: UInt64] = [:]
    private var previousDisk: [pid_t: UInt64] = [:]
    private var previousEnergy: [pid_t: UInt64] = [:]
    private var previousTime: UInt64 = 0
    private let gpu = ProcessGPUSampler()
    private let system = SystemProcessSampler()
    private let timebase: (numer: Double, denom: Double) = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return (Double(info.numer), Double(max(1, info.denom)))
    }()
    private static let nameBufferSize = 256
    /// PROC_PIDPATHINFO_MAXSIZE (macro C không sang được Swift).
    private static let pathBufferSize = 4 * Int(MAXPATHLEN)
    /// Số giây mà lần quét gần nhất bao phủ; 0 = lần đầu, chưa tính được %.
    private(set) var coveredSeconds: TimeInterval = 0

    func sample(limit: Int) -> [ProcessUsage] {
        let now = DispatchTime.now().uptimeNanoseconds
        let elapsed = previousTime == 0 ? 0 : now &- previousTime
        previousTime = now
        coveredSeconds = Double(elapsed) / 1e9

        var current: [pid_t: UInt64] = [:]
        var currentDisk: [pid_t: UInt64] = [:]
        var currentEnergy: [pid_t: UInt64] = [:]
        var items: [ProcessUsage] = []
        for pid in listPids() where pid > 0 {
            guard let info = rusage(pid) else { continue }
            let cpuNanos = toNanos(info.ri_user_time &+ info.ri_system_time)
            current[pid] = cpuNanos
            let percent = previousCPU[pid].map {
                ProcessCPU.percent(previousNanos: $0, currentNanos: cpuNanos, elapsedNanos: elapsed)
            } ?? 0
            let diskBytes = info.ri_diskio_bytesread &+ info.ri_diskio_byteswritten
            currentDisk[pid] = diskBytes
            let diskRate = previousDisk[pid].map {
                ProcessDisk.rate(previous: $0, current: diskBytes, elapsedNanos: elapsed)
            } ?? 0
            let energy = energyNanojoules(pid)
            currentEnergy[pid] = energy
            var watts = 0.0
            if let energy, let before = previousEnergy[pid] {
                watts = ProcessEnergy.watts(previous: before, current: energy, elapsedNanos: elapsed)
            }
            items.append(ProcessUsage(pid: pid, name: "", cpuPercent: percent, memoryBytes: info.ri_phys_footprint,
                                      diskBytesPerSecond: diskRate, watts: watts))
        }
        previousCPU = current // bỏ tiến trình đã thoát
        previousDisk = currentDisk
        previousEnergy = currentEnergy

        items += system.sample(time: Double(now) / 1e9, known: Set(current.keys))
        let gpuPercent = gpu.sample(elapsedNanos: elapsed)
        for i in items.indices { items[i].gpuPercent = gpuPercent[items[i].pid] ?? 0 }

        // Chỉ tra tên cho các tiến trình hiển thị (tiến trình hệ thống đã có sẵn tên).
        return TopProcesses.union(items, limit: limit).map {
            guard !$0.isSystem else { return $0 }
            var p = $0
            p.name = name(of: p.pid)
            p.appPath = AppIdentity.bundlePath(executable: executablePath(of: p.pid))
            return p
        }
    }

    /// Lần mở lại dashboard: bỏ mốc cũ để không tính % CPU qua khoảng thời gian dài.
    func reset() {
        previousCPU.removeAll()
        previousDisk.removeAll()
        previousEnergy.removeAll()
        previousTime = 0
        gpu.reset()
        system.reset()
    }

    static func terminate(pid: pid_t) -> Bool {
        kill(pid, SIGTERM) == 0
    }

    private func listPids() -> [pid_t] {
        let estimate = proc_listallpids(nil, 0)
        guard estimate > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(estimate) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        guard count > 0 else { return [] }
        return Array(pids.prefix(Int(count)))
    }

    private func rusage(_ pid: pid_t) -> rusage_info_v2? {
        var info = rusage_info_v2()
        let result = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V2, $0)
            }
        }
        return result == 0 ? info : nil
    }

    /// Năng lượng CPU cộng dồn của tiến trình (nano Jun). Gọi riêng để máy không hỗ trợ v6 vẫn có các số khác.
    private func energyNanojoules(_ pid: pid_t) -> UInt64? {
        var info = rusage_info_v6()
        let result = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V6, $0)
            }
        }
        return result == 0 ? info.ri_energy_nj : nil
    }

    private func toNanos(_ ticks: UInt64) -> UInt64 {
        UInt64(Double(ticks) * timebase.numer / timebase.denom)
    }

    private func executablePath(of pid: pid_t) -> String? {
        var buf = [CChar](repeating: 0, count: Self.pathBufferSize)
        return proc_pidpath(pid, &buf, UInt32(buf.count)) > 0 ? String(cString: buf) : nil
    }

    private func name(of pid: pid_t) -> String {
        var buf = [CChar](repeating: 0, count: Self.nameBufferSize)
        let len = proc_name(pid, &buf, UInt32(buf.count))
        return len > 0 ? String(cString: buf) : "pid \(pid)"
    }
}
