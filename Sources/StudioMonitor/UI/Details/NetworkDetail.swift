import StudioCore
import SwiftUI

/// Trang và bảng Mạng: tốc độ, độ trễ, lịch sử kết nối, chi tiết đường mạng.
struct NetworkDetail: View {
    let ctx: DetailContext
    @Environment(\.isWideDetail) private var wide

    var body: some View {
        statusBar
        HStack(spacing: 12) {
            HeroStat(caption: "Tải xuống", value: Format.rate(ctx.snapshot.network.inPerSecond),
                     color: Theme.inbound, symbol: "arrow.down")
                .frame(maxWidth: .infinity, alignment: .leading)
            HeroStat(caption: "Tải lên", value: Format.rate(ctx.snapshot.network.outPerSecond),
                     color: Theme.outbound, symbol: "arrow.up")
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        SparkArea(series: [SparkSeries(values: ctx.values { $0.networkIn }, color: Theme.inbound, name: "Xuống"),
                           SparkSeries(values: ctx.values { $0.networkOut }, color: Theme.outbound, name: "Lên")],
                  mirrored: true,
                  topLabel: "\(ctx.peakCaption): \(Format.rate(ctx.peak { max($0.networkIn, $0.networkOut) } ?? 0))",
                  bottomLabel: ctx.ago, hover: ctx.hover { Format.rate($0) })
        if wide {
            DetailSections(sections: sections)
        } else {
            if ctx.networkCheck { ConnectionHistory(ctx: ctx, showsList: false) }
            VStack(spacing: Theme.rowSpacing) {
                if ctx.networkCheck { latencyRow }
                totals
                addresses
            }
        }
    }

    // MARK: Trạng thái

    /// (đang ổn?, chữ). Có đường mạng mà không ra được Internet thì nói rõ, vì lỗi nằm ở router hoặc nhà mạng.
    private var status: (ok: Bool, text: String) {
        if let o = ctx.network.ongoing, ctx.internet.isOnline {
            let since = Date(timeIntervalSince1970: o.time).formatted(.dateTime.hour().minute())
            return (false, "\(o.cause.title) · từ \(since)")
        }
        return (ctx.internet.isOnline, ctx.internet.text + (ctx.network.details?.viaVPN == true ? " · qua VPN" : ""))
    }

    private var statusBar: some View {
        let color = Theme.level(status.ok ? .normal : .critical)
        return HStack(spacing: 7) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(status.text).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(status.ok ? Color.primary : color)
                .lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
        // Còn hiện thì còn báo; đóng trang là tác vụ tự huỷ và phần đo trở lại nhịp thưa.
        .task {
            while !Task.isCancelled {
                ctx.renewNetworkViewer()
                try? await Task.sleep(nanoseconds: UInt64(NetworkProbeService.viewerRenewal * 1_000_000_000))
            }
        }
    }

    // MARK: Các mục

    private var sections: [AnyView] {
        var out = [AnyView(latencySection), AnyView(historySection),
                   AnyView(DetailSection(title: "Kết nối") { VStack(spacing: Theme.rowSpacing) { addresses } })]
        // Chung một ô để cột phải cao gần bằng cột trái, dù có Wi-Fi hay không.
        out.append(AnyView(VStack(spacing: 22) {
            if let wifi = ctx.network.details?.wifi { wifiSection(wifi) }
            DetailSection(title: "Lưu lượng từ khi mở app") { VStack(spacing: Theme.rowSpacing) { totals } }
        }))
        return out
    }

    private var latest: NetworkProbe? { ctx.network.probes.last }

    private var latencyRow: some View {
        InfoRow(label: "Độ trễ", value: Format.milliseconds(latest?.latency),
                valueColor: UsageLevel.forLatency(latest?.latency) == .normal ? nil : Theme.level(.forLatency(latest?.latency)))
    }

    @ViewBuilder
    private var latencySection: some View {
        DetailSection(title: "Độ trễ", trailing: "tới 1.1.1.1 (Cloudflare)") {
            if ctx.networkCheck {
                SparkArea(series: [SparkSeries(values: ctx.values { $0.latency }, color: Theme.tint)],
                          hover: ctx.hover { Format.milliseconds($0) })
                    .environment(\.sparkHeight, Theme.sectionChartHeight)
                let stats = LatencyStats.make(ctx.network.probes)
                VStack(spacing: Theme.rowSpacing) {
                    latencyRow
                    InfoRow(label: "Trung bình gần đây", value: Format.milliseconds(stats?.average))
                    InfoRow(label: "Độ dao động (jitter)", value: Format.milliseconds(stats?.jitter))
                    InfoRow(label: "Tỉ lệ đo thất bại",
                            value: Format.percentRounded(LatencyStats.failedFraction(ctx.network.probes)))
                }
            } else {
                offNote
            }
        }
    }

    @ViewBuilder
    private var historySection: some View {
        DetailSection(title: "Lịch sử kết nối", trailing: ctx.range.title) {
            if ctx.networkCheck { ConnectionHistory(ctx: ctx, showsList: true) } else { offNote }
        }
    }

    private var offNote: some View {
        Text("Đang tắt. Bật ở Cài đặt → Chung → Mạng.").font(Theme.labelFont).foregroundStyle(.secondary)
    }

    private func wifiSection(_ w: WiFiInfo) -> some View {
        DetailSection(title: "Wi-Fi", trailing: w.standardText) {
            VStack(spacing: Theme.rowSpacing) {
                InfoRow(label: "Tín hiệu", value: w.signalText, valueColor: w.level == .normal ? nil : Theme.level(w.level))
                if w.noise < 0 { InfoRow(label: "Nhiễu nền (noise)", value: "\(w.noise) dBm") }
                InfoRow(label: "Kênh", value: w.channelText)
                InfoRow(label: "Tốc độ liên kết (Tx)", value: Format.linkSpeed(w.megabits * 1_000_000))
                InfoRow(label: "Bảo mật", value: w.securityText)
            }
        }
    }

    @ViewBuilder
    private var totals: some View {
        InfoRow(label: wide ? "Đã tải xuống" : "Đã tải xuống từ khi mở app",
                value: Format.bytes(ctx.snapshot.networkTotals.inBytes), dot: Theme.inbound)
        InfoRow(label: wide ? "Đã tải lên" : "Đã tải lên từ khi mở app",
                value: Format.bytes(ctx.snapshot.networkTotals.outBytes), dot: Theme.outbound)
    }

    @ViewBuilder
    private var addresses: some View {
        let details = ctx.network.details
        if let i = ctx.snapshot.networkInterface {
            InfoRow(label: "Giao diện mạng", value: i.name)
            if let speed = details?.wiredSpeed { InfoRow(label: "Tốc độ liên kết Ethernet", value: Format.linkSpeed(Double(speed))) }
            InfoRow(label: "IP nội bộ", value: i.ipv4 ?? Format.placeholder)
        }
        if wide {
            if let router = details?.router { InfoRow(label: "Router", value: router) }
            if let dns = details?.dns, !dns.isEmpty { InfoRow(label: "DNS", value: dns.prefix(2).joined(separator: ", ")) }
        }
        publicIP
    }

    private var publicIP: some View {
        HStack(spacing: 6) {
            Text("IP công cộng").font(Theme.labelFont).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            if case .value(let ip) = ctx.publicIP {
                Text(ip).font(Theme.valueFont).textSelection(.enabled)
            } else {
                Button(ctx.publicIP.text, action: ctx.fetchPublicIP)
                    .buttonStyle(.link).font(Theme.valueFont)
                    .disabled(ctx.publicIP == .loading)
            }
        }
    }
}

/// Dải ô có mạng / chậm / mất mạng theo khoảng đang chọn, kèm danh sách các lần mất mạng.
private struct ConnectionHistory: View {
    let ctx: DetailContext
    let showsList: Bool
    private static let listLimit = 5
    private static let cellHeight: CGFloat = 22

    var body: some View {
        let cells = ConnectionStrip.cells(ctx.chart, total: ctx.range.slotCount)
        let uptime = ConnectionStrip.uptime(ctx.chart)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 2) {
                ForEach(cells.indices, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1.5).fill(color(cells[i])).frame(maxWidth: .infinity)
                }
            }
            .frame(height: Self.cellHeight)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Tỉ lệ thời gian có Internet: \(uptime.map(ConnectionStrip.uptimeText) ?? "chưa có số liệu")")
            HStack(spacing: 10) {
                Text(uptime.map { "Thời gian có Internet: \(ConnectionStrip.uptimeText($0))" } ?? "Đang thu thập số liệu")
                    .font(Theme.captionFont).foregroundStyle(.secondary)
                Spacer(minLength: 4)
                if showsList {
                    legend("Tốt", .good); legend("Độ trễ cao", .slow); legend("Mất kết nối", .down)
                }
            }
            if showsList { list }
        }
    }

    @ViewBuilder
    private var list: some View {
        let ongoing = ctx.network.ongoing
        let past = ctx.network.outages
        if ongoing == nil, past.isEmpty {
            Text("Không ghi nhận lần mất kết nối nào trong 7 ngày qua.").font(Theme.labelFont).foregroundStyle(.secondary)
        } else {
            VStack(spacing: Theme.rowSpacing) {
                if let ongoing { row(ongoing, isOngoing: true) }
                ForEach(past.prefix(Self.listLimit)) { row($0, isOngoing: false) }
            }
            if past.count > Self.listLimit {
                Text("Tổng cộng \(past.count) lần mất kết nối trong 7 ngày qua").font(Theme.captionFont).foregroundStyle(.secondary)
            }
        }
    }

    private func row(_ o: NetworkOutage, isOngoing: Bool) -> some View {
        InfoRow(label: Date(timeIntervalSince1970: o.time).formatted(HistoryRange.week.hoverTimeStyle) + " · " + o.cause.title,
                value: isOngoing ? "đang diễn ra" : ThrottleReport.duration(o.duration),
                valueColor: isOngoing ? Theme.level(.critical) : nil)
    }

    private func legend(_ text: String, _ cell: ConnectionCell) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 1.5).fill(color(cell)).frame(width: 8, height: 8)
            Text(text).font(Theme.captionFont).foregroundStyle(.secondary)
        }
    }

    private func color(_ cell: ConnectionCell) -> Color {
        switch cell {
        case .unknown: return Color.secondary.opacity(0.18)
        case .good: return Theme.level(.normal)
        case .slow: return Theme.level(.warning)
        case .down: return Theme.level(.critical)
        }
    }
}
