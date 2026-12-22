import Foundation

// Cấu trúc trao đổi với AppleSMC (tương ứng SMCKeyData_t trong C, 80 byte).
// Bố cục phải khớp C từng byte — có unit test kiểm tra kích thước và offset.

public struct SMCVersion {
    public var major: UInt8 = 0
    public var minor: UInt8 = 0
    public var build: UInt8 = 0
    public var reserved: UInt8 = 0
    public var release: UInt16 = 0
    public init() {}
}

public struct SMCPLimitData {
    public var version: UInt16 = 0
    public var length: UInt16 = 0
    public var cpuPLimit: UInt32 = 0
    public var gpuPLimit: UInt32 = 0
    public var memPLimit: UInt32 = 0
    public init() {}
}

public struct SMCKeyInfo: Equatable {
    public var dataSize: UInt32 = 0
    public var dataType: UInt32 = 0
    public var dataAttributes: UInt8 = 0
    public init() {}
}

public typealias SMCBytes = (
    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8
)

public struct SMCParamStruct {
    public var key: UInt32 = 0
    public var vers = SMCVersion()
    public var pLimitData = SMCPLimitData()
    public var keyInfo = SMCKeyInfo()
    /// Swift xếp trường kế tiếp vào phần đệm cuối của keyInfo, còn C thì không;
    /// trường đệm này đẩy `result` về đúng offset 40 như C.
    public var padding: UInt16 = 0
    public var result: UInt8 = 0
    public var status: UInt8 = 0
    public var data8: UInt8 = 0
    public var data32: UInt32 = 0
    public var bytes: SMCBytes = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                                  0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    public init() {}

    public static let byteCapacity = 32

    public var byteArray: [UInt8] {
        withUnsafeBytes(of: bytes) { Array($0) }
    }
}

public enum SMCCommand {
    public static let kernelIndex: UInt32 = 2   // kSMCHandleYPCEvent
    public static let readKey: UInt8 = 5
    public static let getKeyInfo: UInt8 = 9
}

/// Mã 4 ký tự <-> UInt32 (big-endian), vd "F0Ac".
public enum FourCC {
    public static func code(_ s: String) -> UInt32 {
        var result: UInt32 = 0
        for byte in s.utf8.prefix(4) { result = (result << 8) | UInt32(byte) }
        return result
    }

    public static func string(_ code: UInt32) -> String {
        let bytes = [24, 16, 8, 0].map { UInt8((code >> UInt32($0)) & 0xff) }
        return String(decoding: bytes, as: UTF8.self)
    }
}

public enum SMCDecoder {
    /// Giải mã giá trị SMC theo kiểu dữ liệu. Kiểu chưa hỗ trợ / thiếu byte → nil.
    public static func decode(type: UInt32, bytes: [UInt8]) -> Double? {
        func need(_ n: Int) -> Bool { bytes.count >= n }
        func be16() -> UInt16 { UInt16(bytes[0]) << 8 | UInt16(bytes[1]) }
        switch FourCC.string(type) {
        case "flt ":
            guard need(4) else { return nil }
            let bits = UInt32(bytes[0]) | UInt32(bytes[1]) << 8 | UInt32(bytes[2]) << 16 | UInt32(bytes[3]) << 24
            let v = Double(Float(bitPattern: bits))
            return v.isFinite ? v : nil
        case "fpe2":
            guard need(2) else { return nil }
            return Double(be16()) / 4
        case "sp78":
            guard need(2) else { return nil }
            return Double(Int16(bitPattern: be16())) / 256
        case "ui8 ":
            guard need(1) else { return nil }
            return Double(bytes[0])
        case "ui16":
            guard need(2) else { return nil }
            return Double(be16())
        case "ui32":
            guard need(4) else { return nil }
            let v = UInt32(bytes[0]) << 24 | UInt32(bytes[1]) << 16 | UInt32(bytes[2]) << 8 | UInt32(bytes[3])
            return Double(v)
        default:
            return nil
        }
    }
}

/// Khoá SMC dùng trong app.
public enum SMCKey {
    public static let fanCount = "FNum"
    public static let systemPower = "PSTR"
    public static func fanActual(_ i: Int) -> String { "F\(i)Ac" }
    public static func fanMin(_ i: Int) -> String { "F\(i)Mn" }
    public static func fanMax(_ i: Int) -> String { "F\(i)Mx" }
    public static func fanID(_ i: Int) -> String { "F\(i)ID" }
    public static let maxFans = 4
    /// Nguồn vào (DC In): điện áp, dòng điện, công suất.
    public static let dcInVoltage = "VD0R"
    public static let dcInCurrent = "ID0R"
    public static let dcInPower = "PDTR"
    /// Công suất cả máy: có máy để bàn trả 0 ở khoá đầu nên thử lần lượt.
    public static let systemPowerCandidates = [systemPower, dcInPower, "PD0R"]
    /// Công suất RAM theo từng đế chip.
    public static let dramPower = (1...4).map { "PZD\($0)" }
}

/// Điện áp / dòng / công suất nguồn vào đọc từ SMC; trường nào không đọc được là nil.
public struct PowerRails: Equatable, Sendable {
    public let voltage: Double?
    public let current: Double?
    public let power: Double?

    public init(voltage: Double?, current: Double?, power: Double?) {
        self.voltage = PowerRails.valid(voltage, max: 400)
        self.current = PowerRails.valid(current, max: 100)
        self.power = PowerRails.valid(power, max: 2_000)
    }

    /// Bỏ số âm / vô lý (SMC trả rác khi khoá không dùng).
    static func valid(_ v: Double?, max: Double) -> Double? {
        guard let v, v.isFinite, v >= 0, v <= max else { return nil }
        return v
    }

    public var isEmpty: Bool { voltage == nil && current == nil && power == nil }
}

public struct FanReading: Identifiable, Equatable, Sendable {
    public let id: Int
    public let rpm: Double
    public let minRPM: Double?
    public let maxRPM: Double?
    /// Tên hiển thị ("Quạt trái"…).
    public let name: String

    public init(id: Int, rpm: Double, minRPM: Double?, maxRPM: Double?, name: String? = nil) {
        self.id = id; self.rpm = rpm; self.minRPM = minRPM; self.maxRPM = maxRPM
        self.name = name ?? "Quạt \(id + 1)"
    }

    /// Tốc độ so với tốc độ tối đa (0…1), như Stats / iStat hiển thị "27%".
    public var percentOfMax: Double? {
        guard let hi = maxRPM, hi > 0 else { return nil }
        return min(1, max(0, rpm / hi))
    }

    /// Mức quay so với dải min…max (0…1); thiếu dải → nil.
    public var fraction: Double? {
        guard let lo = minRPM, let hi = maxRPM, hi > lo else { return nil }
        return min(1, max(0, (rpm - lo) / (hi - lo)))
    }
}
