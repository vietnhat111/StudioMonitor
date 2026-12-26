import StudioCore
import SwiftUI

// Các thẻ phần cứng của dashboard: giảm tốc vì nhiệt, sức khoẻ SSD, cổng kết nối.

/// Tiêu đề thẻ: tên + chú thích nhạt.
struct CardHeader: View {
    let title: String
    var note = ""

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(Theme.titleFont)
            Text(note).font(Theme.captionFont).foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
    }
}

struct EmptyNote: View {
    let text: String
    var body: some View {
        Text(text).font(Theme.labelFont).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Giảm tốc vì nhiệt

struct ThrottleCard: View {
    let pressure: ThermalPressure?
    let report: ThrottleReport
    private static let limit = 6

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader(title: "Giảm xung do nhiệt (thermal throttling)", note: "7 ngày qua")
            if let pressure {
                InfoRow(label: "Áp lực nhiệt hiện tại", value: pressure.title, valueColor: Theme.level(pressure.level))
            }
            if report.trackedMinutes == 0 {
                EmptyNote(text: "Chưa có số liệu. Mỗi lần macOS giảm xung nhịp chip do nhiệt sẽ được ghi ở đây.")
            } else if report.episodes.isEmpty {
                EmptyNote(text: "Không có lần giảm xung nào trong \(InsightEngine.duration(report.trackedMinutes)) theo dõi.")
            } else {
                InfoRow(label: "Tổng thời gian giảm xung", value: ThrottleReport.duration(report.totalSeconds))
                ThinDivider()
                ForEach(report.episodes.prefix(Self.limit)) { row($0) }
            }
        }
    }

    private func row(_ e: ThrottleEpisode) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Date(timeIntervalSince1970: e.start).formatted(HistoryRange.week.hoverTimeStyle)).font(Theme.valueFont)
                Text(e.cause).font(Theme.captionFont).foregroundStyle(.secondary)
            }
            Spacer()
            Text([e.peakTemperature.map { Format.celsius($0) }, e.peakFanRPM.map { "\(Int($0)) rpm" }]
                .compactMap { $0 }.joined(separator: " · "))
                .font(Theme.labelFont).foregroundStyle(.secondary)
            Text(ThrottleReport.duration(e.seconds)).font(Theme.valueFont).frame(width: 90, alignment: .trailing)
        }
    }
}

// MARK: - SSD

struct SSDHealthCard: View {
    let health: SSDHealth?
    let dailyWrites: Double?
    let swapOutBytes: UInt64?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader(title: "Sức khoẻ SSD", note: health?.name ?? "")
            if let h = health {
                HStack(alignment: .top, spacing: 24) {
                    RingGauge(fraction: Double(h.lifeLeftPercent) / 100,
                              color: h.needsAttention ? Theme.level(.critical) : Theme.tint) {
                        VStack(spacing: 0) {
                            Text("\(h.lifeLeftPercent)%").font(Theme.ringFont)
                            Text("còn lại").font(.system(size: 9, weight: .medium)).foregroundStyle(.secondary)
                        }
                    }
                    VStack(spacing: Theme.rowSpacing) {
                        InfoRow(label: "Thời gian dùng còn lại", value: SSDLifespan.describe(SSDLifespan.forecast(h, dailyWrites: dailyWrites)))
                        InfoRow(label: "Ghi trung bình mỗi ngày", value: dailyWrites.map(bytes) ?? "Cần đủ 1 ngày số liệu")
                        InfoRow(label: "Tổng đã ghi / đã đọc", value: "\(bytes(h.bytesWritten)) / \(bytes(h.bytesRead))")
                        InfoRow(label: "Khối dự phòng còn lại", value: "\(h.availableSpare)%")
                        InfoRow(label: "Lỗi toàn vẹn dữ liệu", value: "\(h.mediaErrors)",
                                valueColor: h.mediaErrors > 0 ? Theme.level(.critical) : nil)
                        InfoRow(label: "Tắt nguồn không an toàn", value: "\(h.unsafeShutdowns) lần")
                        if let swapOutBytes {
                            InfoRow(label: "Ghi swap từ khi khởi động", value: Format.bytes(swapOutBytes))
                        }
                    }
                }
                EmptyNote(text: "Thời gian dùng còn lại là ước tính, dựa trên mức hao mòn SMART và lượng ghi trung bình mỗi ngày.")
            } else {
                EmptyNote(text: "Không đọc được dữ liệu SMART của SSD trong máy.")
            }
        }
    }

    private func bytes(_ v: Double) -> String { Format.bytes(v) }
}

// MARK: - Cổng kết nối

struct PortsPage: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let ports = model.snapshot?.ports ?? PortsSnapshot()
        VStack(spacing: 16) {
            ForEach(ports.slowStorage) { warning($0) }
            GlassCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        CardHeader(title: "Thunderbolt / USB4")
                        Button { model.refreshPorts() } label: { Label("Làm mới", systemImage: "arrow.clockwise") }
                            .buttonStyle(.plain).font(Theme.captionFont).foregroundStyle(Theme.tint)
                    }
                    if ports.thunderbolt.isEmpty {
                        EmptyNote(text: "Đang đọc, hoặc macOS không báo cổng Thunderbolt nào.")
                    }
                    ForEach(ports.thunderbolt) { p in
                        row(symbol: p.isConnected ? "bolt.horizontal.circle.fill" : "bolt.horizontal.circle",
                            active: p.isConnected, title: "Cổng \(p.number)",
                            detail: p.devices.isEmpty ? (p.isConnected ? "Có thiết bị" : "Không có thiết bị Thunderbolt")
                                : p.devices.joined(separator: " → "),
                            value: p.speedText, color: nil)
                    }
                }
            }
            GlassCard {
                VStack(alignment: .leading, spacing: 12) {
                    let devices = ports.usb.filter { !$0.isHub }
                    let hubs = ports.usb.filter(\.isHub)
                    CardHeader(title: "Thiết bị USB", note: "\(devices.count) thiết bị")
                    if devices.isEmpty { EmptyNote(text: "Không có thiết bị USB nào.") }
                    ForEach(devices) { d in
                        row(symbol: d.isStorage ? "externaldrive" : "cable.connector",
                            active: true, title: d.name, detail: d.vendor ?? "",
                            value: USBSpeed.describe(d.mbps), color: d.isSlowStorage ? Theme.level(.warning) : nil)
                    }
                    if !hubs.isEmpty {
                        ThinDivider()
                        EmptyNote(text: "\(hubs.count) hub USB, nhanh nhất \(USBSpeed.describe(hubs.compactMap(\.mbps).max())), tính cả hub tích hợp trong màn hình hoặc dock. Chuột, bàn phím, tai nghe chạy 12 Mb/s là bình thường.")
                    }
                }
            }
        }
    }

    private func warning(_ d: USBDevice) -> some View {
        GlassCard(padding: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.level(.warning))
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(d.name) đang kết nối ở \(USBSpeed.describe(d.mbps))").font(Theme.titleFont)
                    EmptyNote(text: "Nếu ổ hỗ trợ USB 3 trở lên, hãy đổi cáp, bỏ hub hoặc cắm sang cổng khác. Nếu ổ chỉ hỗ trợ USB 2 thì tốc độ này là bình thường.")
                }
            }
        }
    }

    private func row(symbol: String, active: Bool, title: String, detail: String, value: String, color: Color?) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 16)).frame(width: 24)
                .foregroundStyle(active ? Theme.tint : Color.secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                if !detail.isEmpty {
                    Text(detail).font(Theme.captionFont).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Text(value).font(Theme.valueFont).foregroundStyle(color ?? Color.primary)
        }
    }
}
