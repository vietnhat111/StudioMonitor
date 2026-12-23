import Foundation

/// Phần mềm chạy AI ngay trên máy mà app nhận ra.
public enum AIEngine: String, CaseIterable, Identifiable, Codable, Sendable {
    case ollama, lmStudio
    public var id: String { rawValue }
    public var title: String { self == .ollama ? "Ollama" : "LM Studio" }

    /// Cổng mặc định, chỉ gọi trong máy này.
    public var baseURL: URL {
        URL(string: self == .ollama ? "http://localhost:11434" : "http://localhost:1234")!
    }
}

/// Một model đang nạp trong bộ nhớ.
public struct LocalAIModel: Identifiable, Equatable, Sendable {
    public var id: String { engine.rawValue + "/" + key }
    public let engine: AIEngine
    /// Tên dùng khi gọi API.
    public let key: String
    public let name: String
    public let bytes: Double?
    public let contextLength: Int?
    /// "7B · Q4_K_M".
    public let detail: String

    public init(engine: AIEngine, key: String, name: String, bytes: Double?, contextLength: Int?, detail: String) {
        self.engine = engine; self.key = key; self.name = name; self.bytes = bytes
        self.contextLength = contextLength; self.detail = detail
    }
}

public enum AIEngineState: Equatable, Sendable {
    case checking, offline
    /// Đang chạy nhưng đòi khoá API.
    case locked
    case online([LocalAIModel])

    public var models: [LocalAIModel] { if case .online(let m) = self { return m } else { return [] } }
}

/// Kết quả một lần đo tốc độ.
public struct AISpeedResult: TimedRecord, Equatable, Identifiable {
    public var id: TimeInterval { time }
    public let time: TimeInterval
    public let engine: AIEngine
    public let model: String
    public let tokensPerSecond: Double
    public let tokens: Int

    public init(time: TimeInterval, engine: AIEngine, model: String, tokensPerSecond: Double, tokens: Int) {
        self.time = time; self.engine = engine; self.model = model
        self.tokensPerSecond = tokensPerSecond; self.tokens = tokens
    }

    public static func format(_ v: Double) -> String { Format.decimal(v, v < 10 ? 1 : 0) + " token/giây" }
}

/// Dựng yêu cầu và đọc trả lời của Ollama / LM Studio. Dữ liệu lạ hoặc thiếu → nil, không đoán.
public enum LocalAIProtocol {
    static let benchmarkTokens = 128
    static let benchmarkPrompt = "Write a short paragraph about how a computer keeps itself cool."

    public static func modelsPath(_ engine: AIEngine) -> String { engine == .ollama ? "api/ps" : "api/v1/models" }
    public static func benchmarkPath(_ engine: AIEngine) -> String { engine == .ollama ? "api/generate" : "api/v1/chat" }

    public static func benchmarkBody(_ model: LocalAIModel) -> Data? {
        let body: [String: Any]
        switch model.engine {
        case .ollama:
            body = ["model": model.key, "prompt": benchmarkPrompt, "stream": false,
                    "options": ["num_predict": benchmarkTokens]]
        case .lmStudio:
            body = ["model": model.key, "input": benchmarkPrompt, "stream": false, "store": false,
                    "max_output_tokens": benchmarkTokens]
        }
        return try? JSONSerialization.data(withJSONObject: body)
    }

    public static func models(_ engine: AIEngine, _ data: Data) -> [LocalAIModel]? {
        guard let list = object(data)?["models"] as? [[String: Any]] else { return nil }
        switch engine {
        case .ollama:
            return list.compactMap { m in
                guard let name = m["name"] as? String ?? m["model"] as? String else { return nil }
                let d = m["details"] as? [String: Any]
                return LocalAIModel(engine: .ollama, key: name, name: name, bytes: number(m["size"]),
                                    contextLength: number(m["context_length"]).map { Int($0) },
                                    detail: join(d?["parameter_size"], d?["quantization_level"]))
            }
        case .lmStudio:
            return list.flatMap { m -> [LocalAIModel] in
                guard m["type"] as? String == "llm" else { return [] }
                return (m["loaded_instances"] as? [[String: Any]] ?? []).compactMap { i in
                    guard let id = i["id"] as? String else { return nil }
                    let config = i["config"] as? [String: Any]
                    return LocalAIModel(engine: .lmStudio, key: id, name: m["display_name"] as? String ?? id,
                                        bytes: number(m["size_bytes"]),
                                        contextLength: number(config?["context_length"]).map { Int($0) },
                                        detail: join(m["params_string"], (m["quantization"] as? [String: Any])?["name"]))
                }
            }
        }
    }

    public static func speed(_ model: LocalAIModel, _ data: Data, at time: TimeInterval) -> AISpeedResult? {
        guard let root = object(data) else { return nil }
        let tps: Double, tokens: Double
        switch model.engine {
        case .ollama:
            // eval_duration tính bằng nano giây.
            guard let n = number(root["eval_count"]), let nanos = number(root["eval_duration"]), nanos > 0 else { return nil }
            tokens = n; tps = n / (nanos / 1e9)
        case .lmStudio:
            guard let stats = root["stats"] as? [String: Any], let speed = number(stats["tokens_per_second"]) else { return nil }
            tokens = number(stats["total_output_tokens"]) ?? 0; tps = speed
        }
        guard tps > 0, tps.isFinite else { return nil }
        return AISpeedResult(time: time, engine: model.engine, model: model.name, tokensPerSecond: tps, tokens: Int(tokens))
    }

    private static func object(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    /// Chỉ nhận số không âm, trong khoảng đổi sang Int an toàn.
    private static func number(_ v: Any?) -> Double? {
        guard let d = (v as? NSNumber)?.doubleValue, d.isFinite, d >= 0, d < 1e18 else { return nil }
        return d
    }

    private static func join(_ parts: Any?...) -> String {
        parts.compactMap { $0 as? String }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
