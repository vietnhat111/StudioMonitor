import AppKit
import StudioCore
import SwiftUI

/// Trang Nhật ký: lúc nào máy bận và vì app nào; app nào dùng CPU, điện nhiều nhất.
struct JournalPage: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(spacing: 16) {
            GlassCard {
                RunawayCard(active: model.activeRunaways, past: model.pastRunaways, minutes: model.settings.runawayMinutes,
                            enabled: model.settings.runawayAlerts, quit: model.quitRunaway) { model.ignoreRunaway($0.name) }
            }
            GlassCard {
                SpikeCard(ongoing: model.ongoingSpike, spikes: model.spikes, enabled: model.settings.journalEnabled)
            }
            GlassCard { AppUsageCard(usage: model.appUsage, price: model.settings.electricityPrice) }
        }
    }
}

private struct RunawayCard: View {
    let active: [RunawayApp]
    let past: [RunawayApp]
    let minutes: Int
    let enabled: Bool
    let quit: (RunawayApp) -> Void
    let ignore: (RunawayApp) -> Void
    private static let pastLimit = 5

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader(title: "App chạy ngầm tốn CPU", note: "7 ngày qua")
            if !enabled {
                EmptyNote(text: "Đang tắt. Bật lại ở Cài đặt, thẻ Cảnh báo.")
            } else if active.isEmpty, past.isEmpty {
                EmptyNote(text: "Chưa có app nào. App không mở trước mặt mà tốn CPU suốt \(minutes) phút sẽ hiện ở đây, kèm thông báo.")
            }
            ForEach(active) { row($0, isActive: true) }
            ForEach(past.prefix(Self.pastLimit)) { row($0, isActive: false) }
        }
    }

    private func row(_ a: RunawayApp, isActive: Bool) -> some View {
        HStack(spacing: 12) {
            AppIconView(path: a.path)
            VStack(alignment: .leading, spacing: 2) {
                Text(a.name).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
                Text((isActive ? "Đang chạy, từ " : "") + Date(timeIntervalSince1970: a.time)
                    .formatted(HistoryRange.week.hoverTimeStyle))
                    .font(Theme.captionFont).foregroundStyle(isActive ? Theme.level(.warning) : Color.secondary)
            }
            Spacer(minLength: 12)
            Text("\(a.coresText) · \(ThrottleReport.duration(a.duration))").font(Theme.labelFont.monospacedDigit())
                .foregroundStyle(.secondary)
            if isActive {
                if a.canQuit {
                    TintButton(title: "Thoát app") { quit(a) }.help("Như bấm ⌘Q, app vẫn hỏi lưu việc đang dở")
                }
                TintButton(title: "Đừng báo nữa") { ignore(a) }.help("Bật lại được ở Cài đặt, thẻ Cảnh báo")
            }
        }
    }
}

private struct SpikeCard: View {
    let ongoing: SpikeEpisode?
    let spikes: [SpikeEpisode]
    let enabled: Bool
    @State private var showsAll = false
    private static let collapsedCount = 8

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader(title: "Lúc máy bận", note: spikes.isEmpty ? "7 ngày qua" : "\(spikes.count) lần trong 7 ngày qua")
            if !enabled { EmptyNote(text: "Nhật ký đang tắt. Bật lại ở Cài đặt, thẻ Chung.") }
            if let ongoing { SpikeRow(spike: ongoing, isOngoing: true) }
            if ongoing == nil, spikes.isEmpty, enabled {
                EmptyNote(text: "Chưa có lần nào. App sẽ ghi lại khi CPU hoặc GPU tải cao, máy nóng, hay quạt quay nhanh, kèm tên app gây ra.")
            }
            let shown = showsAll ? spikes : Array(spikes.prefix(Self.collapsedCount))
            ForEach(Array(shown.enumerated()), id: \.element.id) { i, spike in
                if i > 0 || ongoing != nil { ThinDivider() }
                SpikeRow(spike: spike, isOngoing: false)
            }
            if spikes.count > Self.collapsedCount {
                Button(showsAll ? "Thu gọn" : "Xem cả \(spikes.count) lần") { showsAll.toggle() }
                    .buttonStyle(.plain).font(Theme.labelFont).foregroundStyle(Theme.tint)
            }
        }
    }
}

private struct SpikeRow: View {
    let spike: SpikeEpisode
    let isOngoing: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(isOngoing ? "Đang diễn ra" : Date(timeIntervalSince1970: spike.time)
                    .formatted(HistoryRange.week.hoverTimeStyle))
                    .font(Theme.valueFont)
                    .foregroundStyle(isOngoing ? Theme.level(.warning) : Color.primary)
                Text(ThrottleReport.duration(spike.duration)).font(Theme.captionFont).foregroundStyle(.secondary)
            }
            .frame(width: 130, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(spike.title).font(.system(size: 13, weight: .medium))
                Text(spike.cause).font(Theme.captionFont).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Text(peaks).font(Theme.labelFont.monospacedDigit()).foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
        .help("Các số bên phải là mức cao nhất trong đợt")
    }

    /// Mức cao nhất, chỉ nêu những số liên quan tới lý do của đợt.
    private var peaks: String {
        var out: [String] = []
        if spike.reasons.contains(.cpu) { out.append("CPU " + Format.percentRounded(spike.peakCPU)) }
        if spike.reasons.contains(.gpu), let g = spike.peakGPU { out.append("GPU " + Format.percentRounded(g)) }
        if let t = spike.peakTemperature { out.append(Format.celsius(t)) }
        if let f = spike.peakFanRPM { out.append(Format.rpm(f)) }
        if let p = spike.peakPower { out.append(Format.watts(p)) }
        return out.joined(separator: " · ")
    }
}

private struct AppUsageCard: View {
    let usage: [AppUsagePeriod: [AppUsageTotal]]
    let price: Double
    @State private var period: AppUsagePeriod = .today
    private static let timeWidth: CGFloat = 120
    private static let energyWidth: CGFloat = 80
    private static let costWidth: CGFloat = 80
    private static let barWidth: CGFloat = 120

    var body: some View {
        let apps = usage[period] ?? []
        let peak = apps.map(amount).max() ?? 0
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                CardHeader(title: "App dùng nhiều nhất")
                PillPicker(options: AppUsagePeriod.allCases, selection: $period) { $0.title }
            }
            if apps.isEmpty {
                EmptyNote(text: "Đang thu thập. Bảng này cập nhật mỗi phút.")
            } else {
                header
                ThinDivider()
                ForEach(apps) { row($0, peak: peak) }
                EmptyNote(text: "Chỉ tính phần CPU vì macOS không cho biết điện GPU của từng app. Tiến trình riêng của macOS không đọc được nên không có ở đây.")
                    .padding(.top, 4)
            }
        }
    }

    /// Thanh so sánh theo điện; không đọc được điện thì theo thời gian CPU.
    private func amount(_ a: AppUsageTotal) -> Double { a.wattHours > 0 ? a.wattHours : a.cpuSeconds }

    private var header: some View {
        HStack(spacing: 12) {
            Text("App").frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: Self.barWidth, height: 1)
            Text("Thời gian CPU").frame(width: Self.timeWidth, alignment: .trailing)
            Text("Điện").frame(width: Self.energyWidth, alignment: .trailing)
            Text("Tiền điện").frame(width: Self.costWidth, alignment: .trailing)
        }
        .font(Theme.captionFont).foregroundStyle(.secondary)
        .padding(.top, 4)
    }

    private func row(_ a: AppUsageTotal, peak: Double) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                AppIconView(path: a.path)
                Text(a.name).font(Theme.labelFont).lineLimit(1).truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            LevelBar(fraction: peak > 0 ? amount(a) / peak : 0, color: Theme.tint, height: 4).frame(width: Self.barWidth)
            Text(ThrottleReport.duration(a.cpuSeconds)).frame(width: Self.timeWidth, alignment: .trailing)
            Text(a.wattHours > 0 ? EnergyEstimate.format(a.wattHours) : Format.placeholder)
                .frame(width: Self.energyWidth, alignment: .trailing)
            Text(a.wattHours > 0 ? ElectricityCost.format(ElectricityCost.cost(wattHours: a.wattHours, price: price)) : Format.placeholder)
                .frame(width: Self.costWidth, alignment: .trailing)
        }
        .font(Theme.labelFont.monospacedDigit())
        .padding(.vertical, 3)
    }
}

/// Icon theo đường dẫn app; không thuộc app nào thì dùng biểu tượng chung.
private struct AppIconView: View {
    let path: String?
    @Environment(\.isStaticRender) private var isStatic
    private static let size: CGFloat = 18

    var body: some View {
        if !isStatic, let path, FileManager.default.fileExists(atPath: path) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().frame(width: Self.size, height: Self.size)
        } else {
            GenericProcessIcon(size: Self.size)
        }
    }
}
