import StudioCore
import SwiftUI

/// Dãy lựa chọn dạng viên thuốc, dùng chung cho mọi chỗ chọn một trong vài mục.
struct PillPicker<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    var compact = false
    let title: (Option) -> String

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let selected = option == selection
                Button { selection = option } label: {
                    Text(title(option))
                        .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                        .lineLimit(1).fixedSize()
                        .padding(.horizontal, compact ? 6 : 10)
                        .padding(.vertical, 3)
                        .foregroundStyle(selected ? Color.primary : Color.secondary)
                        .background {
                            if selected {
                                Capsule().fill(Color(nsColor: .controlBackgroundColor))
                                    .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(Color.secondary.opacity(0.12), in: Capsule())
    }
}

/// Chọn khoảng thời gian biểu đồ: 10 phút / 1 giờ / 1 ngày / 1 tuần.
struct RangePicker: View {
    @Binding var range: HistoryRange
    var compact = true

    var body: some View {
        PillPicker(options: HistoryRange.allCases, selection: $range, compact: compact) {
            compact ? Self.short($0) : $0.title
        }
    }

    static func short(_ r: HistoryRange) -> String {
        switch r {
        case .tenMinutes: return "10 phút"
        case .hour: return "1 giờ"
        case .day: return "Ngày"
        case .week: return "Tuần"
        }
    }
}

extension AppModel {
    /// Binding khoảng thời gian, lưu thẳng vào cài đặt.
    var rangeBinding: Binding<HistoryRange> {
        Binding(get: { self.settings.range }, set: { self.settings.historyRange = $0.rawValue })
    }
}
