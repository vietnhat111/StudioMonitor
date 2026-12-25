import AppKit
import StudioCore
import SwiftUI

/// Hành động mà UI có thể yêu cầu lớp App thực hiện (mở cửa sổ, thoát…).
struct AppActions {
    let openDashboard: () -> Void
    let openSettings: () -> Void
    let quit: () -> Void

    static let none = AppActions(openDashboard: {}, openSettings: {}, quit: {})
}

/// Bảng chi tiết hiện ra khi bấm vào một ô trên thanh menu.
/// Một ô → một chỉ số; ô gộp → thanh thẻ phía trên để chuyển giữa các chỉ số.
struct ItemPopoverView: View {
    let kinds: [MenuBarItemKind]
    let actions: AppActions
    @EnvironmentObject private var model: AppModel
    @State private var selected: MenuBarItemKind?
    @Environment(\.isStaticRender) private var isStatic

    init(kinds: [MenuBarItemKind], actions: AppActions, selected: MenuBarItemKind? = nil) {
        self.kinds = kinds.isEmpty ? [.cpu] : kinds
        self.actions = actions
        _selected = State(initialValue: selected)
    }

    init(kind: MenuBarItemKind, actions: AppActions) {
        self.init(kinds: [kind], actions: actions)
    }

    private var kind: MenuBarItemKind { selected.flatMap { kinds.contains($0) ? $0 : nil } ?? kinds[0] }

    /// Ô nào hiện danh sách tiến trình trong popover.
    static func showsProcesses(_ kind: MenuBarItemKind) -> Bool { [.cpu, .gpu, .memory, .disk, .storage, .power].contains(kind) }
    /// Ô nào có biểu đồ lịch sử (hiện nút chọn khoảng thời gian).
    static func hasChart(_ kind: MenuBarItemKind) -> Bool { kind != .fan && kind != .battery }

    var body: some View {
        VStack(spacing: 0) {
            if kinds.count > 1 {
                tabs
                ThinDivider()
            }
            header
            ThinDivider()
            CappedHeight(limit: isStatic ? .infinity : Self.detailHeightLimit) {
                ViewThatFits(in: .vertical) {
                    detail
                    ScrollView { detail }
                }
            }
            ThinDivider()
            footer
        }
        .frame(width: Theme.popoverWidth)
    }

    private var detail: some View {
        MetricDetailView(kind: kind, showProcesses: Self.showsProcesses(kind)).padding(16)
    }

    /// Phần cao dành cho thẻ, đầu bảng, chân bảng và mũi tên.
    private static let chromeHeight: CGFloat = 200
    private static let minDetailHeight: CGFloat = 240

    /// Màn hình thấp: phần giữa cuộn được, đầu và chân bảng luôn nhìn thấy.
    private static var detailHeightLimit: CGFloat {
        guard let screen = NSScreen.main else { return .infinity }
        return max(minDetailHeight, screen.visibleFrame.height - chromeHeight)
    }

    /// Thanh thẻ của ô gộp: mỗi chỉ số một biểu tượng kèm số hiện tại.
    private var tabs: some View {
        HStack(spacing: 4) {
            ForEach(kinds) { k in
                Button { selected = k } label: {
                    VStack(spacing: 3) {
                        IconTile(kind: k, size: 22)
                        Text(PopoverTabText.value(k, model.snapshot)).font(.system(size: 9.5, weight: .semibold))
                            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                    .background(k == kind ? Theme.accent(k).opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 10))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(k.title)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                IconTile(kind: kind, size: 24)
                Text(kind.title).font(Theme.titleFont).lineLimit(1).fixedSize()
                Spacer(minLength: 4)
                if Self.hasChart(kind) { RangePicker(range: model.rangeBinding) }
            }
            Text(MetricDetailView.subtitle(kind, model.snapshot, model.systemInfo))
                .font(Theme.captionFont).foregroundStyle(.secondary).lineLimit(1)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 12)
    }

    private var footer: some View {
        HStack(spacing: 4) {
            FooterButton(title: "Mở app", symbol: "square.grid.2x2", action: actions.openDashboard)
            FooterButton(title: "Cài đặt", symbol: "gearshape", action: actions.openSettings)
            Spacer()
            UpdateBadge(state: model.updateState, action: actions.openSettings)
            FooterButton(title: "", symbol: "power", help: "Thoát Studio Monitor", action: actions.quit)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }
}

/// Số chính cỡ lớn; phần đơn vị (%, °C, W…) nhỏ hơn và nhạt hơn.
struct HeroNumber: View {
    let text: String
    var size: CGFloat = 42

    var body: some View {
        let (number, unit) = Format.splitUnit(text)
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(number).font(.system(size: size, weight: .semibold).monospacedDigit())
            if !unit.isEmpty {
                Text(unit).font(.system(size: size * 0.45, weight: .medium)).foregroundStyle(.secondary)
            }
        }
        .lineLimit(1).minimumScaleFactor(0.6)
    }
}

/// Nút chân popover: icon + chữ, nền nổi khi rê chuột.
struct FooterButton: View {
    let title: String
    let symbol: String
    var help: String? = nil
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                if !title.isEmpty { Text(title) }
            }
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(Color.secondary.opacity(hovering ? 0.2 : 0.1), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help ?? title)
        .accessibilityLabel(help ?? title)
    }
}

/// Nhãn nhỏ "Có bản mới" ở chân popover.
struct UpdateBadge: View {
    let state: UpdateState
    let action: () -> Void

    var body: some View {
        switch state {
        case .available(let r):
            Button(action: action) {
                Label("Bản \(r.version?.short ?? "mới")", systemImage: "arrow.down.circle.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .foregroundStyle(.white)
                    .background(Color.accentColor, in: Capsule())
            }
            .buttonStyle(.plain)
            .help("Có bản cập nhật — bấm để xem")
        case .downloading(_, let progress):
            Label("Đang tải \(Int(progress * 100))%", systemImage: "arrow.down.circle")
                .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
        case .installing:
            Label("Đang cài…", systemImage: "gearshape.2")
                .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
        default:
            EmptyView()
        }
    }
}

/// Số ngắn dưới biểu tượng thẻ / số chính — một chỗ.
enum PopoverTabText {
    static func value(_ kind: MenuBarItemKind, _ s: MetricsSnapshot?) -> String {
        guard let s else { return Format.placeholder }
        switch kind {
        case .cpu: return Format.percentRounded(s.cpuTotal)
        case .gpu: return s.gpu.map { Format.percentRounded($0.device) } ?? Format.placeholder
        case .memory: return Format.percentRounded(s.memory.fraction)
        case .temperature: return Format.celsius(s.temperatures.primary)
        case .network: return Format.compactRate(s.network.inPerSecond)
        case .disk, .storage: return s.diskSpace.map { Format.percentRounded($0.usedFraction) } ?? Format.placeholder
        case .fan: return s.fans.map(\.rpm).max().map { String(format: "%.0f", $0) } ?? Format.placeholder
        case .power: return Format.watts(s.systemPower)
        case .battery: return s.bluetooth.compactMap(\.lowest).min().map { "\($0)%" } ?? Format.placeholder
        }
    }
}
