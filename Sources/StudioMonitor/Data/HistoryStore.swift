import Foundation
import StudioCore

/// Lưu lịch sử theo phút xuống ổ đĩa (JSON từng dòng) trong
/// ~/Library/Application Support/StudioMonitor/history.jsonl. Mọi thao tác file chạy trên hàng đợi riêng.
/// Dòng hỏng bị bỏ qua; quá 7 ngày bị cắt khi ghi gọn lại.
final class HistoryStore {
    private let queue = DispatchQueue(label: "studio.monitor.history", qos: .utility)
    private let fileURL: URL
    private var appendsSinceCompact = 0
    /// Ghi gọn lại (bỏ dòng cũ) sau mỗi chừng này lần thêm (~1 giờ).
    private static let compactEvery = 60

    init(directory: URL? = nil) {
        let base = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("StudioMonitor", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        fileURL = base.appendingPathComponent("history.jsonl")
    }

    /// Đọc toàn bộ (đã cắt bỏ dữ liệu quá cũ), trả kết quả trên main thread.
    func load(completion: @escaping ([HistoryBucket]) -> Void) {
        queue.async { [fileURL] in
            let decoder = JSONDecoder()
            let text = (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
            let buckets = text.split(separator: "\n").compactMap { line in
                try? decoder.decode(HistoryBucket.self, from: Data(line.utf8))
            }.sorted { $0.time < $1.time }
            let kept = HistoryDownsampler.pruned(buckets, now: Date().timeIntervalSince1970)
            DispatchQueue.main.async { completion(kept) }
        }
    }

    func append(_ bucket: HistoryBucket) {
        queue.async { [weak self] in
            guard let self, let data = try? JSONEncoder().encode(bucket) else { return }
            let line = data + Data("\n".utf8)
            if let handle = try? FileHandle(forWritingTo: self.fileURL) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: line)
            } else {
                try? line.write(to: self.fileURL, options: .atomic)
            }
            self.appendsSinceCompact += 1
            if self.appendsSinceCompact >= Self.compactEvery {
                self.appendsSinceCompact = 0
                self.compact()
            }
        }
    }

    /// Chỉ gọi trên `queue`.
    private func compact() {
        let decoder = JSONDecoder()
        let encoder = JSONEncoder()
        let text = (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
        let buckets = text.split(separator: "\n").compactMap { try? decoder.decode(HistoryBucket.self, from: Data($0.utf8)) }
        let kept = HistoryDownsampler.pruned(buckets, now: Date().timeIntervalSince1970)
        let lines = kept.compactMap { try? encoder.encode($0) }.map { String(decoding: $0, as: UTF8.self) }
        try? (lines.joined(separator: "\n") + "\n").write(to: fileURL, atomically: true, encoding: .utf8)
    }
}
