import Foundation

/// Một nhận xét dễ hiểu rút ra từ lịch sử.
public struct Insight: Identifiable, Equatable, Sendable {
    public enum Tone: String, Sendable { case good, info, warning }
    public var id: String { key }
    public let key: String
    public let symbol: String
    public let title: String
    public let detail: String
    public let tone: Tone

    public init(key: String, symbol: String, title: String, detail: String, tone: Tone) {
        self.key = key; self.symbol = symbol; self.title = title; self.detail = detail; self.tone = tone
    }
}

/// Rút nhận xét từ bucket theo phút (7 ngày). Thuần, test được: truyền `now` và `calendar`.
public enum InsightEngine {
    public static let minimumBuckets = 30
    static let busyCPU = 0.8
    /// Từ chừng này phút có số liệu thì coi như đủ một ngày.
    static let fullDayMinutes = 23.0 * 60
    static let highMemory = 0.85
    static let nightBusyCPU = 0.15
    static let relativeChange = 0.2      // ±20% so với tuần mới đáng nói
    static let absoluteChange = 0.03     // và lệch ít nhất 3 điểm phần trăm

    public static func insights(_ buckets: [HistoryBucket], now: Date, calendar: Calendar = .current) -> [Insight] {
        guard buckets.count >= minimumBuckets else {
            return [Insight(key: "collecting", symbol: "hourglass", title: "Đang thu thập dữ liệu",
                            detail: "Nhận xét đầu tiên có sau khoảng \(minimumBuckets) phút chạy app.", tone: .info)]
        }
        let t = now.timeIntervalSince1970
        let day = buckets.filter { $0.time >= t - 86_400 && $0.time <= t }
        let startOfToday = calendar.startOfDay(for: now).timeIntervalSince1970
        let today = buckets.filter { $0.time >= startOfToday && $0.time <= t }
        let minutes = HistoryRetention.bucketWidth / 60
        var out: [Insight] = []

        // 1. CPU hôm nay so với cả tuần.
        if today.count >= minimumBuckets, let todayAvg = mean(today.map(\.cpu)), let weekAvg = mean(buckets.map(\.cpu)) {
            let diff = todayAvg - weekAvg
            if abs(diff) >= absoluteChange && abs(diff) >= weekAvg * relativeChange {
                let higher = diff > 0
                out.append(Insight(
                    key: "cpu-trend", symbol: higher ? "arrow.up.right" : "arrow.down.right",
                    title: "Tải CPU hôm nay \(higher ? "cao hơn" : "thấp hơn") trung bình tuần",
                    detail: "Hôm nay trung bình \(Format.percentRounded(todayAvg)), 7 ngày qua \(Format.percentRounded(weekAvg)).",
                    tone: higher ? .warning : .good))
            } else {
                out.append(Insight(key: "cpu-trend", symbol: "equal", title: "Tải CPU hôm nay ở mức bình thường",
                                   detail: "Hôm nay trung bình \(Format.percentRounded(todayAvg)), 7 ngày qua \(Format.percentRounded(weekAvg)).",
                                   tone: .good))
            }
        }

        // 2. Lúc nóng nhất trong 24 giờ.
        if let hottest = day.filter({ $0.peakTemperature != nil }).max(by: { $0.peakTemperature! < $1.peakTemperature! }),
           let temp = hottest.peakTemperature {
            let when = Date(timeIntervalSince1970: hottest.time)
            let hot = temp >= MonitorDefaults.warningCelsius
            out.append(Insight(
                key: "hottest", symbol: "thermometer.high",
                title: "Nhiệt độ cao nhất \(Format.celsius(temp))",
                detail: "Lúc \(clock(when, calendar)) \(sameDay(when, now, calendar) ? "hôm nay" : "hôm qua")."
                    + (hot ? " Xem app nào tải nặng lúc đó ở trang Nhật ký." : " Trong ngưỡng an toàn."),
                tone: hot ? .warning : .good))
        }

        // Giảm tốc vì nhiệt trong 24 giờ.
        let throttle = ThrottleReport.make(day)
        if throttle.totalSeconds > 0 {
            out.insert(Insight(key: "throttle", symbol: "tortoise",
                               title: "Giảm xung do nhiệt \(ThrottleReport.duration(throttle.totalSeconds))",
                               detail: "\(throttle.episodes.count) đợt trong 24 giờ qua. Thời điểm và nguyên nhân có ở trang Nhiệt độ.",
                               tone: .warning), at: 0)
        }

        // 3. Thời gian CPU chạy rất cao.
        let busyMinutes = Int(Double(day.filter { $0.cpu >= busyCPU }.count) * minutes)
        if busyMinutes > 0 {
            out.append(Insight(key: "busy", symbol: "flame",
                               title: "CPU trên \(Int(busyCPU * 100))% trong \(duration(busyMinutes))",
                               detail: "Tổng thời gian cộng dồn trong 24 giờ qua.", tone: busyMinutes >= 60 ? .warning : .info))
        }

        // 4. Bộ nhớ.
        if let memAvg = mean(day.map(\.memory)) {
            let tight = memAvg >= highMemory
            out.append(Insight(key: "memory", symbol: "memorychip",
                               title: tight ? "Bộ nhớ thường xuyên gần đầy" : "Bộ nhớ còn đủ dùng",
                               detail: "Trung bình dùng \(Format.percentRounded(memAvg)) trong 24 giờ qua."
                                   + (tight ? " Nên đóng bớt app dùng nhiều bộ nhớ." : ""),
                               tone: tight ? .warning : .good))
        }

        // 5. Máy bận ban đêm (0–6 giờ đêm qua).
        let midnight = calendar.startOfDay(for: now).timeIntervalSince1970
        let night = buckets.filter { $0.time >= midnight && $0.time < midnight + 6 * 3_600 && $0.time <= t }
        if night.count >= minimumBuckets, let nightAvg = mean(night.map(\.cpu)), nightAvg >= nightBusyCPU {
            out.append(Insight(key: "night", symbol: "moon.stars",
                               title: "Đêm qua CPU vẫn có tải",
                               detail: "Trung bình \(Format.percentRounded(nightAvg)) từ 0 giờ đến 6 giờ sáng.",
                               tone: .info))
        }

        // 6. Điện năng tiêu thụ ước tính.
        let powers = day.compactMap(\.power)
        if powers.count >= minimumBuckets {
            let kWh = powers.reduce(0, +) * minutes / 60 / 1_000
            out.append(Insight(key: "energy", symbol: "bolt",
                               title: "Điện năng tiêu thụ khoảng \(Format.decimal(kWh, 2)) kWh",
                               detail: (Double(powers.count) * minutes >= fullDayMinutes ? "24 giờ qua"
                                   : "Đo được \(duration(Int(Double(powers.count) * minutes))) trong 24 giờ qua")
                                   + ", công suất trung bình \(Format.watts(mean(powers))).",
                               tone: .info))
        }
        return out
    }

    static func mean(_ v: [Double]) -> Double? {
        let f = v.filter(\.isFinite)
        return f.isEmpty ? nil : f.reduce(0, +) / Double(f.count)
    }

    public static func duration(_ minutes: Int) -> String {
        guard minutes >= 60 else { return "\(minutes) phút" }
        return minutes % 60 == 0 ? "\(minutes / 60) giờ" : "\(minutes / 60) giờ \(minutes % 60) phút"
    }

    static func clock(_ d: Date, _ c: Calendar) -> String {
        let h = c.component(.hour, from: d), m = c.component(.minute, from: d)
        return String(format: "%02d:%02d", h, m)
    }

    static func sameDay(_ a: Date, _ b: Date, _ c: Calendar) -> Bool { c.isDate(a, inSameDayAs: b) }
}

/// Nhận xét từ tình trạng phần cứng hiện tại (không cần lịch sử).
public enum HardwareInsights {
    public static func make(ssd: SSDHealth?, ports: PortsSnapshot?) -> [Insight] {
        var out: [Insight] = []
        if let ssd, ssd.needsAttention {
            out.append(Insight(key: "ssd", symbol: "internaldrive", title: "SSD cần chú ý",
                               detail: "Tuổi thọ còn \(ssd.lifeLeftPercent)%, \(ssd.mediaErrors) lỗi toàn vẹn dữ liệu. Nên sao lưu sớm.",
                               tone: .warning))
        }
        for d in ports?.slowStorage ?? [] {
            out.append(Insight(key: "usb-\(d.id)", symbol: "cable.connector", title: "\(d.name) kết nối ở tốc độ thấp",
                               detail: "Đang ở \(USBSpeed.describe(d.mbps)). Thử đổi cáp hoặc cắm thẳng vào máy.",
                               tone: .warning))
        }
        return out
    }
}

/// Xuất lịch sử theo phút ra CSV (mở được bằng Numbers / Excel).
public enum HistoryCSV {
    public static let header = "thoi_gian,cpu_pct,cpu_he_thong_pct,gpu_pct,ram_pct,nhiet_do_c,cong_suat_w,mang_xuong_Bps,mang_len_Bps,doc_dia_Bps,ghi_dia_Bps,giam_toc_pct,quat_rpm,ap_luc_ram_pct,swap_B,do_tre_ms,mat_mang_pct"

    public static func make(_ buckets: [HistoryBucket], timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = "yyyy-MM-dd HH:mm"
        func pct(_ v: Double?) -> String { v.map { String(format: "%.1f", $0 * 100) } ?? "" }
        func num(_ v: Double?, _ digits: Int = 1) -> String { v.map { String(format: "%.\(digits)f", $0) } ?? "" }
        var lines = [header]
        lines.reserveCapacity(buckets.count + 1)
        for b in buckets.sorted(by: { $0.time < $1.time }) {
            lines.append([
                f.string(from: Date(timeIntervalSince1970: b.time)), pct(b.cpu), pct(b.cpuSystem), pct(b.gpu),
                pct(b.memory), num(b.temperature), num(b.power), num(b.networkIn, 0), num(b.networkOut, 0),
                num(b.diskRead, 0), num(b.diskWrite, 0), pct(b.throttled), num(b.fan, 0),
                pct(b.memoryPressure), num(b.swap, 0), num(b.latency), pct(b.offline),
            ].joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
