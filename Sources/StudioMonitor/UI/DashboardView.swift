import AppKit
import StudioCore
import SwiftUI
import UniformTypeIdentifiers

/// Các trang trong thanh bên của dashboard.
enum DashboardPage: String, CaseIterable, Identifiable {
    case overview, cpu, memory, gpu, temperature, network, disk, power, battery, ports, all, journal, ai

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "Tổng quan"
        case .power: return "Công suất & Quạt"
        case .battery: return "Pin Bluetooth"
        case .all: return "Tất cả"
        case .ports: return "Cổng kết nối"
        case .journal: return "Nhật ký"
        case .ai: return "AI trên máy"
        default: return kinds[0].title
        }
    }

    var symbol: String {
        switch self {
        case .overview: return "square.grid.2x2"
        case .all: return "rectangle.grid.3x2"
        case .ports: return "cable.connector"
        case .journal: return "list.bullet.clipboard"
        case .ai: return "brain"
        default: return kinds[0].systemImage
        }
    }

    /// Các chỉ số hiện trên trang (trang chi tiết).
    var kinds: [MenuBarItemKind] {
        switch self {
        case .overview, .all, .ports, .journal, .ai: return []
        case .cpu: return [.cpu]
        case .memory: return [.memory]
        case .gpu: return [.gpu]
        case .temperature: return [.temperature]
        case .network: return [.network]
        case .disk: return [.disk]
        case .power: return [.power, .fan]
        case .battery: return [.battery]
        }
    }

    /// Trang nào kèm bảng tiến trình.
    var showsProcessTable: Bool { [.overview, .cpu, .gpu, .memory, .disk, .power, .all].contains(self) }

    /// Trang nào có biểu đồ theo khoảng thời gian (hiện nút chọn khoảng và xuất CSV).
    var usesRange: Bool { ![.ports, .journal, .ai].contains(self) }

    /// Nhóm trong thanh bên: trang chung / từng chỉ số.
    static let primary: [DashboardPage] = [.overview, .all, .journal]
    static let metrics: [DashboardPage] = [.cpu, .memory, .gpu, .temperature, .network, .disk, .power, .battery, .ports, .ai]

    /// Trang chi tiết của một chỉ số (bấm thẻ ở Tổng quan).
    static func page(for kind: MenuBarItemKind) -> DashboardPage {
        metrics.first { $0.kinds.contains(kind) } ?? (kind == .storage ? .disk : .overview)
    }
}

/// Trạng thái riêng của cửa sổ dashboard (trang đang xem, mở bảng cài đặt từ nơi khác).
final class DashboardState: ObservableObject {
    @Published var showSettings = false
    @Published var page: DashboardPage
    var settingsTab: SettingsTab = .menuBar

    init(page: DashboardPage = .overview) {
        self.page = page
    }
}

private enum DashLayout {
    static let sidebarWidth: CGFloat = 228
    static let gap: CGFloat = 16
    static let outer: CGFloat = 14
    static let contentMargin: CGFloat = 20
    static let activityHeight: CGFloat = 210
    static let detailChartHeight: CGFloat = 150
    static let statSparkHeight: CGFloat = 34
    static let infoRowWidth: CGFloat = 460
    static let minSize = CGSize(width: 1080, height: 680)
}

/// Cửa sổ dashboard: thanh bên liền cửa sổ + nội dung từng trang.
struct DashboardView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var state: DashboardState
    /// false khi chụp ảnh giao diện (ảnh cần toàn bộ nội dung, không cuộn).
    var scrollable = true

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            DashboardSidebar(page: $state.page) { state.showSettings = true }
                .frame(width: DashLayout.sidebarWidth)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(SidebarBackground())
            Group {
                if scrollable {
                    ScrollView { content.padding(.bottom, DashLayout.gap) }
                        .softTopEdge()
                        .safeAreaInset(edge: .top, spacing: 0) { toolbar }
                } else {
                    VStack(spacing: 0) {
                        toolbar
                        content
                    }
                    .padding(.vertical, DashLayout.outer)
                }
            }
            .padding(.horizontal, DashLayout.contentMargin)
        }
        .fixedSize(horizontal: false, vertical: !scrollable)
        .environment(\.infoRowWidth, DashLayout.infoRowWidth)
        .frame(minWidth: DashLayout.minSize.width, minHeight: scrollable ? DashLayout.minSize.height : nil, alignment: .top)
        .background(DashboardBackdrop())
        .sheet(isPresented: $state.showSettings) {
            SettingsView(tab: state.settingsTab) { state.showSettings = false }
                .environmentObject(model)
        }
    }

    private var toolbar: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(state.page.title).font(.system(size: 22, weight: .bold))
                Text(pageSubtitle).font(Theme.captionFont).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if state.page.usesRange {
                RangePicker(range: model.rangeBinding, compact: false)
                Button { CSVExporter.export(model.historyCSV()) } label: {
                    Label("Xuất CSV", systemImage: "square.and.arrow.up")
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .glassSurface(Capsule(), interactive: true)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help("Lưu lịch sử 7 ngày (theo phút) ra file CSV")
            }
        }
        .padding(.horizontal, 4)
        .padding(.bottom, DashLayout.gap)
        // Nền đặc phủ lên tận mép trên cửa sổ, để nội dung cuộn bên dưới không lẫn vào tiêu đề.
        .background(DashboardBackdrop().padding(.horizontal, -DashLayout.contentMargin))
    }

    private var pageSubtitle: String {
        let info = model.systemInfo
        switch state.page {
        case .overview, .all:
            return [info.chip, info.coreText, Format.memory(info.memoryBytes), info.osVersion]
                .filter { !$0.isEmpty }.joined(separator: " · ")
        case .ports:
            return "Tốc độ kết nối hiện tại của từng thiết bị"
        case .journal:
            return "Các đợt tải cao và app liên quan"
        case .ai:
            return "Model trong bộ nhớ và tốc độ sinh văn bản"
        default:
            return state.page.kinds.map { MetricDetailView.subtitle($0, model.snapshot, info) }
                .filter { !$0.isEmpty }.joined(separator: " · ")
        }
    }

    @ViewBuilder
    private var content: some View {
        switch state.page {
        case .overview: OverviewPage(open: { state.page = DashboardPage.page(for: $0) })
        case .all: AllMetricsPage()
        case .ports: PortsPage()
        case .journal: JournalPage()
        case .ai: LocalAIPage()
        default: MetricPage(page: state.page)
        }
    }
}

/// Nền trang: xám rất nhạt để thẻ trắng nổi rõ (nền tối thì theo hệ thống).
private struct DashboardBackdrop: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        (scheme == .dark ? Color(nsColor: .windowBackgroundColor) : Color(red: 0.953, green: 0.957, blue: 0.969))
            .ignoresSafeArea()
    }
}

/// Nền thanh bên chạy suốt chiều cao cửa sổ, ôm luôn 3 nút cửa sổ như app của macOS.
private struct SidebarBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        (scheme == .dark ? Color.white.opacity(0.04) : Color(red: 0.918, green: 0.925, blue: 0.945))
            .overlay(alignment: .trailing) { Color.primary.opacity(0.08).frame(width: 1) }
            .ignoresSafeArea()
    }
}

// MARK: - Thanh bên

private struct DashboardSidebar: View {
    @Binding var page: DashboardPage
    let openSettings: () -> Void
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Group {
            VStack(alignment: .leading, spacing: 2) {
                machine
                    .padding(.horizontal, 8)
                    .padding(.top, 6)
                    .padding(.bottom, 12)
                ForEach(DashboardPage.primary) { row($0) }
                Text("CHI TIẾT")
                    .font(.system(size: 10, weight: .semibold)).tracking(0.6).foregroundStyle(.secondary)
                    .padding(.horizontal, 10).padding(.top, 14).padding(.bottom, 4)
                ForEach(DashboardPage.metrics) { row($0) }
                Spacer(minLength: 16)
                footer
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var machine: some View {
        HStack(spacing: 10) {
            Image(systemName: "macstudio")
                .font(.system(size: 22))
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.systemInfo.computerName).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text(model.systemInfo.chip).font(Theme.captionFont).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }

    private func row(_ p: DashboardPage) -> some View {
        SidebarRow(page: p, value: value(p), selected: p == page) { page = p }
    }

    /// Số nhỏ bên phải mỗi dòng chỉ số.
    private func value(_ p: DashboardPage) -> String? {
        guard let kind = p.kinds.first else { return nil }
        // Thanh bên đủ chỗ nên ghi rõ đơn vị; thẻ trên thanh menu mới dùng dạng gọn "1,1M".
        if kind == .network, let s = model.snapshot { return Format.rate(s.network.inPerSecond) }
        return PopoverTabText.value(kind, model.snapshot)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            ThinDivider().padding(.horizontal, 6)
            HStack(spacing: 6) {
                Image(systemName: "clock").foregroundStyle(.secondary)
                Text("Đã hoạt động \(Uptime.describe(ProcessInfo.processInfo.systemUptime))")
                    .foregroundStyle(.secondary)
                    .help("Tính từ lần khởi động gần nhất, không gồm lúc máy ngủ")
            }
            .font(Theme.captionFont)
            .padding(.horizontal, 10).padding(.top, 4)
            SidebarButton(title: "Cài đặt", symbol: "gearshape", action: openSettings)
        }
    }
}

private struct SidebarRow: View {
    let page: DashboardPage
    let value: String?
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: page.symbol)
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 20)
                    .foregroundStyle(selected ? Color.white : Theme.tint)
                Text(page.title).font(.system(size: 13, weight: selected ? .semibold : .regular))
                Spacer(minLength: 4)
                if let value {
                    Text(value)
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(selected ? Color.white.opacity(0.85) : Color.secondary)
                        .lineLimit(1)
                }
            }
            .foregroundStyle(selected ? Color.white : Color.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? Theme.tint : Color.secondary.opacity(hovering ? 0.12 : 0))
            }
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

private struct SidebarButton: View {
    let title: String
    let symbol: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: symbol).frame(width: 20).foregroundStyle(.secondary)
                Text(title).font(.system(size: 13))
                Spacer()
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(Color.secondary.opacity(hovering ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 10))
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

// MARK: - Tổng quan

private struct OverviewPage: View {
    let open: (MenuBarItemKind) -> Void
    @EnvironmentObject private var model: AppModel

    static let stats: [MenuBarItemKind] = [.cpu, .memory, .temperature, .power]

    var body: some View {
        VStack(spacing: DashLayout.gap) {
            HStack(spacing: DashLayout.gap) {
                ForEach(Self.stats) { kind in
                    StatCard(kind: kind) { open(kind) }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            ActivityCard()
            if !model.insights.isEmpty { InsightsCard(insights: model.insights) }
            ProcessCard()
        }
    }
}

/// Thẻ số liệu nhỏ: số lớn + trung bình/đỉnh + biểu đồ mini. Bấm để mở trang chi tiết.
private struct StatCard: View {
    let kind: MenuBarItemKind
    let action: () -> Void
    @EnvironmentObject private var model: AppModel
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            GlassCard(padding: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 7) {
                        IconTile(kind: kind, size: 22)
                        Text(kind.title).font(.system(size: 12.5, weight: .semibold))
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .opacity(hovering ? 1 : 0)
                    }
                    HeroNumber(text: PopoverTabText.value(kind, model.snapshot), size: 30)
                    caption
                    SparkArea(series: [SparkSeries(values: OverviewStats.values(kind, model.chart), color: Theme.tint)],
                              maxValue: OverviewStats.scale(kind), height: DashLayout.statSparkHeight)
                }
            }
            .scaleEffect(hovering ? 1.01 : 1)
            .animation(.easeOut(duration: 0.15), value: hovering)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Xem chi tiết \(kind.title)")
    }

    private var caption: some View {
        Text(OverviewStats.caption(kind, chart: model.chart, range: model.settings.range))
            .font(Theme.captionFont).foregroundStyle(.secondary).lineLimit(1)
    }
}

/// Lấy chuỗi số liệu lịch sử cho thẻ Tổng quan — một chỗ.
enum OverviewStats {
    static func field(_ kind: MenuBarItemKind) -> (HistoryBucket) -> Double? {
        switch kind {
        case .cpu: return { $0.cpu }
        case .memory: return { $0.memory }
        case .gpu: return { $0.gpu }
        case .temperature: return { $0.temperature }
        case .power: return { $0.power }
        case .network: return { $0.networkIn + $0.networkOut }
        case .disk: return { $0.diskRead + $0.diskWrite }
        case .storage, .fan, .battery: return { _ in nil }
        }
    }

    static func values(_ kind: MenuBarItemKind, _ chart: [HistoryBucket?]) -> [Double?] {
        let f = field(kind)
        return chart.map { $0.flatMap(f) }
    }

    /// Thang cố định cho chỉ số phần trăm/nhiệt độ; còn lại tự co theo đỉnh.
    static func scale(_ kind: MenuBarItemKind) -> Double? {
        switch kind {
        case .cpu, .memory, .gpu: return 1
        case .temperature: return Theme.temperatureScaleMax
        default: return nil
        }
    }

    static func format(_ kind: MenuBarItemKind, _ v: Double) -> String {
        switch kind {
        case .cpu, .memory, .gpu: return Format.percentRounded(v)
        case .temperature: return Format.celsius(v)
        case .power: return Format.watts(v)
        case .network, .disk: return Format.compactRate(v) + "/s"
        case .storage, .fan, .battery: return Format.placeholder
        }
    }

    /// "Cao nhất 81%" trong khoảng đang chọn.
    static func caption(_ kind: MenuBarItemKind, chart: [HistoryBucket?], range: HistoryRange) -> String {
        let value: (HistoryBucket) -> Double? = kind == .temperature ? { $0.peakTemperature } : field(kind)
        guard let peak = HistoryDownsampler.peak(chart, value) else { return "Chưa có số liệu \(range.title)" }
        return "Cao nhất \(format(kind, peak))"
    }
}

/// Biểu đồ lớn gộp CPU / GPU / Bộ nhớ, rê chuột xem giá trị.
private struct ActivityCard: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let series = [
            SparkSeries(values: OverviewStats.values(.cpu, model.chart), color: Theme.tint, name: "CPU"),
            SparkSeries(values: OverviewStats.values(.gpu, model.chart), color: Theme.second, name: "GPU", fill: false),
            SparkSeries(values: OverviewStats.values(.memory, model.chart), color: Theme.neutral, name: "Bộ nhớ",
                        fill: false),
        ]
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    Text("Tải hệ thống").font(Theme.titleFont)
                    Text(model.settings.range.title).font(Theme.captionFont).foregroundStyle(.secondary)
                    Spacer()
                    ForEach(series.indices, id: \.self) { i in
                        HStack(spacing: 5) {
                            Capsule().fill(series[i].color).frame(width: 12, height: 3)
                            Text(series[i].name).font(Theme.captionFont).foregroundStyle(.secondary)
                        }
                    }
                }
                SparkArea(series: series, maxValue: 1, height: DashLayout.activityHeight,
                          topLabel: "100%", bottomLabel: model.settings.range.agoCaption,
                          hover: ChartHover(times: model.chartTimes, format: Format.percentRounded,
                                            timeStyle: model.settings.range.hoverTimeStyle,
                                            axisStyle: model.settings.range.axisTimeStyle))
                    .environment(\.chartAxis, true)
            }
        }
    }
}

private struct ProcessCard: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        GlassCard {
            ProcessTable(processes: model.snapshot?.processes ?? [], sort: sortBinding) { model.terminate($0) }
        }
    }

    private var sortBinding: Binding<ProcessSort> {
        Binding(get: { model.settings.sort }, set: { model.settings.processSort = $0.rawValue })
    }
}

// MARK: - Trang chi tiết từng chỉ số

private struct MetricPage: View {
    let page: DashboardPage
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(spacing: DashLayout.gap) {
            HStack(alignment: .top, spacing: DashLayout.gap) {
                ForEach(page.kinds) { kind in
                    GlassCard(padding: 22) {
                        VStack(alignment: .leading, spacing: Theme.sectionSpacing) {
                            if page.kinds.count > 1 {
                                HStack(spacing: 8) {
                                    IconTile(kind: kind, size: 24)
                                    Text(kind.title).font(Theme.titleFont)
                                }
                            }
                            MetricDetailView(kind: kind, showProcesses: false)
                        }
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.sparkHeight, DashLayout.detailChartHeight)
            .environment(\.isWideDetail, page.kinds.count == 1)
            .environment(\.chartAxis, true)
            if page == .temperature {
                GlassCard { ThrottleCard(pressure: model.snapshot?.thermalPressure, report: model.throttleReport) }
            }
            if page == .disk {
                GlassCard {
                    SSDHealthCard(health: model.snapshot?.ssd, dailyWrites: model.dailyWrites,
                                  swapOutBytes: model.snapshot?.swapOutBytes)
                }
            }
            if page == .temperature, let groups = model.snapshot?.temperatures.groups, !groups.isEmpty {
                GlassCard { AllSensorsView(groups: groups) }
            }
            if page.showsProcessTable { ProcessCard() }
        }
    }
}

/// Tất cả cảm biến nhiệt, theo nhóm; mỗi nhóm có trung bình và nóng nhất, các cảm biến xếp 3 cột.
private struct AllSensorsView: View {
    let groups: [SensorGroup]
    private static let columns = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Tất cả cảm biến").font(Theme.titleFont)
                Text("\(groups.map(\.readings.count).reduce(0, +)) cảm biến").font(Theme.captionFont).foregroundStyle(.secondary)
                Spacer()
            }
            ForEach(groups) { g in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Text(g.kind.title.uppercased()).font(.system(size: 10.5, weight: .semibold)).tracking(0.6)
                            .foregroundStyle(.secondary)
                        Text("Trung bình \(Format.celsius(g.average)) · Nóng nhất \(Format.celsius(g.max))")
                            .font(Theme.captionFont).foregroundStyle(.secondary)
                        Spacer()
                    }
                    let rows = stride(from: 0, to: g.readings.count, by: Self.columns).map {
                        Array(g.readings[$0..<min($0 + Self.columns, g.readings.count)])
                    }
                    Grid(horizontalSpacing: 24, verticalSpacing: 6) {
                        ForEach(rows.indices, id: \.self) { r in
                            GridRow {
                                ForEach(rows[r], id: \.name) { reading in
                                    HStack {
                                        Text(reading.name).font(Theme.labelFont).foregroundStyle(.secondary).lineLimit(1)
                                        Spacer(minLength: 6)
                                        Text(Format.preciseCelsius(reading.celsius)).font(Theme.valueFont)
                                            .foregroundStyle(UsageLevel.forCelsius(reading.celsius) == .normal
                                                ? Color.primary : Theme.level(.forCelsius(reading.celsius)))
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                                ForEach(0..<(Self.columns - rows[r].count), id: \.self) { _ in
                                    Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Tất cả (mọi chỉ số trên một trang, kiểu cũ)

private struct AllMetricsPage: View {
    @EnvironmentObject private var model: AppModel

    static let columns = 3
    static let tiles: [MenuBarItemKind] = [.cpu, .memory, .gpu, .temperature, .network, .disk, .power, .fan, .battery]

    var body: some View {
        VStack(spacing: DashLayout.gap) {
            Grid(horizontalSpacing: DashLayout.gap, verticalSpacing: DashLayout.gap) {
                ForEach(rows, id: \.self) { row in
                    GridRow(alignment: .top) {
                        ForEach(row) { kind in DashboardTile(kind: kind) }
                        if row.count < Self.columns {
                            ForEach(0..<(Self.columns - row.count), id: \.self) { _ in Color.clear }
                        }
                    }
                }
            }
            ProcessCard()
        }
    }

    private var rows: [[MenuBarItemKind]] {
        stride(from: 0, to: Self.tiles.count, by: Self.columns).map {
            Array(Self.tiles[$0..<min($0 + Self.columns, Self.tiles.count)])
        }
    }
}

/// Một ô chỉ số trong trang "Tất cả".
struct DashboardTile: View {
    let kind: MenuBarItemKind
    @EnvironmentObject private var model: AppModel

    var body: some View {
        GlassCard(padding: 16) {
            VStack(alignment: .leading, spacing: Theme.sectionSpacing) {
                HStack(spacing: 10) {
                    IconTile(kind: kind, size: 26)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(kind.title).font(.system(size: 13, weight: .semibold))
                        Text(MetricDetailView.subtitle(kind, model.snapshot, model.systemInfo))
                            .font(Theme.captionFont).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                }
                MetricDetailView(kind: kind, showProcesses: false)
            }
        }
    }
}

// MARK: - Nhận xét

/// Thẻ "Nhận xét": các nhận xét rút từ lịch sử, dạng thẻ nhỏ xếp ngang.
struct InsightsCard: View {
    let insights: [Insight]

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles").foregroundStyle(Theme.tint)
                    Text("Nhận xét").font(Theme.titleFont)
                    Text("dựa trên số liệu 7 ngày qua").font(Theme.captionFont).foregroundStyle(.secondary)
                    Spacer()
                }
                // 2 hoặc 4 nhận xét thì chia hai cột, để không có ô lẻ loi ở hàng cuối.
                let columns = [2, 4].contains(insights.count) ? 2 : 3
                let rows = stride(from: 0, to: insights.count, by: columns).map { Array(insights[$0..<min($0 + columns, insights.count)]) }
                VStack(spacing: 10) {
                    ForEach(rows.indices, id: \.self) { r in
                        HStack(alignment: .top, spacing: 10) {
                            ForEach(rows[r]) { InsightChip(insight: $0) }
                            ForEach(0..<(columns - rows[r].count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity) }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

struct InsightChip: View {
    let insight: Insight

    private var color: Color {
        switch insight.tone {
        case .good: return Theme.level(.normal)
        case .info: return Theme.tint
        case .warning: return Theme.level(.warning)
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: insight.symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 30, height: 30)
                .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(insight.title).font(.system(size: 12, weight: .semibold))
                Text(insight.detail).font(Theme.captionFont).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Lưu file CSV qua hộp thoại "Lưu" của macOS.
enum CSVExporter {
    static func export(_ csv: String) {
        let panel = NSSavePanel()
        panel.title = "Xuất lịch sử"
        panel.nameFieldStringValue = "StudioMonitor-lich-su-\(Self.stamp()).csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.canCreateDirectories = true
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            // Thêm BOM để Excel đọc đúng tiếng Việt.
            let data = Data([0xEF, 0xBB, 0xBF]) + Data(csv.utf8)
            do {
                try data.write(to: url, options: .atomic)
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } catch {
                NSAlert(error: error).runModal()
            }
        }
    }

    private static func stamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }
}
