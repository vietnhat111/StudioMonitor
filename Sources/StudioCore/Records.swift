import Foundation

/// Bản ghi có mốc thời gian, lưu từng dòng JSON và tự cắt khi quá cũ.
public protocol TimedRecord: Codable, Sendable {
    /// Giây kể từ 1970.
    var time: TimeInterval { get }
}

extension HistoryBucket: TimedRecord {}

/// Đọc / ghi / cắt danh sách bản ghi — một chỗ cho mọi tệp nhật ký.
public enum RecordLines {
    /// Cho phép lệch giờ nhẹ về tương lai (đồng hồ máy vừa chỉnh).
    static let futureTolerance: TimeInterval = HistoryRetention.bucketWidth

    public static func decode<R: TimedRecord>(_ text: String, as type: R.Type = R.self) -> [R] {
        let decoder = JSONDecoder()
        return text.split(separator: "\n").compactMap { try? decoder.decode(R.self, from: Data($0.utf8)) }
    }

    public static func encode<R: TimedRecord>(_ records: [R]) -> String {
        let encoder = JSONEncoder()
        return records.compactMap { try? encoder.encode($0) }.map { String(decoding: $0, as: UTF8.self) + "\n" }.joined()
    }

    public static func pruned<R: TimedRecord>(_ records: [R], now: TimeInterval, keep: TimeInterval) -> [R] {
        records.filter { $0.time >= now - keep && $0.time <= now + futureTolerance }
    }
}
