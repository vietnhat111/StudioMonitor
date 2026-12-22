import AppKit
import StudioCore
import SwiftUI

/// Danh sách ngắn tiến trình nặng nhất (trong popover).
struct ProcessMiniList: View {
    let processes: [ProcessUsage]
    let sort: ProcessSort
    var limit = 5

    var body: some View {
        let top = TopProcesses.rank(processes, by: sort, limit: limit)
        VStack(spacing: 5) {
            if top.isEmpty {
                Text("Đang thu thập…").font(Theme.labelFont).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(top) { p in
                HStack(spacing: 8) {
                    ProcessIconView(pid: p.pid)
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
        case .memory: return Format.bytes(p.memoryBytes)
        case .disk: return Format.rate(p.diskBytesPerSecond)
        case .power: return Format.preciseWatts(p.watts)
        }
    }
}

/// Bảng tiến trình đầy đủ trong dashboard, có nút tắt.
struct ProcessTable: View {
    let processes: [ProcessUsage]
    @Binding var sort: ProcessSort
    let onTerminate: (ProcessUsage) -> Void
    @State private var pending: ProcessUsage?

    private static let limit = 15
    private static let meterWidth: CGFloat = 116

    var body: some View {
        let top = TopProcesses.rank(processes, by: sort, limit: Self.limit)
        let maxCPU = max(100, top.map(\.cpuPercent).max() ?? 0)
        let maxMem = Double(max(1, top.map(\.memoryBytes).max() ?? 1))
        let maxWatts = max(1, top.map(\.watts).max() ?? 0)
        let maxDisk = max(1_000_000, top.map(\.diskBytesPerSecond).max() ?? 0)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Tiến trình").font(.headline)
                Spacer()
                Picker("Sắp xếp", selection: $sort) {
                    Text("CPU").tag(ProcessSort.cpu)
                    Text("Bộ nhớ").tag(ProcessSort.memory)
                    Text("Ổ đĩa").tag(ProcessSort.disk)
                    Text("Điện").tag(ProcessSort.power)
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 300)
            }
            header
            if top.isEmpty {
                Text("Đang thu thập…").foregroundStyle(.secondary).font(Theme.labelFont)
            }
            ForEach(Array(top.enumerated()), id: \.element.id) { index, p in
                row(p, maxCPU: maxCPU, maxMem: maxMem, maxDisk: maxDisk, maxWatts: maxWatts)
                    .padding(.vertical, 4).padding(.horizontal, 6)
                    .background(index.isMultiple(of: 2) ? Color.secondary.opacity(0.06) : .clear,
                                in: RoundedRectangle(cornerRadius: 6))
            }
        }
        .confirmationDialog(
            "Tắt \(pending?.name ?? "")?",
            isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
            presenting: pending
        ) { p in
            Button("Tắt tiến trình", role: .destructive) { onTerminate(p) }
        } message: { p in
            Text("Gửi tín hiệu dừng tới \(p.name) (pid \(p.pid)). Dữ liệu chưa lưu có thể mất.")
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("Tên").frame(maxWidth: .infinity, alignment: .leading)
            Text("CPU").frame(width: Self.meterWidth, alignment: .leading)
            Text("Bộ nhớ").frame(width: Self.meterWidth, alignment: .leading)
            Text("Ổ đĩa").frame(width: Self.meterWidth, alignment: .leading)
            Text("Điện (CPU)").frame(width: Self.meterWidth, alignment: .leading)
            Text("PID").frame(width: 56, alignment: .trailing)
            Spacer().frame(width: 22)
        }
        .font(Theme.captionFont).foregroundStyle(.secondary).padding(.horizontal, 6)
    }

    private func row(_ p: ProcessUsage, maxCPU: Double, maxMem: Double, maxDisk: Double, maxWatts: Double) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                ProcessIconView(pid: p.pid, size: 18)
                Text(p.name).lineLimit(1).truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            meter(p.cpuPercent / maxCPU, Format.percentValue(p.cpuPercent), Theme.accent(.cpu))
            meter(Double(p.memoryBytes) / maxMem, Format.bytes(p.memoryBytes), Theme.accent(.memory))
            meter(p.diskBytesPerSecond / maxDisk, Format.compactRate(p.diskBytesPerSecond) + "/s", Theme.accent(.disk))
            meter(p.watts / maxWatts, Format.preciseWatts(p.watts), Theme.accent(.power))
            Text(verbatim: String(p.pid)).foregroundStyle(.secondary).frame(width: 56, alignment: .trailing)
            Button { pending = p } label: { Image(systemName: "xmark.circle.fill") }
                .buttonStyle(.borderless).foregroundStyle(.secondary)
                .help("Tắt tiến trình").frame(width: 22)
        }
        .font(Theme.valueFont)
    }

    private func meter(_ fraction: Double, _ text: String, _ color: Color) -> some View {
        HStack(spacing: 8) {
            LevelBar(fraction: fraction, color: color).frame(width: 46)
            Text(text).frame(width: 62, alignment: .trailing)
        }
        .frame(width: Self.meterWidth, alignment: .leading)
    }
}
