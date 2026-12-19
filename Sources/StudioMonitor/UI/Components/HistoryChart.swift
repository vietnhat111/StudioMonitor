import Charts
import StudioCore
import SwiftUI

/// Một đường trên biểu đồ lịch sử.
struct ChartSeries {
    let name: String
    let color: Color
    let value: (HistoryPoint) -> Double?
}

private struct ChartSample: Identifiable {
    let id: String
    let series: String
    let time: Date
    let value: Double
}

/// Biểu đồ đường dùng chung cho mọi chỉ số theo thời gian.
struct HistoryChart: View {
    let points: [HistoryPoint]
    let series: [ChartSeries]
    var yDomain: ClosedRange<Double>? = nil
    var yLabel: (Double) -> String = { "\(Int($0))" }

    private var samples: [ChartSample] {
        series.flatMap { s in
            points.compactMap { p in
                s.value(p).map { ChartSample(id: "\(s.name)-\(p.timestamp.timeIntervalSince1970)",
                                             series: s.name, time: p.timestamp, value: $0) }
            }
        }
    }

    var body: some View {
        chart
            .chartForegroundStyleScale(domain: series.map(\.name), range: series.map(\.color))
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine()
                    AxisValueLabel { Text(yLabel(value.as(Double.self) ?? 0)) }
                }
            }
            .chartXAxis(.hidden)
            .frame(minHeight: 140)
    }

    @ViewBuilder
    private var chart: some View {
        let base = Chart(samples) { s in
            LineMark(x: .value("Thời gian", s.time), y: .value("Giá trị", s.value), series: .value("Chỉ số", s.series))
                .foregroundStyle(by: .value("Chỉ số", s.series))
                .interpolationMethod(.monotone)
        }
        if let yDomain {
            base.chartYScale(domain: yDomain)
        } else {
            base
        }
    }
}
