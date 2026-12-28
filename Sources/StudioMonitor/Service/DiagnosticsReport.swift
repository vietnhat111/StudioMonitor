import Foundation
import StudioCore

/// Báo cáo số liệu thô để kiểm tra app đọc đúng phần cứng.
/// Không chứa tên máy, số sê-ri, địa chỉ IP, tên tiến trình hay tệp.
enum DiagnosticsReport {
    static func make(snapshot s: MetricsSnapshot?, gpuPairs: [GPUComparison.Pair], selfLines: [String], chipLines: [String]) -> String {
        let info = SystemInfoReader.read()
        var out = ["Studio Monitor \(AppInfo.versionString)", "\(info.model) · \(info.chip) · \(info.coreSummary) · \(info.osVersion)",
                   "Cụm lõi: \(info.performanceClusterName) / \(info.efficiencyClusterName)", ""] + selfLines
        guard let s else { return (out + ["Chưa có số liệu"] + chipLines).joined(separator: "\n") }

        out.append("[Áp lực nhiệt] \(s.thermalPressure?.title ?? "không đọc được")")
        out.append("[Nhiệt độ] \(s.temperatures.groups.map { "\($0.kind.title): \($0.readings.count) cảm biến, cao nhất \(Format.celsius($0.max))" }.joined(separator: "; "))")
        for g in s.temperatures.groups {
            out.append("  \(g.kind.title): " + g.readings.map { "\($0.name)=\(String(format: "%.1f", $0.celsius))" }.joined(separator: ", "))
        }
        out.append("[Tiến trình] tổng công suất CPU đọc được: \(Format.preciseWatts(s.processes.map(\.watts).reduce(0, +)))")
        out.append("[Quạt] " + s.fans.map { "\($0.name) \(Int($0.rpm)) rpm, tối đa \(Int($0.maxRPM ?? 0))" }.joined(separator: "; "))
        out.append("[Công suất máy] \(Format.preciseWatts(s.systemPower))")
        if let r = s.powerRails {
            out.append("[Nguồn vào] \(r.voltage ?? -1) V, \(r.current ?? -1) A, \(r.power ?? -1) W")
        }
        if let c = s.chip {
            out.append("[Tần số] " + (c.clusters.map { "\($0.name) \(Int($0.mhz))/\(Int($0.maxMHz)) MHz" }
                + ["GPU \(Int(c.gpuMHz ?? -1))/\(Int(c.gpuMaxMHz ?? -1)) MHz"]).joined(separator: "; "))
            out.append("[Công suất chip] CPU \(Format.preciseWatts(c.cpuPower)), GPU \(Format.preciseWatts(c.gpuPower)), ANE \(Format.preciseWatts(c.anePower)), RAM \(Format.preciseWatts(c.dramPower))")
            out.append("[Băng thông RAM] " + (c.bandwidth.map { "tổng \($0.total), CPU \($0.cpu), GPU \($0.gpu) GB/s" } ?? "không đọc được"))
        }
        out += GPUComparison.report(gpuPairs)
        if let h = s.ssd {
            out.append("[SSD] \(h.name): đã dùng \(h.percentageUsed)%, dự phòng \(h.availableSpare)%, ghi \(Format.bytes(h.bytesWritten)), \(h.powerOnHours) giờ, lỗi \(h.mediaErrors)")
        } else {
            out.append("[SSD] không đọc được SMART")
        }
        out.append("[USB]")
        out += (s.ports?.usb ?? []).map {
            "  \($0.name): \(USBSpeed.describe($0.mbps))\($0.isHub ? ", hub" : "")\($0.isStorage ? ", ổ lưu trữ" : "")"
        }
        out.append("[Thunderbolt]")
        out += (s.ports?.thunderbolt ?? []).map {
            "  Cổng \($0.number): \($0.isConnected ? "có thiết bị" : "trống"), \($0.speed ?? "-"), \($0.devices.joined(separator: " → "))"
        }
        return (out + ["", "[IOReport]"] + chipLines).joined(separator: "\n") + "\n"
    }
}
