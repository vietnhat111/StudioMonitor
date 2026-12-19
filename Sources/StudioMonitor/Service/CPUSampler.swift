import Darwin
import StudioCore

/// Đọc tải CPU từng nhân qua host_processor_info. Chỉ dùng trên hàng đợi lấy mẫu.
final class CPUSampler {
    private let host = mach_host_self()
    private var previous: [CPUTicks] = []
    private var kinds: [CoreKind] = []

    func sample() -> (total: Double, cores: [CoreUsage]) {
        guard let current = readTicks(), !current.isEmpty else { return (0, []) }
        defer { previous = current }
        if kinds.count != current.count {
            kinds = CoreLayout.kinds(
                total: current.count,
                efficiency: SystemAPI.sysctlInt("hw.perflevel1.logicalcpu") ?? 0,
                performance: SystemAPI.sysctlInt("hw.perflevel0.logicalcpu") ?? 0)
        }
        let fractions = CPUUsage.fractions(previous: previous, current: current)
        let cores = fractions.enumerated().map { CoreUsage(id: $0.offset, kind: kinds[$0.offset], fraction: $0.element) }
        let total: Double
        if previous.count == current.count {
            total = CPUUsage.fraction(previous: previous.reduce(.zero, +), current: current.reduce(.zero, +))
        } else {
            total = 0
        }
        return (total, cores)
    }

    private func readTicks() -> [CPUTicks]? {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount) == KERN_SUCCESS,
              let info else { return nil }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)),
                          vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride))
        }
        let stride = Int(CPU_STATE_MAX)
        func tick(_ base: Int, _ state: Int32) -> UInt64 {
            UInt64(UInt32(bitPattern: info[base + Int(state)]))
        }
        return (0..<Int(cpuCount)).map { i in
            let base = i * stride
            return CPUTicks(user: tick(base, CPU_STATE_USER), system: tick(base, CPU_STATE_SYSTEM),
                            idle: tick(base, CPU_STATE_IDLE), nice: tick(base, CPU_STATE_NICE))
        }
    }
}
