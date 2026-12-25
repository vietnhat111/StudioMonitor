import CoreWLAN
import Darwin
import Foundation
import StudioCore
import SystemConfiguration

/// Đo độ trễ ra Internet theo nhịp và đọc chi tiết kết nối khi có người xem.
/// Mọi trạng thái chỉ dùng trên `queue`; kết quả trả về trên main thread.
///
/// Đo bằng thời gian bắt tay TCP: gửi vài gói rất nhỏ, không kèm dữ liệu nào, và không cần quyền
/// (ping ICMP hay bị tường lửa chặn, còn ping vào router thì macOS hỏi quyền "Mạng cục bộ").
final class NetworkProbeService {
    struct Target { let host: String; let port: String }

    /// Cloudflare, Google, rồi Cloudflare qua IPv6. Chỉ hỏi địa chỉ sau khi địa chỉ trước không trả lời.
    private static let defaultTargets = [Target(host: "1.1.1.1", port: "443"), Target(host: "8.8.8.8", port: "443"),
                                         Target(host: "2606:4700:4700::1111", port: "443")]
    /// Máy build đặt biến này ("127.0.0.1:8443") để thử lúc mất mạng.
    private static let targets: [Target] = {
        guard let raw = ProcessInfo.processInfo.environment["STUDIO_PROBE_TARGET"], let cut = raw.lastIndex(of: ":") else { return defaultTargets }
        return [Target(host: String(raw[..<cut]), port: String(raw[raw.index(after: cut)...]))]
    }()
    private static let timeout: TimeInterval = 1.5
    /// Trang Mạng báo "đang xem" vài giây một lần; quá hạn này thì coi như đã đóng.
    static let viewerRenewal: TimeInterval = 5
    private static let viewerLease: TimeInterval = 12

    private let queue = DispatchQueue(label: "studio.monitor.probe", qos: .utility)
    private var timer: DispatchSourceTimer?
    private var enabled = false
    private var viewerUntil: TimeInterval = 0
    private var lastFailed = false
    private let isLinkUp: () -> Bool

    /// Gọi trên main thread.
    var onProbe: ((NetworkProbe) -> Void)?
    var onDetails: ((NetworkDetails) -> Void)?

    init(isLinkUp: @escaping () -> Bool) { self.isLinkUp = isLinkUp }

    func setEnabled(_ on: Bool) {
        queue.async { [self] in
            guard on != enabled else { return }
            enabled = on
            lastFailed = false
            if on { schedule(after: 0) }
        }
    }

    func renewViewer() {
        queue.async { [self] in
            let wasWatching = isWatched
            viewerUntil = SystemAPI.monotonicSeconds() + Self.viewerLease
            if !wasWatching { schedule(after: 0) }
        }
    }

    func stop() {
        queue.async { [self] in
            enabled = false
            timer?.cancel()
            timer = nil
        }
    }

    // MARK: chỉ gọi trên `queue`

    private var isWatched: Bool { SystemAPI.monotonicSeconds() < viewerUntil }

    private func schedule(after delay: TimeInterval) {
        timer?.cancel()
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + delay, leeway: .milliseconds(delay > ConnectionRules.activeInterval ? 1_000 : 200))
        t.setEventHandler { [weak self] in self?.tick() }
        timer = t
        t.resume()
    }

    private func tick() {
        if enabled {
            let probe = measure()
            lastFailed = probe.latency == nil
            DispatchQueue.main.async { [weak self] in self?.onProbe?(probe) }
        }
        let watched = isWatched
        if watched {
            let details = Self.readDetails()
            DispatchQueue.main.async { [weak self] in self?.onDetails?(details) }
        }
        guard enabled || watched else { timer = nil; return }
        schedule(after: lastFailed || watched ? ConnectionRules.activeInterval : ConnectionRules.idleInterval)
    }

    private func measure() -> NetworkProbe {
        let time = Date().timeIntervalSince1970
        guard isLinkUp() else { return NetworkProbe(time: time, latency: nil, linkUp: false) }
        for target in Self.targets {
            if let ms = Self.handshake(target) { return NetworkProbe(time: time, latency: ms) }
        }
        return NetworkProbe(time: time, latency: nil)
    }

    /// Mili giây để nối TCP; nil nếu không nối được trong `timeout`.
    private static func handshake(_ target: Target) -> Double? {
        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = SOCK_STREAM
        var list: UnsafeMutablePointer<addrinfo>?
        // Địa chỉ dạng số: không hỏi DNS, nhưng vẫn đúng ở mạng chỉ có IPv6 (macOS tự đổi địa chỉ).
        guard getaddrinfo(target.host, target.port, &hints, &list) == 0, let info = list else { return nil }
        defer { freeaddrinfo(list) }
        let fd = socket(info.pointee.ai_family, info.pointee.ai_socktype, info.pointee.ai_protocol)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL, 0) | O_NONBLOCK)
        let start = SystemAPI.monotonicSeconds()
        if connect(fd, info.pointee.ai_addr, info.pointee.ai_addrlen) != 0 {
            guard errno == EINPROGRESS else { return nil }
            var poller = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
            guard poll(&poller, 1, Int32(timeout * 1_000)) > 0 else { return nil }
            var failure: Int32 = 0
            var size = socklen_t(MemoryLayout<Int32>.size)
            guard getsockopt(fd, SOL_SOCKET, SO_ERROR, &failure, &size) == 0, failure == 0 else { return nil }
        }
        return (SystemAPI.monotonicSeconds() - start) * 1_000
    }

    // MARK: Chi tiết kết nối

    private static func readDetails() -> NetworkDetails {
        func global(_ key: String) -> [String: Any] {
            SCDynamicStoreCopyValue(nil, "State:/Network/Global/\(key)" as CFString) as? [String: Any] ?? [:]
        }
        let ipv4 = global("IPv4")
        let primary = (ipv4["PrimaryInterface"] ?? global("IPv6")["PrimaryInterface"]) as? String ?? ""
        let wifi = CWWiFiClient.shared().interface()
        let isWiFi = !primary.isEmpty && primary == wifi?.interfaceName
        return NetworkDetails(router: ipv4["Router"] as? String,
                              dns: global("DNS")["ServerAddresses"] as? [String] ?? [],
                              viaVPN: NetworkDetails.isVPN(interface: primary),
                              wiredSpeed: isWiFi ? nil : linkSpeed(of: primary),
                              wifi: wifi.flatMap(wifiInfo))
    }

    private static func linkSpeed(of name: String) -> UInt64? {
        guard name.hasPrefix("en") else { return nil }
        var speed: UInt64 = 0
        SystemAPI.forEachInterface { if $0 == name { speed = $1.ifi_baudrate } }
        return speed > 0 ? speed : nil
    }

    /// Tên mạng (SSID) không đọc ở đây: macOS bắt xin quyền Vị trí mới cho xem.
    private static func wifiInfo(_ i: CWInterface) -> WiFiInfo? {
        guard i.powerOn(), i.transmitRate() > 0, let channel = i.wlanChannel() else { return nil }
        return WiFiInfo(rssi: i.rssiValue(), noise: i.noiseMeasurement(), channel: channel.channelNumber,
                        bandCode: channel.channelBand.rawValue, widthCode: channel.channelWidth.rawValue,
                        megabits: i.transmitRate(), securityCode: i.security().rawValue, phyCode: i.activePHYMode().rawValue)
    }
}
