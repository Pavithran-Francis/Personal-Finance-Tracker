// Also part of the iPhone app
import Charts
import FinanceKit
import SwiftUI

struct ForecastChart: View {
    var forecast: Planner.Forecast
    @State private var hovered: Date?

    private var selected: Planner.Point? {
        guard let hovered else { return nil }
        return forecast.points.last { $0.date <= hovered } ?? forecast.points.first
    }

    var body: some View {
        Chart {
            ForEach(forecast.points) { point in
                AreaMark(x: .value("Date", point.date), yStart: .value("Low", rupees(point.low)),
                         yEnd: .value("High", rupees(point.high)))
                    .foregroundStyle(Theme.onPanelLine.opacity(0.16))
                LineMark(x: .value("Date", point.date), y: .value("Balance", rupees(point.expected)))
                    .foregroundStyle(Theme.onPanelLine)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineJoin: .round))
            }
            if forecast.points.contains(where: { $0.low < 0 }) {
                RuleMark(y: .value("Zero", 0)).foregroundStyle(Theme.onPanel.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
            if let selected {
                RuleMark(x: .value("Date", selected.date)).foregroundStyle(Theme.onPanel.opacity(0.4))
                    .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(selected.date.short).foregroundStyle(Theme.onPanelMuted)
                            Text(Money.format(selected.expected, decimals: false)).fontWeight(.semibold)
                            Text("\(Money.format(selected.low, decimals: false)) to \(Money.format(selected.high, decimals: false))")
                                .foregroundStyle(Theme.onPanelMuted)
                        }
                        .font(.caption).padding(8)
                        .background(Color(hex: 0x0B241E), in: .rect(cornerRadius: 8))
                    }
                PointMark(x: .value("Date", selected.date), y: .value("Balance", rupees(selected.expected)))
                    .foregroundStyle(Theme.onPanel).symbolSize(60)
            }
        }
        .chartXSelection(value: $hovered)
        .chartOverlay { proxy in
            GeometryReader { space in
                Rectangle().fill(.clear).contentShape(.rect)
                    .onContinuousHover { phase in
                        guard case .active(let location) = phase, let frame = proxy.plotFrame else {
                            hovered = nil
                            return
                        }
                        hovered = proxy.value(atX: location.x - space[frame].origin.x)
                    }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 6)) { _ in
                AxisValueLabel(format: .dateTime.day().month(.abbreviated)).foregroundStyle(Theme.onPanelMuted)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine().foregroundStyle(Theme.onPanel.opacity(0.1))
                AxisValueLabel {
                    if let amount = value.as(Double.self) {
                        Text(amount.formatted(.number.notation(.compactName)
                            .locale(Locale(identifier: "en_US")))).foregroundStyle(Theme.onPanelMuted)
                    }
                }
            }
        }
        .frame(height: 170)
        .accessibilityLabel("Predicted balance")
    }

    private func rupees(_ cents: Int) -> Double { Double(cents) / 100 }
}
