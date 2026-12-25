import Darwin
import Foundation
import IOKit
import StudioCore

/// Tốc độ mạng: cộng bộ đếm 64-bit của các giao diện vật lý (en*), bỏ loopback/VPN để không đếm trùng.
final class NetworkSampler {
    private var rate = CounterPairRate()
    private var totals = SessionTotals()
    private var interface: NetworkInterface?
    private var ticksSinceInterfaceRead = Int.max
    /// Đọc lại tên giao diện/IP mỗi N lần lấy mẫu (ít khi đổi).
    private static let interfaceRefreshTicks = 15

    func sample(time: TimeInterval) -> (rates: IORates, totals: SessionTotals, interface: NetworkInterface?) {
        if ticksSinceInterfaceRead >= Self.interfaceRefreshTicks {
            interface = Self.primaryInterface()
            ticksSinceInterfaceRead = 0
        }
        ticksSinceInterfaceRead += 1
        guard let (inBytes, outBytes) = readCounters() else { return (.zero, totals, interface) }
        totals.add(inCounter: inBytes, outCounter: outBytes)
        let r = rate.update(a: inBytes, b: outBytes, time: time)
        return (IORates(inPerSecond: r.a, outPerSecond: r.b), totals, interface)
    }

    /// Giao diện en* đầu tiên có IPv4 (thường là Ethernet en0 trên Mac Studio, rồi Wi-Fi).
    private static func primaryInterface() -> NetworkInterface? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return nil }
        defer { freeifaddrs(head) }
        var candidates: [NetworkInterface] = []
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let ptr = cursor {
            defer { cursor = ptr.pointee.ifa_next }
            let ifa = ptr.pointee
            guard let addr = ifa.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) else { continue }
            let flags = Int32(bitPattern: ifa.ifa_flags)
            guard (flags & IFF_UP) != 0, (flags & IFF_LOOPBACK) == 0 else { continue }
            let name = String(cString: ifa.ifa_name)
            guard name.hasPrefix("en") else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count),
                              nil, 0, NI_NUMERICHOST) == 0 else { continue }
            candidates.append(NetworkInterface(name: name, ipv4: String(cString: host)))
        }
        return candidates.sorted { $0.name < $1.name }.first
    }

    private func readCounters() -> (UInt64, UInt64)? {
        var totalIn: UInt64 = 0
        var totalOut: UInt64 = 0
        let ok = SystemAPI.forEachInterface { name, data in
            guard name.hasPrefix("en") else { return }
            totalIn &+= data.ifi_ibytes
            totalOut &+= data.ifi_obytes
        }
        return ok ? (totalIn, totalOut) : nil
    }
}

/// Tốc độ đọc/ghi ổ đĩa (IOBlockStorageDriver) và dung lượng trống của ổ khởi động.
final class DiskSampler {
    private enum Key {
        static let stats = "Statistics"
        static let read = "Bytes (Read)"
        static let write = "Bytes (Write)"
    }
    private var rate = CounterPairRate()
    private let rootURL = URL(fileURLWithPath: "/")

    func sample(time: TimeInterval) -> (rates: IORates, space: DiskSpace?, totals: ByteTotals) {
        var read: UInt64 = 0
        var write: UInt64 = 0
        SystemAPI.forEachService(matching: "IOBlockStorageDriver") { service in
            guard let stats = SystemAPI.dictionaryProperty(service, Key.stats) else { return }
            read &+= SystemAPI.uint64(stats, Key.read) ?? 0
            write &+= SystemAPI.uint64(stats, Key.write) ?? 0
        }
        let r = rate.update(a: read, b: write, time: time)
        return (IORates(inPerSecond: r.a, outPerSecond: r.b), readSpace(), ByteTotals(read: read, written: write))
    }

    private func readSpace() -> DiskSpace? {
        guard let values = try? rootURL.resourceValues(forKeys: [
            .volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey,
        ]), let total = values.volumeTotalCapacity,
              let free = values.volumeAvailableCapacityForImportantUsage else { return nil }
        return DiskSpace(free: UInt64(max(0, free)), total: UInt64(max(0, total)))
    }
}
