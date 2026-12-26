import AppKit
import StudioCore
import SwiftUI

/// Danh sách ngắn tiến trình nặng nhất (trong popover).
struct ProcessMiniList: View {
    let processes: [ProcessUsage]
    let sort: ProcessSort
    var limit = 5

    var body: some View {
        // Chỉ hiện tiến trình thật sự có dùng, không lấp danh sách bằng các dòng 0.
        let top = TopProcesses.rank(processes, by: sort, limit: limit).filter { ProcessTable.amount($0, sort) > 0 }
        VStack(spacing: 5) {
            if top.isEmpty {
                Text(processes.isEmpty ? "Đang thu thập…" : "Không có tiến trình nào").font(Theme.labelFont).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(top) { p in
                HStack(spacing: 8) {
                    ProcessIconView(path: p.appPath)
                    Text(p.name).font(Theme.labelFont).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 8)
                    Text(ProcessValueText.text(p, sort)).font(Theme.valueFont)
                }
            }
        }
    }
}

/// Giá trị hiển thị của một tiến trình theo tiêu chí — một chỗ.
enum ProcessValueText {
    static func text(_ p: ProcessUsage, _ sort: ProcessSort) -> String {
        switch sort {
        case .cpu: return Format.percentValue(p.cpuPercent)
        case .gpu: return Format.percentValue(p.gpuPercent)
        case .memory: return Format.memory(p.memoryBytes)
        case .disk: return Format.rate(p.diskBytesPerSecond)
        case .power: return Format.preciseWatts(p.watts)
        }
    }
}

/// Bảng tiến trình đầy đủ trong dashboard: bấm tên cột để sắp xếp, có nút tắt.
struct ProcessTable: View {
    let processes: [ProcessUsage]
    @Binding var sort: ProcessSort
    let onTerminate: (ProcessUsage) -> Void
    @State private var pending: ProcessUsage?

    private static let limit = 15
    private static let columnWidth: CGFloat = 88
    private static let barWidth: CGFloat = 70
    private static let columns: [(sort: ProcessSort, title: String)] = [
        (.cpu, "CPU"), (.gpu, "GPU"), (.memory, "Bộ nhớ"), (.disk, "Ổ đĩa"), (.power, "Công suất CPU"),
    ]

    var body: some View {
        let top = TopProcesses.rank(processes, by: sort, limit: Self.limit)
        let peak = top.map { Self.amount($0, sort) }.max() ?? 0
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Tiến trình").font(Theme.titleFont)
                Text("bấm tên cột để sắp xếp").font(Theme.captionFont).foregroundStyle(.secondary)
            }
            .padding(.bottom, 6)
            header
            ThinDivider()
            if top.isEmpty {
                Text("Đang thu thập…").foregroundStyle(.secondary).font(Theme.labelFont).padding(.top, 6)
            }
            ForEach(top) { p in
                ProcessRow(process: p, columns: Self.columns.map(\.sort), sort: sort,
                           fraction: peak > 0 ? Self.amount(p, sort) / peak : 0,
                           columnWidth: Self.columnWidth, barWidth: Self.barWidth) { pending = p }
            }
        }
        .confirmationDialog(
            "Kết thúc \(pending?.name ?? "")?",
            isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
            presenting: pending
        ) { p in
            Button("Kết thúc", role: .destructive) { onTerminate(p) }
        } message: { _ in
            Text("Dữ liệu chưa lưu có thể bị mất.")
        }
    }

    static func amount(_ p: ProcessUsage, _ sort: ProcessSort) -> Double {
        switch sort {
        case .cpu: return p.cpuPercent
        case .gpu: return p.gpuPercent
        case .memory: return Double(p.memoryBytes)
        case .disk: return p.diskBytesPerSecond
        case .power: return p.watts
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("Tên").foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: Self.barWidth, height: 1)
            ForEach(Self.columns, id: \.sort) { column in
                Button { sort = column.sort } label: {
                    HStack(spacing: 3) {
                        Text(column.title).lineLimit(1)
                        if column.sort == sort { Image(systemName: "chevron.down").font(.system(size: 7, weight: .bold)) }
                    }
                    .foregroundStyle(column.sort == sort ? Theme.tint : Color.secondary)
                    .frame(width: Self.columnWidth, alignment: .trailing)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Color.clear.frame(width: ProcessRow.closeWidth, height: 1)
        }
        .font(Theme.captionFont)
        .padding(.horizontal, 6).padding(.vertical, 4)
    }
}

private struct ProcessRow: View {
    let process: ProcessUsage
    let columns: [ProcessSort]
    let sort: ProcessSort
    let fraction: Double
    let columnWidth: CGFloat
    let barWidth: CGFloat
    let onClose: () -> Void
    @State private var hovering = false

    static let closeWidth: CGFloat = 22

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                ProcessIconView(path: process.appPath, size: 18)
                Text(process.name).font(Theme.labelFont).lineLimit(1).truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            LevelBar(fraction: fraction, color: Theme.tint, height: 4).frame(width: barWidth)
            ForEach(columns, id: \.self) { c in
                Text(ProcessTable.amount(process, c) > 0 ? ProcessValueText.text(process, c) : Format.placeholder)
                    .font(.system(size: 12, weight: c == sort ? .semibold : .regular).monospacedDigit())
                    .foregroundStyle(c == sort ? Color.primary : Color.secondary)
                    .frame(width: columnWidth, alignment: .trailing)
            }
            Button(action: onClose) { Image(systemName: "xmark.circle.fill") }
                .buttonStyle(.plain).foregroundStyle(.secondary)
                .opacity(hovering && !process.isSystem ? 1 : 0).disabled(process.isSystem)
                .help("Kết thúc \(process.name) (PID \(String(process.pid)))").accessibilityLabel("Kết thúc \(process.name)")
                .frame(width: Self.closeWidth)
        }
        .padding(.vertical, 5).padding(.horizontal, 6)
        .background(Color.secondary.opacity(hovering ? 0.10 : 0), in: RoundedRectangle(cornerRadius: 7))
        .onHover { hovering = $0 }
    }
}
