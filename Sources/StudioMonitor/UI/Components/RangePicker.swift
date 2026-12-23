import StudioCore
import SwiftUI

/// Chọn khoảng thời gian biểu đồ: 10 phút / 1 giờ / 1 ngày / 1 tuần. Dạng viên thuốc nhỏ.
struct RangePicker: View {
    @Binding var range: HistoryRange
    var compact = true

    var body: some View {
        HStack(spacing: 2) {
            ForEach(HistoryRange.allCases) { r in
                Button { range = r } label: {
                    Text(compact ? Self.short(r) : r.title)
                        .font(.system(size: 10.5, weight: r == range ? .semibold : .medium))
                        .lineLimit(1).fixedSize()
                        .padding(.horizontal, compact ? 7 : 10)
                        .padding(.vertical, 3)
                        .foregroundStyle(r == range ? Color.primary : Color.secondary)
                        .background {
                            if r == range {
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
