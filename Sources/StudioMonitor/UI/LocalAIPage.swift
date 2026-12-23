import StudioCore
import SwiftUI

/// Trang AI trên máy: model đang nạp trong Ollama / LM Studio và nút đo tốc độ.
struct LocalAIPage: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(spacing: 16) {
            ForEach(AIEngine.allCases) { engine in
                GlassCard { EngineCard(engine: engine, state: model.aiEngines[engine] ?? .checking) }
            }
            if !model.aiResults.isEmpty { GlassCard { ResultsCard(results: model.aiResults) } }
        }
        .onAppear { model.setAIPageVisible(true) }
        .onDisappear { model.setAIPageVisible(false) }
    }
}

private struct EngineCard: View {
    let engine: AIEngine
    let state: AIEngineState
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader(title: engine.title, note: note)
            switch state {
            case .checking:
                EmptyNote(text: "Đang tìm…")
            case .offline:
                EmptyNote(text: engine == .ollama ? "Chưa chạy. Mở Ollama thì model đang nạp sẽ hiện ở đây."
                    : "Chưa chạy. Mở LM Studio, vào mục Developer và bật máy chủ (Start server).")
            case .locked:
                EmptyNote(text: "\(engine.title) đang yêu cầu khoá API nên app không đọc được.")
            case .online(let models):
                if models.isEmpty { EmptyNote(text: "Chưa nạp model nào. Hỏi model một câu để nạp vào bộ nhớ.") }
                ForEach(models) { row($0) }
                if let message = model.aiMessage, !models.isEmpty { EmptyNote(text: message) }
            }
        }
    }

    private var note: String {
        guard case .online(let models) = state else { return "" }
        return models.isEmpty ? "đang chạy" : "\(models.count) model đang nạp"
    }

    private func row(_ m: LocalAIModel) -> some View {
        let last = model.aiResults.first { $0.engine == m.engine && $0.model == m.name }
        let measuring = model.aiMeasuring == m.id
        return HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(m.name).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
                Text(detail(m)).font(Theme.captionFont).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 12)
            if let last, !measuring {
                Text(AISpeedResult.format(last.tokensPerSecond)).font(Theme.titleFont.monospacedDigit())
            }
            Button { model.measureAI(m) } label: {
                Text(measuring ? "Đang đo…" : "Đo tốc độ")
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Theme.tint.opacity(0.14), in: Capsule())
                    .foregroundStyle(Theme.tint)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(model.aiMeasuring != nil)
            .help("Cho model viết một đoạn ngắn rồi tính tốc độ. Mất vài giây.")
        }
    }

    private func detail(_ m: LocalAIModel) -> String {
        [m.detail, m.bytes.map { "chiếm \(Format.bytes($0))" } ?? "",
         m.contextLength.map { "ngữ cảnh \($0) token" } ?? ""]
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

private struct ResultsCard: View {
    let results: [AISpeedResult]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CardHeader(title: "Các lần đo", note: "đóng app nặng trước khi đo để so sánh cho đúng")
            ForEach(results) { r in
                HStack(spacing: 16) {
                    Text(Date(timeIntervalSince1970: r.time).formatted(HistoryRange.week.hoverTimeStyle))
                        .foregroundStyle(.secondary).frame(width: 130, alignment: .leading)
                    Text(r.model).lineLimit(1).truncationMode(.middle)
                    Text(r.engine.title).foregroundStyle(.secondary)
                    Spacer(minLength: 12)
                    Text(AISpeedResult.format(r.tokensPerSecond)).font(Theme.valueFont)
                }
                .font(Theme.labelFont)
            }
        }
    }
}
