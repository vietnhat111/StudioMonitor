import SwiftUI

private struct StaticRenderKey: EnvironmentKey { static let defaultValue = false }
private struct WideDetailKey: EnvironmentKey { static let defaultValue = false }
private struct RowWidthKey: EnvironmentKey { static let defaultValue: CGFloat? = nil }

extension EnvironmentValues {
    /// true khi chụp ảnh giao diện: kính thật không vẽ được ra ảnh nên dùng nền đặc.
    var isStaticRender: Bool {
        get { self[StaticRenderKey.self] }
        set { self[StaticRenderKey.self] = newValue }
    }

    /// Trang chi tiết rộng: số liệu bên trái, biểu đồ bên phải, các mục chia hai cột.
    var isWideDetail: Bool {
        get { self[WideDetailKey.self] }
        set { self[WideDetailKey.self] = newValue }
    }

    /// Giới hạn bề ngang dòng "nhãn … giá trị" để mắt không phải dò xa trên thẻ rộng.
    var infoRowWidth: CGFloat? {
        get { self[RowWidthKey.self] }
        set { self[RowWidthKey.self] = newValue }
    }
}

/// Lớp kính của macOS 26 trở lên cho phần điều hướng nổi (thanh bên, nút trên thanh công cụ).
/// Theo hướng dẫn của Apple, thẻ nội dung không dùng kính để chữ luôn rõ. macOS cũ hơn dùng nền đặc.
private struct GlassSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    let interactive: Bool
    @Environment(\.isStaticRender) private var isStatic
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *), !isStatic {
            content.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            content
                .background(shape.fill(Color(nsColor: .controlBackgroundColor).opacity(scheme == .dark ? 0.6 : 0.85)))
                .overlay(shape.strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
                .shadow(color: .black.opacity(scheme == .dark ? 0.25 : 0.06), radius: 8, y: 2)
        }
    }
}

extension View {
    func glassSurface<S: InsettableShape>(_ shape: S, interactive: Bool = false) -> some View {
        modifier(GlassSurface(shape: shape, interactive: interactive))
    }

    /// Nội dung mờ dần khi cuộn xuống dưới thanh công cụ (macOS 26+).
    @ViewBuilder
    func softTopEdge() -> some View {
        if #available(macOS 26.0, *) { scrollEdgeEffectStyle(.soft, for: .top) } else { self }
    }
}

/// Phần đầu của một trang chi tiết: số liệu chính + biểu đồ, tự xếp dọc (hẹp) hoặc ngang (rộng).
struct LeadSection<Lead: View, Chart: View>: View {
    @ViewBuilder let lead: Lead
    @ViewBuilder let chart: Chart
    @Environment(\.isWideDetail) private var wide

    var body: some View {
        if wide {
            HStack(alignment: .center, spacing: 32) {
                VStack(alignment: .leading, spacing: Theme.sectionSpacing) { lead }.frame(width: 400)
                VStack(spacing: Theme.sectionSpacing) { chart }.frame(maxWidth: .infinity)
            }
        } else {
            lead
            chart
        }
    }
}

/// Các mục phụ của trang chi tiết: hẹp thì xếp dọc có vạch ngăn, rộng thì chia hai cột.
struct DetailSections: View {
    let sections: [AnyView]
    /// Mục đầu cao: để riêng cột trái, các mục còn lại xếp cột phải.
    var tallFirst = false
    @Environment(\.isWideDetail) private var wide

    var body: some View {
        if wide, sections.count > 1 {
            ThinDivider()
            HStack(alignment: .top, spacing: 40) {
                ForEach(0..<2, id: \.self) { column in
                    VStack(alignment: .leading, spacing: 22) {
                        ForEach(indices(in: column), id: \.self) { sections[$0] }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
        } else {
            ForEach(sections.indices, id: \.self) { i in
                ThinDivider()
                sections[i]
            }
        }
    }

    private func indices(in column: Int) -> [Int] {
        if tallFirst { return column == 0 ? [0] : Array(1..<sections.count) }
        return Array(stride(from: column, to: sections.count, by: 2))
    }
}

/// Một mục phụ: tiêu đề + nội dung.
struct DetailSection<Content: View>: View {
    let title: String
    var trailing: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: title, trailing: trailing)
            content
        }
    }
}

/// Số chính nằm giữa vòng nhiều màu — phần đầu của các bảng có mức phần trăm.
struct LeadRing: View {
    let text: String
    let parts: [(fraction: Double, color: Color)]
    @Environment(\.isWideDetail) private var wide

    var body: some View {
        SegmentRing(parts: parts, size: wide ? 128 : 100, lineWidth: wide ? 14 : 11) {
            Text(text).font(.system(size: wide ? 25 : 20, weight: .semibold).monospacedDigit())
        }
    }
}

/// Số chính của một chỉ số kèm thanh mức — một chỗ duy nhất hiện con số này trong popover và trang chi tiết.
struct LeadNumber: View {
    let text: String
    var caption = ""
    /// nil → không vẽ thanh (vd công suất không có mức tối đa).
    var fraction: Double? = nil
    var color: Color = Theme.tint
    @Environment(\.isWideDetail) private var wide

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HeroNumber(text: text, size: wide ? 48 : 38).fixedSize()
            Text(caption).font(Theme.captionFont).foregroundStyle(.secondary)
            if let fraction {
                LevelBar(fraction: fraction, color: color, height: 6).padding(.top, 5)
            }
        }
        .frame(width: wide ? 130 : 108, alignment: .leading)
    }
}

/// Cao đúng bằng nội dung, nhưng không vượt quá `limit`.
struct CappedHeight: Layout {
    let limit: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let natural = child.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: proposal.width ?? natural.width, height: min(natural.height, limit))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
