import Foundation
import Network

/// Trạng thái Internet hiển thị trên giao diện.
enum InternetStatus: Equatable {
    case unknown
    case online(String)   // kiểu kết nối: "Ethernet", "Wi-Fi"…
    case offline

    var isOnline: Bool { if case .online = self { return true } else { return false } }

    var text: String {
        switch self {
        case .unknown: return "Đang kiểm tra…"
        case .online(let type): return "Đã kết nối · \(type)"
        case .offline: return "Mất kết nối Internet"
        }
    }
}

enum PublicIPState: Equatable {
    case hidden
    case loading
    case value(String)
    case failed

    var text: String {
        switch self {
        case .hidden: return "Bấm để xem"
        case .loading: return "Đang lấy…"
        case .value(let ip): return ip
        case .failed: return "Không lấy được"
        }
    }
}

/// Theo dõi có/mất Internet (NWPathMonitor) và lấy IP công cộng khi người dùng yêu cầu.
/// IP công cộng chỉ lấy khi bấm nút (gửi một yêu cầu tới api.ipify.org), không tự động.
final class ConnectivityService {
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "studio.monitor.connectivity", qos: .utility)
    private static let publicIPURL = URL(string: "https://api.ipify.org")!

    /// Gọi trên main thread.
    var onStatus: ((InternetStatus) -> Void)?

    func start() {
        monitor.pathUpdateHandler = { [weak self] path in
            let status: InternetStatus
            if path.status == .satisfied {
                if path.usesInterfaceType(.wiredEthernet) { status = .online("Ethernet") }
                else if path.usesInterfaceType(.wifi) { status = .online("Wi-Fi") }
                else if path.usesInterfaceType(.cellular) { status = .online("Di động") }
                else { status = .online("Khác") }
            } else {
                status = .offline
            }
            DispatchQueue.main.async { self?.onStatus?(status) }
        }
        monitor.start(queue: queue)
    }

    func stop() { monitor.cancel() }

    /// Đọc được từ mọi luồng.
    var isLinkUp: Bool { monitor.currentPath.status == .satisfied }

    func fetchPublicIP(completion: @escaping (PublicIPState) -> Void) {
        var request = URLRequest(url: Self.publicIPURL, timeoutInterval: 10)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        URLSession.shared.dataTask(with: request) { data, response, _ in
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            let text = data.flatMap { String(data: $0, encoding: .utf8) }?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let state: PublicIPState = ok && !(text ?? "").isEmpty && (text ?? "").count < 64 ? .value(text!) : .failed
            DispatchQueue.main.async { completion(state) }
        }.resume()
    }
}
