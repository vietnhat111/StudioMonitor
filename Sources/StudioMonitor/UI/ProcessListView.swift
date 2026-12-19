import StudioCore
import SwiftUI

/// Danh sách tiến trình tốn tài nguyên nhất, có nút tắt.
struct ProcessListView: View {
    let processes: [ProcessUsage]
    @Binding var sort: ProcessSort
    let onTerminate: (ProcessUsage) -> Void

    @State private var pending: ProcessUsage?

    var body: some View {
        MetricCard(title: "Tiến trình", systemImage: "list.bullet.rectangle") {
            Picker("Sắp xếp", selection: $sort) {
                Text("Theo CPU").tag(ProcessSort.cpu)
                Text("Theo RAM").tag(ProcessSort.memory)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 240)

            if processes.isEmpty {
                Text("Đang thu thập…").foregroundStyle(.secondary).font(.callout)
            } else {
                header
                ForEach(processes) { p in row(p) }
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
        HStack {
            Text("Tên").frame(maxWidth: .infinity, alignment: .leading)
            Text("CPU").frame(width: 70, alignment: .trailing)
            Text("RAM").frame(width: 80, alignment: .trailing)
            Spacer().frame(width: 28)
        }
        .font(.caption).foregroundStyle(.secondary)
    }

    private func row(_ p: ProcessUsage) -> some View {
        HStack {
            Text(p.name).lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading)
            Text(Format.percentValue(p.cpuPercent)).frame(width: 70, alignment: .trailing)
            Text(Format.bytes(p.memoryBytes)).frame(width: 80, alignment: .trailing)
            Button { pending = p } label: { Image(systemName: "xmark.circle") }
                .buttonStyle(.borderless)
                .help("Tắt tiến trình")
                .frame(width: 28)
        }
        .font(.callout.monospacedDigit())
    }
}
