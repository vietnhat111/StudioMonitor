import StudioCore
import SwiftUI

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
