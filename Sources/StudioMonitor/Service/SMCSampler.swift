import Foundation
import IOKit
import StudioCore

/// Đọc quạt và công suất điện từ AppleSMC (không cần quyền admin).
/// Chỉ dùng trên hàng đợi lấy mẫu. Không mở được SMC → trả rỗng, app vẫn chạy.
final class SMCSampler {
    private var connection: io_connect_t = 0
    private var opened = false
    private var keyInfoCache: [UInt32: SMCKeyInfo] = [:]
    private var missingKeys: Set<UInt32> = []
    private var fanCount: Int?
    /// Tốc độ tối thiểu, tối đa của quạt không đổi: đọc một lần.
    private var fanLimits: [Int: (min: Double?, max: Double?)] = [:]
    /// Khoá công suất toàn máy đã đọc được; lần sau chỉ đọc khoá này.
    private var powerKey: String?
    private let coreMap = CoreSensorMap.forChip(SystemAPI.sysctlString("machdep.cpu.brand_string") ?? "")
    private let highTitle = CoreClusterName.title(SystemAPI.sysctlString("hw.perflevel0.name") ?? "Performance")
    private let lowTitle = CoreClusterName.title(SystemAPI.sysctlString("hw.perflevel1.name") ?? "Efficiency")

    deinit {
        if connection != 0 { IOServiceClose(connection) }
    }

    func sample() -> (fans: [FanReading], power: Double?, rails: PowerRails?, dram: Double?) {
        guard open() else { return ([], nil, nil, nil) }
        if fanCount == nil {
            fanCount = min(SMCKey.maxFans, max(0, Int(read(SMCKey.fanCount) ?? 0)))
        }
        let count = fanCount ?? 0
        let fans: [FanReading] = (0..<count).compactMap { i in
            guard let rpm = read(SMCKey.fanActual(i)) else { return nil }
            let limits = fanLimits[i] ?? (read(SMCKey.fanMin(i)), read(SMCKey.fanMax(i)))
            fanLimits[i] = limits
            return FanReading(id: i, rpm: max(0, rpm), minRPM: limits.min, maxRPM: limits.max,
                              name: fanName(i, count: count))
        }
        let rails = PowerRails(voltage: read(SMCKey.dcInVoltage), current: read(SMCKey.dcInCurrent),
                               power: read(SMCKey.dcInPower))
        let totals: [Double]
        if let powerKey {
            totals = [read(powerKey)].compactMap { $0 }
        } else {
            let found = SMCKey.systemPowerCandidates.compactMap { key in read(key).map { (key, $0) } }
            powerKey = (found.first { $0.1 > 0 } ?? found.first)?.0
            totals = found.map(\.1)
        }
        let dram = SMCKey.dramPower.compactMap { read($0) }.filter { $0.isFinite && $0 >= 0 }
        return (fans, totals.first { $0 > 0 } ?? totals.first.map { max(0, $0) }, rails.isEmpty ? nil : rails,
                dram.isEmpty ? nil : dram.reduce(0, +))
    }

    /// Nhiệt độ trong từng nhân CPU / cụm GPU; rỗng nếu chip chưa có bảng khoá.
    func coreTemperatures() -> CoreTemperatures {
        guard let coreMap, open() else { return CoreTemperatures() }
        return coreMap.readings(highTitle: highTitle, lowTitle: lowTitle, read: read)
    }

    private func open() -> Bool {
        if opened { return connection != 0 }
        opened = true
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }
        if IOServiceOpen(service, mach_task_self_, 0, &connection) != KERN_SUCCESS { connection = 0 }
        return connection != 0
    }

    /// Tên quạt không đổi → đọc một lần rồi nhớ.
    private var fanNames: [Int: String] = [:]

    private func fanName(_ i: Int, count: Int) -> String {
        if let cached = fanNames[i] { return cached }
        let smcName = readBytes(SMCKey.fanID(i)).flatMap { FanNames.parseID($0.bytes) }
        let name = FanNames.title(index: i, count: count, smcName: smcName)
        fanNames[i] = name
        return name
    }

    private func read(_ key: String) -> Double? {
        guard let raw = readBytes(key) else { return nil }
        return SMCDecoder.decode(type: raw.type, bytes: raw.bytes)
    }

    private func readBytes(_ key: String) -> (type: UInt32, bytes: [UInt8])? {
        let code = FourCC.code(key)
        guard !missingKeys.contains(code) else { return nil }
        guard let info = keyInfo(code) else { missingKeys.insert(code); return nil }

        var input = SMCParamStruct()
        input.key = code
        input.keyInfo.dataSize = info.dataSize
        input.data8 = SMCCommand.readKey
        guard let output = call(&input) else { return nil }
        let size = min(Int(info.dataSize), SMCParamStruct.byteCapacity)
        return (info.dataType, Array(output.byteArray.prefix(size)))
    }

    private func keyInfo(_ code: UInt32) -> SMCKeyInfo? {
        if let cached = keyInfoCache[code] { return cached }
        var input = SMCParamStruct()
        input.key = code
        input.data8 = SMCCommand.getKeyInfo
        guard let output = call(&input), output.keyInfo.dataSize > 0 else { return nil }
        keyInfoCache[code] = output.keyInfo
        return output.keyInfo
    }

    private func call(_ input: inout SMCParamStruct) -> SMCParamStruct? {
        var output = SMCParamStruct()
        var outputSize = MemoryLayout<SMCParamStruct>.stride
        let result = IOConnectCallStructMethod(connection, SMCCommand.kernelIndex,
                                               &input, MemoryLayout<SMCParamStruct>.stride,
                                               &output, &outputSize)
        guard result == KERN_SUCCESS, output.result == 0 else { return nil }
        return output
    }
}
