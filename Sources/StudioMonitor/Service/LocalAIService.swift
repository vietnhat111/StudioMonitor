import Foundation
import StudioCore

/// Hỏi Ollama và LM Studio trên chính máy này: model nào đang nạp, và đo tốc độ khi người dùng bấm.
/// Chỉ hỏi khi trang AI đang mở. Gọi và nhận kết quả trên main thread.
final class LocalAIService {
    var onState: ((AIEngine, AIEngineState) -> Void)?

    private var timer: Timer?
    private static let pollInterval: TimeInterval = 5
    private static let pollTimeout: TimeInterval = 3
    /// Model lớn có thể phải nạp lại trước khi trả lời.
    private static let benchmarkTimeout: TimeInterval = 180
    private static let httpOK = 200
    private static let httpNeedsKey: Set<Int> = [401, 403]

    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.connectionProxyDictionary = [:]   // gọi trong máy, không đi qua proxy
        return URLSession(configuration: c)
    }()

    var isRunning: Bool { timer != nil }

    func start() {
        guard timer == nil else { return }
        poll()
        timer = Timer.scheduledTimer(withTimeInterval: Self.pollInterval, repeats: true) { [weak self] _ in self?.poll() }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func poll() {
        for engine in AIEngine.allCases {
            let url = engine.baseURL.appendingPathComponent(LocalAIProtocol.modelsPath(engine))
            send(URLRequest(url: url, timeoutInterval: Self.pollTimeout)) { [weak self] status, data in
                guard let self, self.isRunning else { return }
                self.onState?(engine, Self.state(engine, status: status, data: data))
            }
        }
    }

    private static func state(_ engine: AIEngine, status: Int?, data: Data?) -> AIEngineState {
        guard let status else { return .offline }
        if httpNeedsKey.contains(status) { return .locked }
        guard status == httpOK, let data, let models = LocalAIProtocol.models(engine, data) else { return .offline }
        return .online(models)
    }

    func benchmark(_ model: LocalAIModel, completion: @escaping (AISpeedResult?) -> Void) {
        let url = model.engine.baseURL.appendingPathComponent(LocalAIProtocol.benchmarkPath(model.engine))
        var request = URLRequest(url: url, timeoutInterval: Self.benchmarkTimeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = LocalAIProtocol.benchmarkBody(model)
        send(request) { status, data in
            guard status == Self.httpOK, let data else { return completion(nil) }
            completion(LocalAIProtocol.speed(model, data, at: Date().timeIntervalSince1970))
        }
    }

    /// `status` nil = không kết nối được.
    private func send(_ request: URLRequest, completion: @escaping (Int?, Data?) -> Void) {
        session.dataTask(with: request) { data, response, _ in
            let status = (response as? HTTPURLResponse)?.statusCode
            DispatchQueue.main.async { completion(status, data) }
        }.resume()
    }
}
