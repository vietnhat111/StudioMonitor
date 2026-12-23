import Foundation
import StudioCore

/// Lưu bản ghi có mốc thời gian xuống ổ đĩa (JSON từng dòng) trong ~/Library/Application Support/StudioMonitor/.
/// Mọi thao tác tệp chạy trên hàng đợi riêng. Dòng hỏng bị bỏ qua; dữ liệu quá cũ bị cắt khi ghi gọn lại.
final class RecordStore<Record: TimedRecord> {
    private let queue: DispatchQueue
    private let fileURL: URL
    private let keep: TimeInterval
    private let compactEvery: Int
    private var appendsSinceCompact = 0

    /// `compactEvery`: ghi gọn lại sau mỗi chừng này lần thêm (ghi thưa để đỡ hao SSD).
    init(fileName: String, keep: TimeInterval = HistoryRetention.keep, compactEvery: Int) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("StudioMonitor", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        fileURL = base.appendingPathComponent(fileName)
        queue = DispatchQueue(label: "studio.monitor.store." + fileName, qos: .utility)
        self.keep = keep
        self.compactEvery = compactEvery
    }

    /// Đọc toàn bộ (đã bỏ dữ liệu quá cũ, xếp theo thời gian), trả kết quả trên main thread.
    func load(completion: @escaping ([Record]) -> Void) {
        queue.async { [self] in
            let records = readKept()
            DispatchQueue.main.async { completion(records) }
        }
    }

    func append(_ record: Record) {
        queue.async { [self] in write(record) }
    }

    /// Ghi xong mới trả về — chỉ dùng lúc thoát app.
    func appendNow(_ record: Record) {
        queue.sync { write(record) }
    }

    func removeAll() {
        queue.async { [self] in try? FileManager.default.removeItem(at: fileURL) }
    }

    // MARK: chỉ gọi trên `queue`

    private func write(_ record: Record) {
        let line = Data(RecordLines.encode([record]).utf8)
        guard !line.isEmpty else { return }
        if let handle = try? FileHandle(forWritingTo: fileURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: line)
        } else {
            try? line.write(to: fileURL, options: .atomic)
        }
        appendsSinceCompact += 1
        if appendsSinceCompact >= compactEvery {
            appendsSinceCompact = 0
            try? RecordLines.encode(readKept()).write(to: fileURL, atomically: true, encoding: .utf8)
        }
    }

    private func readKept() -> [Record] {
        let text = (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
        return RecordLines.pruned(RecordLines.decode(text), now: Date().timeIntervalSince1970, keep: keep)
            .sorted { $0.time < $1.time }
    }
}
