import Foundation

/// Cảm biến nhiệt nằm trong từng nhân CPU / cụm GPU, đọc qua SMC.
/// Đây mới là nhiệt độ nhân thật; cảm biến HID "PMU tdie" chỉ đo ở đế chip nên mát hơn nhiều độ.
/// Bảng khoá theo đời chip tham khảo dự án Stats (github.com/exelban/stats, giấy phép MIT).
public struct CoreSensorMap: Equatable, Sendable {
    /// Khoá SMC theo thứ tự nhân.
    public let high: [String]
    public let low: [String]
    public let gpu: [String]

    /// "Apple M5 Max" → 5.
    public static func generation(chip: String) -> Int? {
        chip.split(separator: " ").compactMap { word -> Int? in
            word.first == "M" ? Int(word.dropFirst()) : nil
        }.first
    }

    /// nil với đời chip chưa có bảng → app dùng cảm biến HID như cũ.
    public static func forChip(_ chip: String) -> CoreSensorMap? {
        func keys(_ s: String) -> [String] { s.split(separator: " ").map(String.init) }
        switch generation(chip: chip) {
        case 1:
            return CoreSensorMap(high: keys("Tp01 Tp05 Tp0D Tp0H Tp0L Tp0P Tp0X Tp0b"), low: keys("Tp09 Tp0T"),
                                 gpu: keys("Tg05 Tg0D Tg0L Tg0T"))
        case 2:
            return CoreSensorMap(high: keys("Tp01 Tp05 Tp09 Tp0D Tp0X Tp0b Tp0f Tp0j"), low: keys("Tp1h Tp1t Tp1p Tp1l"),
                                 gpu: keys("Tg0f Tg0j"))
        case 3:
            return CoreSensorMap(high: keys("Tf04 Tf09 Tf0A Tf0B Tf0D Tf0E Tf44 Tf49 Tf4A Tf4B Tf4D Tf4E"),
                                 low: keys("Te05 Te0L Te0P Te0S"), gpu: keys("Tf14 Tf18 Tf19 Tf1A Tf24 Tf28 Tf29 Tf2A"))
        case 4:
            return CoreSensorMap(high: keys("Tp01 Tp05 Tp09 Tp0D Tp0V Tp0Y Tp0b Tp0e"), low: keys("Te05 Te0S Te09 Te0H"),
                                 gpu: keys("Tg0G Tg0H Tg1U Tg1k Tg0K Tg0L Tg0d Tg0e Tg0j Tg0k"))
        case 5:
            return CoreSensorMap(high: keys("Tp00 Tp04 Tp08 Tp0C Tp0G Tp0K"),
                                 low: keys("Tp0O Tp0R Tp0U Tp0X Tp0a Tp0d Tp0g Tp0j Tp0m Tp0p Tp0u Tp0y"),
                                 gpu: keys("Tg0U Tg0X Tg0d Tg0g Tg0j Tg1Y Tg1c Tg1g"))
        default:
            return nil
        }
    }

    /// Đọc mọi khoá bằng `read`, bỏ khoá máy không có hoặc giá trị vô lý, đánh số liền mạch.
    public func readings(highTitle: String, lowTitle: String, read: (String) -> Double?) -> CoreTemperatures {
        func collect(_ keys: [String], _ title: String) -> [TemperatureReading] {
            keys.compactMap(read).filter(TemperatureClassifier.isValid).enumerated().map {
                TemperatureReading(name: "\(title) \($0.offset + 1)", celsius: $0.element)
            }
        }
        return CoreTemperatures(cpu: collect(high, CoreClusterName.coreTitle(highTitle)) + collect(low, CoreClusterName.coreTitle(lowTitle)), gpu: collect(gpu, "GPU"))
    }
}

public struct CoreTemperatures: Equatable, Sendable {
    public let cpu: [TemperatureReading]
    public let gpu: [TemperatureReading]
    public init(cpu: [TemperatureReading] = [], gpu: [TemperatureReading] = []) { self.cpu = cpu; self.gpu = gpu }
}
