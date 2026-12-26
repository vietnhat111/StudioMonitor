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
            CardHeader(title: "App chạy nền dùng nhiều CPU", note: "7 ngày qua")
            if !enabled {
                EmptyNote(text: "Đang tắt. Bật ở Cài đặt → Cảnh báo.")
            } else if active.isEmpty, past.isEmpty {
                EmptyNote(text: "Chưa ghi nhận app nào. App chạy nền dùng nhiều CPU liên tục \(minutes) phút sẽ hiện ở đây, kèm thông báo.")
            }
            ForEach(active) { row($0, isActive: true) }
            ForEach(past.prefix(Self.pastLimit)) { row($0, isActive: false) }
        }
    }

    private func row(_ a: RunawayApp, isActive: Bool) -> some View {
        HStack(spacing: 12) {
            ProcessIconView(path: a.path, size: 18)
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
                    TintButton(title: "Thoát app") { quit(a) }.help("Tương đương ⌘Q: app vẫn hỏi lưu nếu còn tài liệu chưa lưu")
                }
                TintButton(title: "Bỏ qua") { ignore(a) }.help("Ngừng thông báo về app này. Theo dõi lại ở Cài đặt → Cảnh báo")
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
            CardHeader(title: "Các đợt tải cao", note: spikes.isEmpty ? "7 ngày qua" : "\(spikes.count) đợt trong 7 ngày qua")
            if !enabled { EmptyNote(text: "Nhật ký đang tắt. Bật ở Cài đặt → Chung.") }
            if let ongoing { SpikeRow(spike: ongoing, isOngoing: true) }
            if ongoing == nil, spikes.isEmpty, enabled {
                EmptyNote(text: "Chưa có đợt nào. Khi CPU hoặc GPU tải cao, nhiệt độ cao hoặc quạt quay nhanh, app sẽ ghi lại thời điểm và app liên quan.")
            }
            let shown = showsAll ? spikes : Array(spikes.prefix(Self.collapsedCount))
            ForEach(Array(shown.enumerated()), id: \.element.id) { i, spike in
                if i > 0 || ongoing != nil { ThinDivider() }
                SpikeRow(spike: spike, isOngoing: false)
            }
            if spikes.count > Self.collapsedCount {
                Button(showsAll ? "Thu gọn" : "Xem tất cả \(spikes.count) đợt") { showsAll.toggle() }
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
                CardHeader(title: "App dùng nhiều CPU nhất")
                PillPicker(options: AppUsagePeriod.allCases, selection: $period) { $0.title }
            }
            if apps.isEmpty {
                EmptyNote(text: "Đang thu thập. Bảng này cập nhật mỗi phút.")
            } else {
                header
                ThinDivider()
                ForEach(apps) { row($0, peak: peak) }
                EmptyNote(text: "Điện năng chỉ tính phần CPU, chưa gồm GPU. macOS không cho đọc điện năng của tiến trình hệ thống.")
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
            Text("Điện năng").frame(width: Self.energyWidth, alignment: .trailing)
            Text("Tiền điện").frame(width: Self.costWidth, alignment: .trailing)
        }
        .font(Theme.captionFont).foregroundStyle(.secondary)
        .padding(.top, 4)
    }

    private func row(_ a: AppUsageTotal, peak: Double) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                ProcessIconView(path: a.path, size: 18)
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
