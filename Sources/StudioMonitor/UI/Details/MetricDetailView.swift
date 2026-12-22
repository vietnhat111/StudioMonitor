import StudioCore
import SwiftUI

/// Nội dung chi tiết của một chỉ số — dùng chung cho popover và ô trong dashboard.
struct MetricDetailView: View {
    let kind: MenuBarItemKind
    var showProcesses = false
    @EnvironmentObject private var model: AppModel

    var body: some View {
        if let s = model.snapshot {
            let ctx = DetailContext(snapshot: s, chart: model.chart, times: model.chartTimes, range: model.settings.range,
                                    info: model.systemInfo, showProcesses: showProcesses,
                                    sampleInterval: model.settings.sampleInterval,
                                    electricityPrice: model.settings.electricityPrice,
                                    batteryThreshold: model.settings.lowBatteryPercent,
                                    internet: model.internet, publicIP: model.publicIP,
                                    fetchPublicIP: { [model] in model.fetchPublicIP() })
            VStack(alignment: .leading, spacing: Theme.sectionSpacing) {
                switch kind {
                case .cpu: CPUDetail(ctx: ctx)
                case .gpu: GPUDetail(ctx: ctx)
                case .memory: MemoryDetail(ctx: ctx)
                case .temperature: TemperatureDetail(ctx: ctx)
                case .network: NetworkDetail(ctx: ctx)
                case .disk: DiskDetail(ctx: ctx)
                case .fan: FanDetail(ctx: ctx)
                case .power: PowerDetail(ctx: ctx)
                case .battery: BatteryDetail(ctx: ctx)
                }
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, minHeight: 120)
        }
    }

    /// Dòng phụ dưới tiêu đề (popover, ô dashboard).
    static func subtitle(_ kind: MenuBarItemKind, _ s: MetricsSnapshot?, _ info: SystemInfo) -> String {
        switch kind {
        case .cpu: return [info.chip, info.coreSummary].filter { !$0.isEmpty }.joined(separator: " · ")
        case .gpu: return info.gpuCores.map { "\($0) nhân GPU" } ?? info.chip
        case .memory: return "\(Format.bytes(info.memoryBytes)) bộ nhớ hợp nhất"
        case .temperature: return s.map { "\($0.temperatures.sensorCount) cảm biến" } ?? ""
        case .network:
            guard let i = s?.networkInterface else { return "Không có kết nối" }
            return [i.name, i.ipv4].compactMap { $0 }.joined(separator: " · ")
        case .disk: return "Ổ khởi động"
        case .fan: return s.map { $0.fans.isEmpty ? "Không đọc được" : "\($0.fans.count) quạt" } ?? ""
        case .power: return "Toàn bộ máy"
        case .battery:
            guard let s else { return "" }
            return s.bluetooth.isEmpty ? "Không có thiết bị" : "\(s.bluetooth.count) thiết bị"
        }
    }
}

struct DetailContext {
    let snapshot: MetricsSnapshot
    let chart: [HistoryBucket?]
    let times: [Date]
    let range: HistoryRange
    let info: SystemInfo
    let showProcesses: Bool
    let sampleInterval: TimeInterval
    let electricityPrice: Double
    let batteryThreshold: Int
    let internet: InternetStatus
    let publicIP: PublicIPState
    let fetchPublicIP: () -> Void

    func values(_ f: (HistoryBucket) -> Double?) -> [Double?] { chart.map { $0.flatMap(f) } }
    func peak(_ f: (HistoryBucket) -> Double?) -> Double? { HistoryDownsampler.peak(chart, f) }
    func average(_ f: (HistoryBucket) -> Double?) -> Double? { HistoryDownsampler.average(chart, f) }
    var ago: String { range.agoCaption }
    /// Chú thích rê chuột cho biểu đồ lịch sử.
    func hover(_ format: @escaping (Double) -> String) -> ChartHover {
        ChartHover(times: times, format: format, timeStyle: range.hoverTimeStyle)
    }
    var peakCaption: String { "Đỉnh \(range.title)" }
}

// MARK: - CPU

private struct CPUDetail: View {
    let ctx: DetailContext

    var body: some View {
        let s = ctx.snapshot
        let color = Theme.accent(.cpu)
        HStack(spacing: 16) {
            PercentRing(fraction: s.cpuTotal, color: color, caption: "đang dùng")
            VStack(spacing: Theme.rowSpacing) {
                InfoRow(label: "Người dùng", value: Format.percent(s.cpuLoad.user), dot: color)
                InfoRow(label: "Hệ thống", value: Format.percent(s.cpuLoad.system), dot: Theme.cpuSystem)
                InfoRow(label: "Nhàn rỗi", value: Format.percent(max(0, 1 - s.cpuTotal)), dot: Color.secondary.opacity(0.4))
                InfoRow(label: "Máy đã chạy", value: Uptime.describe(ProcessInfo.processInfo.systemUptime))
            }
        }
        SparkArea(series: [SparkSeries(values: ctx.values { $0.cpu }, color: color, name: "Tổng"),
                           SparkSeries(values: ctx.values { $0.cpuSystem }, color: Theme.cpuSystem, name: "Hệ thống", fill: false)],
                  maxValue: 1, topLabel: "100%", bottomLabel: ctx.ago, hover: ctx.hover(Format.percent))
        if !s.cores.isEmpty {
            ThinDivider()
            SectionTitle(title: "Từng nhân", trailing: "\(s.cores.count) nhân")
            CoreHistogram(cores: s.cores, highTitle: ctx.info.performanceTitle, lowTitle: ctx.info.efficiencyTitle)
        }
        if s.loadAverage.count == 3 {
            ThinDivider()
            SectionTitle(title: "Tải trung bình", trailing: "tiến trình chờ chạy")
            HStack {
                ForEach(0..<3, id: \.self) { i in
                    VStack(spacing: 2) {
                        Text(["1 phút", "5 phút", "15 phút"][i]).font(Theme.captionFont).foregroundStyle(.secondary)
                        Text(String(format: "%.2f", s.loadAverage[i])).font(.system(size: 17, weight: .semibold).monospacedDigit())
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        if let chip = s.chip, !chip.clusters.isEmpty || chip.cpuPower != nil {
            ThinDivider()
            SectionTitle(title: "Tần số & điện năng")
            VStack(spacing: Theme.rowSpacing) {
                ForEach(chip.clusters) { c in
                    HStack(spacing: 10) {
                        Text(c.name).font(Theme.labelFont).foregroundStyle(.secondary).frame(width: 82, alignment: .leading)
                        LevelBar(fraction: c.fraction, color: Theme.tint)
                        Text(Format.frequency(c.mhz)).font(Theme.valueFont).frame(width: 74, alignment: .trailing)
                    }
                }
                if let w = chip.cpuPower { InfoRow(label: "Điện năng CPU", value: Format.preciseWatts(w)) }
            }
        }
        if ctx.showProcesses {
            ThinDivider()
            SectionTitle(title: "Dùng CPU nhiều nhất")
            ProcessMiniList(processes: s.processes, sort: .cpu)
        }
    }
}

// MARK: - GPU

private struct GPUDetail: View {
    let ctx: DetailContext

    var body: some View {
        let color = Theme.accent(.gpu)
        let gpu = ctx.snapshot.gpu
        HStack(spacing: 16) {
            PercentRing(fraction: gpu?.device ?? 0, color: color, caption: "đang dùng")
            VStack(spacing: Theme.rowSpacing) {
                InfoRow(label: "Render", value: gpu?.renderer.map(Format.percent) ?? Format.placeholder, dot: color)
                InfoRow(label: "Bộ nhớ GPU", value: gpu?.memoryBytes.map { Format.bytes($0) } ?? Format.placeholder)
                InfoRow(label: "Số nhân", value: ctx.info.gpuCores.map { "\($0)" } ?? Format.placeholder)
                if let chip = ctx.snapshot.chip {
                    if let mhz = chip.gpuMHz { InfoRow(label: "Tần số", value: Format.frequency(mhz)) }
                    if let w = chip.gpuPower { InfoRow(label: "Điện năng GPU", value: Format.preciseWatts(w)) }
                    if let w = chip.anePower { InfoRow(label: "Neural Engine (ANE)", value: Format.preciseWatts(w)) }
                }
            }
        }
        SparkArea(series: [SparkSeries(values: ctx.values { $0.gpu }, color: color)], maxValue: 1, topLabel: "100%", bottomLabel: ctx.ago,
                  hover: ctx.hover(Format.percent))
    }
}

// MARK: - Bộ nhớ

private struct MemoryDetail: View {
    let ctx: DetailContext

    var body: some View {
        let s = ctx.snapshot
        let m = s.memory
        let color = Theme.accent(.memory)
        let total = Double(max(1, m.total))
        let free = m.total > m.used ? m.total - m.used : 0
        HStack(spacing: 16) {
            PercentRing(fraction: m.fraction, color: color, caption: "đã dùng")
            VStack(spacing: Theme.rowSpacing) {
                InfoRow(label: "Đã dùng", value: Format.bytes(m.used))
                InfoRow(label: "Còn trống", value: Format.bytes(free))
                InfoRow(label: "Swap", value: Format.bytes(s.swapUsed),
                        valueColor: s.swapUsed > 0 ? Theme.level(.warning) : nil)
                if let p = s.memoryFreePercent {
                    InfoRow(label: "Áp lực", value: MemoryPressureText.describe(freePercent: p),
                            valueColor: Theme.level(MemoryPressureText.level(freePercent: p)))
                }
            }
        }
        SegmentBar(segments: [
            Segment(label: "Ứng dụng", fraction: Double(m.app) / total, value: Format.bytes(m.app),
                    color: Theme.memApp),
            Segment(label: "Wired", fraction: Double(m.wired) / total, value: Format.bytes(m.wired),
                    color: Theme.memWired),
            Segment(label: "Nén", fraction: Double(m.compressed) / total, value: Format.bytes(m.compressed),
                    color: Theme.memCompressed),
            Segment(label: "Cache", fraction: 0, value: Format.bytes(m.cached),
                    color: Theme.memCache),
        ])
        SparkArea(series: [SparkSeries(values: ctx.values { $0.memory }, color: color)], maxValue: 1, topLabel: "100%", bottomLabel: ctx.ago,
                  hover: ctx.hover(Format.percent))
        if ctx.showProcesses {
            ThinDivider()
            SectionTitle(title: "Dùng bộ nhớ nhiều nhất")
            ProcessMiniList(processes: s.processes, sort: .memory)
        }
    }
}

/// Chữ mô tả áp lực bộ nhớ theo % trống của hệ thống.
enum MemoryPressureText {
    static func level(freePercent: Int) -> UsageLevel {
        if freePercent < 15 { return .critical }
        if freePercent < 35 { return .warning }
        return .normal
    }

    /// "Thấp · 31%" — % áp lực = 100 − % bộ nhớ hệ thống còn rảnh (giống Stats).
    static func describe(freePercent: Int) -> String {
        let word: String
        switch level(freePercent: freePercent) {
        case .normal: word = "Thấp"
        case .warning: word = "Trung bình"
        case .critical: word = "Cao"
        }
        return "\(word) · \(max(0, min(100, 100 - freePercent)))%"
    }
}

// MARK: - Nhiệt độ

private struct TemperatureDetail: View {
    let ctx: DetailContext

    var body: some View {
        let t = ctx.snapshot.temperatures
        let lvl = UsageLevel.forCelsius(t.primary)
        HStack(alignment: .center, spacing: 16) {
            RingGauge(fraction: (t.primary ?? 0) / Theme.temperatureScaleMax, color: Theme.level(lvl)) {
                VStack(spacing: 0) {
                    Text(Format.celsius(t.primary)).font(Theme.ringFont)
                    Text("chip").font(.system(size: 9, weight: .medium)).foregroundStyle(.secondary)
                }
            }
            VStack(spacing: Theme.rowSpacing) {
                InfoRow(label: "Nóng nhất", value: Format.celsius(t.primary), valueColor: Theme.level(lvl))
                InfoRow(label: "Trung bình nhân CPU", value: Format.celsius(t.cpuAverage))
                if let gpu = t.gpuMax { InfoRow(label: "GPU", value: Format.celsius(gpu)) }
                InfoRow(label: ctx.peakCaption, value: Format.celsius(ctx.peak { $0.temperature }))
                if let p = ctx.snapshot.thermalPressure {
                    InfoRow(label: "Áp lực nhiệt", value: p.title, valueColor: Theme.level(p.level))
                }
            }
        }
        SparkArea(series: [SparkSeries(values: ctx.values { $0.temperature }, color: Theme.accent(.temperature))],
                  maxValue: Theme.temperatureScaleMax, topLabel: "\(Int(Theme.temperatureScaleMax))°C", bottomLabel: ctx.ago,
                  hover: ctx.hover { Format.celsius($0) })
        if !t.top.isEmpty {
            ThinDivider()
            SectionTitle(title: "Cảm biến nóng nhất")
            VStack(spacing: 6) {
                ForEach(t.top, id: \.name) { r in
                    HStack(spacing: 8) {
                        Text(r.name).font(Theme.labelFont).foregroundStyle(.secondary)
                            .frame(width: 100, alignment: .leading).lineLimit(1)
                        LevelBar(fraction: r.celsius / Theme.temperatureScaleMax,
                                 color: Theme.level(.forCelsius(r.celsius)))
                        Text(Format.preciseCelsius(r.celsius)).font(Theme.valueFont).frame(width: 52, alignment: .trailing)
                    }
                }
            }
        }
    }
}

// MARK: - Mạng

private struct NetworkDetail: View {
    let ctx: DetailContext

    var body: some View {
        let s = ctx.snapshot
        HStack(spacing: 7) {
            Circle().fill(ctx.internet.isOnline ? Theme.level(.normal) : Theme.level(.critical))
                .frame(width: 8, height: 8)
            Text(ctx.internet.text).font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(ctx.internet.isOnline ? Color.primary : Theme.level(.critical))
            Spacer()
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background((ctx.internet.isOnline ? Theme.level(.normal) : Theme.level(.critical)).opacity(0.1),
                    in: RoundedRectangle(cornerRadius: 8))
        HStack(spacing: 12) {
            HeroStat(caption: "Tải xuống", value: Format.rate(s.network.inPerSecond),
                     color: Theme.inbound, symbol: "arrow.down")
                .frame(maxWidth: .infinity, alignment: .leading)
            HeroStat(caption: "Tải lên", value: Format.rate(s.network.outPerSecond),
                     color: Theme.outbound, symbol: "arrow.up")
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        SparkArea(series: [SparkSeries(values: ctx.values { $0.networkIn }, color: Theme.inbound, name: "Xuống"),
                           SparkSeries(values: ctx.values { $0.networkOut }, color: Theme.outbound, name: "Lên")],
                  mirrored: true,
                  topLabel: "\(ctx.peakCaption) \(Format.compactRate(ctx.peak { max($0.networkIn, $0.networkOut) } ?? 0))/s",
                  bottomLabel: ctx.ago, hover: ctx.hover { Format.rate($0) })
        VStack(spacing: Theme.rowSpacing) {
            InfoRow(label: "Đã tải xuống (phiên)", value: Format.bytes(s.networkTotals.inBytes), dot: Theme.inbound)
            InfoRow(label: "Đã tải lên (phiên)", value: Format.bytes(s.networkTotals.outBytes), dot: Theme.outbound)
            if let i = s.networkInterface {
                InfoRow(label: "Giao diện", value: i.name)
                InfoRow(label: "IP trong mạng", value: i.ipv4 ?? Format.placeholder)
            }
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
}

// MARK: - Ổ đĩa

private struct DiskDetail: View {
    let ctx: DetailContext

    var body: some View {
        let s = ctx.snapshot
        let color = Theme.accent(.disk)
        HStack(spacing: 16) {
            PercentRing(fraction: s.diskSpace?.usedFraction ?? 0, color: color, caption: "đã dùng")
            VStack(spacing: Theme.rowSpacing) {
                InfoRow(label: "Còn trống", value: s.diskSpace.map { Format.bytes($0.free) } ?? Format.placeholder)
                InfoRow(label: "Dung lượng", value: s.diskSpace.map { Format.bytes($0.total) } ?? Format.placeholder)
                InfoRow(label: "Đọc", value: Format.rate(s.disk.inPerSecond), dot: Theme.inbound)
                InfoRow(label: "Ghi", value: Format.rate(s.disk.outPerSecond), dot: Theme.outbound)
            }
        }
        VStack(spacing: Theme.rowSpacing) {
            if let t = s.diskTotals {
                InfoRow(label: "Đã đọc từ lúc bật máy", value: Format.bytes(t.read))
                InfoRow(label: "Đã ghi từ lúc bật máy", value: Format.bytes(t.written))
            }
            if let h = s.ssd {
                InfoRow(label: "Tuổi thọ SSD còn", value: "\(h.lifeLeftPercent)%",
                        valueColor: h.needsAttention ? Theme.level(.critical) : nil)
            }
            if let ssd = s.temperatures.ssd {
                InfoRow(label: "Nhiệt độ SSD", value: Format.celsius(ssd),
                        valueColor: UsageLevel.forCelsius(ssd) == .normal ? nil : Theme.level(.forCelsius(ssd)))
            }
        }
        SparkArea(series: [SparkSeries(values: ctx.values { $0.diskRead }, color: Theme.inbound, name: "Đọc"),
                           SparkSeries(values: ctx.values { $0.diskWrite }, color: Theme.outbound, name: "Ghi")],
                  mirrored: true,
                  topLabel: "\(ctx.peakCaption) \(Format.compactRate(ctx.peak { max($0.diskRead, $0.diskWrite) } ?? 0))/s",
                  bottomLabel: ctx.ago, hover: ctx.hover { Format.rate($0) })
        if ctx.showProcesses {
            ThinDivider()
            SectionTitle(title: "Đọc / ghi nhiều nhất")
            ProcessMiniList(processes: s.processes, sort: .disk)
        }
    }
}

// MARK: - Quạt

private struct FanDetail: View {
    let ctx: DetailContext

    var body: some View {
        let fans = ctx.snapshot.fans
        if fans.isEmpty {
            Text("Không đọc được quạt trên máy này.").font(Theme.labelFont).foregroundStyle(.secondary)
        } else {
            HStack(spacing: 18) {
                ForEach(fans) { fan in
                    VStack(spacing: 6) {
                        RingGauge(fraction: fan.percentOfMax ?? fan.fraction ?? 0, color: Theme.accent(.fan), size: 76) {
                            VStack(spacing: 0) {
                                Text(String(format: "%.0f", fan.rpm)).font(Theme.ringFont)
                                Text("rpm").font(.system(size: 9, weight: .medium)).foregroundStyle(.secondary)
                            }
                        }
                        Text(fan.name + (fan.percentOfMax.map { " · \(Format.percentRounded($0))" } ?? ""))
                            .font(Theme.captionFont).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            VStack(spacing: Theme.rowSpacing) {
                ForEach(fans) { fan in
                    InfoRow(label: "\(fan.name) tối thiểu / tối đa",
                            value: "\(Format.rpm(fan.minRPM)) / \(Format.rpm(fan.maxRPM))")
                }
            }
        }
    }
}

// MARK: - Điện năng

private struct PowerDetail: View {
    let ctx: DetailContext

    var body: some View {
        let color = Theme.accent(.power)
        let avg = ctx.average { $0.power }
        let peak = ctx.peak { $0.power }
        let energy = EnergyEstimate.wattHours(ctx.values { $0.power },
                                              slotSeconds: ctx.range.slotSeconds(sampleInterval: ctx.sampleInterval))
        HStack(alignment: .bottom, spacing: 12) {
            HeroStat(caption: "Hiện tại", value: Format.watts(ctx.snapshot.systemPower),
                     color: color, symbol: "bolt.fill")
            Spacer()
            VStack(alignment: .trailing, spacing: Theme.rowSpacing) {
                InfoRow(label: "Trung bình", value: Format.watts(avg))
                InfoRow(label: "Đỉnh", value: Format.watts(peak))
                InfoRow(label: "Đã dùng", value: EnergyEstimate.format(energy))
            }
            .frame(width: 170)
        }
        SparkArea(series: [SparkSeries(values: ctx.values { $0.power }, color: color)],
                  topLabel: Format.watts(peak.map { $0 * 1.15 }), bottomLabel: ctx.ago,
                  hover: ctx.hover { Format.watts($0) })
        VStack(spacing: Theme.rowSpacing) {
            InfoRow(label: "Tiền điện trong khoảng này",
                    value: ElectricityCost.format(ElectricityCost.cost(wattHours: energy, price: ctx.electricityPrice)))
            InfoRow(label: "Nếu bật cả tháng như vậy",
                    value: ElectricityCost.format(ElectricityCost.monthly(watts: avg, price: ctx.electricityPrice)))
        }
        if let chip = ctx.snapshot.chip,
           chip.cpuPower != nil || chip.gpuPower != nil || chip.anePower != nil || chip.dramPower != nil {
            ThinDivider()
            SectionTitle(title: "Từng phần của chip")
            VStack(spacing: Theme.rowSpacing) {
                if let w = chip.cpuPower { InfoRow(label: "CPU", value: Format.preciseWatts(w)) }
                if let w = chip.gpuPower { InfoRow(label: "GPU", value: Format.preciseWatts(w)) }
                if let w = chip.anePower { InfoRow(label: "Neural Engine (ANE)", value: Format.preciseWatts(w)) }
                if let w = chip.dramPower { InfoRow(label: "Bộ nhớ (RAM)", value: Format.preciseWatts(w)) }
            }
        }
        if let r = ctx.snapshot.powerRails {
            ThinDivider()
            SectionTitle(title: "Nguồn vào (DC In)")
            VStack(spacing: Theme.rowSpacing) {
                if let v = r.voltage { InfoRow(label: "Điện áp", value: String(format: "%.2f V", v)) }
                if let a = r.current { InfoRow(label: "Dòng điện", value: String(format: "%.2f A", a)) }
                if let w = r.power { InfoRow(label: "Công suất", value: String(format: "%.2f W", w)) }
            }
        }
        if ctx.showProcesses {
            ThinDivider()
            SectionTitle(title: "App tốn điện nhất", trailing: "chỉ tính CPU")
            ProcessMiniList(processes: ctx.snapshot.processes, sort: .power)
        }
    }
}

// MARK: - Pin Bluetooth

private struct BatteryDetail: View {
    let ctx: DetailContext

    var body: some View {
        let devices = ctx.snapshot.bluetooth
        if devices.isEmpty {
            HStack(spacing: 10) {
                Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 20)).foregroundStyle(.secondary)
                Text("Chưa thấy thiết bị Bluetooth nào báo pin. Chuột, bàn phím, AirPods đang kết nối sẽ hiện ở đây.")
                    .font(Theme.labelFont).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        } else {
            VStack(spacing: 12) {
                ForEach(devices) { d in BatteryDeviceRow(device: d, threshold: ctx.batteryThreshold) }
            }
            Text("Báo khi pin còn dưới \(ctx.batteryThreshold)%.").font(Theme.captionFont).foregroundStyle(.secondary)
        }
    }
}

private struct BatteryDeviceRow: View {
    let device: BluetoothDevice
    let threshold: Int

    var body: some View {
        let level = MenuBarContentBuilder.batteryLevel(device.lowest, threshold: threshold)
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: device.kind.symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Theme.accent(.battery))
                .frame(width: 32, height: 32)
                .background(Theme.accent(.battery).opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(device.name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                    Spacer()
                    Text(device.lowest.map { "\($0)%" } ?? Format.placeholder)
                        .font(Theme.valueFont).foregroundStyle(level == .normal ? Color.primary : Theme.level(level))
                }
                if device.levels.count == 1, let l = device.levels.first {
                    LevelBar(fraction: Double(l.percent) / 100, color: batteryColor(l.percent))
                } else {
                    HStack(spacing: 10) {
                        ForEach(device.levels, id: \.label) { l in
                            VStack(alignment: .leading, spacing: 2) {
                                LevelBar(fraction: Double(l.percent) / 100, color: batteryColor(l.percent))
                                Text("\(l.label ?? "Pin") \(l.percent)%").font(.system(size: 9.5)).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }

    private func batteryColor(_ p: Int) -> Color {
        let lvl = MenuBarContentBuilder.batteryLevel(p, threshold: threshold)
        return lvl == .normal ? Theme.level(.normal) : Theme.level(lvl)
    }
}
