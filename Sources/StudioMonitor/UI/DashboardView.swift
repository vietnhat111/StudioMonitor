import AppKit
import StudioCore
import SwiftUI
import UniformTypeIdentifiers

/// Trạng thái riêng của cửa sổ dashboard (mở bảng cài đặt từ nơi khác).
final class DashboardState: ObservableObject {
    @Published var showSettings = false
    var settingsTab: SettingsTab = .menuBar
}

/// Cửa sổ dashboard đầy đủ.
struct DashboardView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var state: DashboardState
    /// false khi chụp ảnh giao diện (ảnh cần toàn bộ nội dung, không cuộn).
    var scrollable = true

    static let columns = 3
    static let tiles: [MenuBarItemKind] = [.cpu, .memory, .gpu, .temperature, .network, .disk, .power, .fan, .battery]

    var body: some View {
        VStack(spacing: 0) {
            header
            ThinDivider()
            if scrollable {
                ScrollView { content }
            } else {
                content
            }
        }
        .frame(minWidth: 1080, minHeight: 640)
        .background(Color(nsColor: .windowBackgroundColor))
        .sheet(isPresented: $state.showSettings) {
            SettingsView(tab: state.settingsTab) { state.showSettings = false }
                .environmentObject(model)
        }
    }

    private var content: some View {
        VStack(spacing: 16) {
            InsightsCard(insights: model.insights)
            Grid(horizontalSpacing: 16, verticalSpacing: 16) {
                ForEach(rows, id: \.self) { row in
                    GridRow(alignment: .top) {
                        ForEach(row) { kind in DashboardTile(kind: kind) }
                        if row.count < Self.columns {
                            ForEach(0..<(Self.columns - row.count), id: \.self) { _ in Color.clear }
                        }
                    }
                }
            }
            TileBackground {
                ProcessTable(processes: model.snapshot?.processes ?? [], sort: sortBinding) { model.terminate($0) }
            }
        }
        .padding(20)
    }

    private var rows: [[MenuBarItemKind]] {
        stride(from: 0, to: Self.tiles.count, by: Self.columns).map {
            Array(Self.tiles[$0..<min($0 + Self.columns, Self.tiles.count)])
        }
    }

    private var header: some View {
        let info = model.systemInfo
        return HStack(alignment: .center, spacing: 14) {
            Image(systemName: "macstudio")
                .font(.system(size: 30, weight: .regular))
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(info.computerName).font(.system(size: 18, weight: .bold))
                Text([info.chip, info.coreSummary, Format.bytes(info.memoryBytes), info.osVersion]
                    .filter { !$0.isEmpty }.joined(separator: "  ·  "))
                    .font(Theme.captionFont).foregroundStyle(.secondary)
            }
            Spacer()
            RangePicker(range: model.rangeBinding, compact: false)
            Button { CSVExporter.export(model.historyCSV()) } label: {
                Label("Xuất CSV", systemImage: "square.and.arrow.up")
            }
            .help("Lưu lịch sử 7 ngày (theo phút) ra file CSV")
            VStack(alignment: .trailing, spacing: 2) {
                Text("Thời gian chạy").font(Theme.captionFont).foregroundStyle(.secondary)
                Text(Uptime.describe(ProcessInfo.processInfo.systemUptime)).font(Theme.valueFont)
            }
            Button { state.showSettings = true } label: {
                Label("Cài đặt", systemImage: "gearshape")
            }
            .controlSize(.large)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var sortBinding: Binding<ProcessSort> {
        Binding(get: { model.settings.sort }, set: { model.settings.processSort = $0.rawValue })
    }
}

/// Một ô chỉ số trong dashboard.
struct DashboardTile: View {
    let kind: MenuBarItemKind
    @EnvironmentObject private var model: AppModel

    var body: some View {
        TileBackground {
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

/// Nền thẻ bo góc, viền mảnh, bóng nhẹ.
struct TileBackground<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: Theme.tileCorner, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .shadow(color: .black.opacity(0.06), radius: 6, y: 2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.tileCorner, style: .continuous)
                    .stroke(Color.secondary.opacity(0.15), lineWidth: 1)
            )
    }
}

/// Thẻ "Nhận xét": các nhận xét rút từ lịch sử, dạng thẻ nhỏ xếp ngang.
struct InsightsCard: View {
    let insights: [Insight]

    var body: some View {
        TileBackground {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles").foregroundStyle(Color.accentColor)
                    Text("Nhận xét").font(.system(size: 13, weight: .semibold))
                    Text("· tự rút ra từ lịch sử 7 ngày").font(Theme.captionFont).foregroundStyle(.secondary)
                    Spacer()
                }
                let rows = stride(from: 0, to: insights.count, by: 3).map { Array(insights[$0..<min($0 + 3, insights.count)]) }
                VStack(spacing: 10) {
                    ForEach(rows.indices, id: \.self) { r in
                        HStack(alignment: .top, spacing: 10) {
                            ForEach(rows[r]) { InsightChip(insight: $0) }
                            ForEach(0..<(3 - rows[r].count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity) }
                        }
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
        case .info: return Color.accentColor
        case .warning: return Theme.level(.warning)
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: insight.symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 30, height: 30)
                .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(insight.title).font(.system(size: 12, weight: .semibold))
                Text(insight.detail).font(Theme.captionFont).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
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
