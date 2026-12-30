import BarUICore
import Charts
import SwiftUI

struct WeeklyLimitsChart: View {
    let overview: LimitsOverview
    let now: Date
    let range: TimeRange
    let events: ResetsChartData

    var body: some View {
        WeeklyLimitsPlot(overview: overview, now: now, series: overview.weeklyLimits(range: range, now: now), range: range, events: events)
    }
}

private struct WeeklyLimitsPlot: View {
    let overview: LimitsOverview
    let now: Date
    let series: [WeeklyLimitSeries]
    let range: TimeRange
    let events: ResetsChartData
    @State private var selected: BarAppAccount?
    @State private var pointer: Date?
    @State private var plotWidth: CGFloat = 1_000

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Weekly limits used").font(.headline)
                Spacer()
                if !events.perks.isEmpty {
                    Label("Perk change", systemImage: "diamond.fill").font(.caption)
                }
            }

            let earliest = series.compactMap { $0.segments.first?.first?.date }.min()
            if earliest != nil || !events.isEmpty {
                let start = min(events.domain.lowerBound, earliest ?? now, now.addingTimeInterval(-1))
                let span = start...events.domain.upperBound
                let visible = series.filter { selected == nil || selected == $0.account }
                let perks = events.perks.filter { selected == nil || selected == $0.account }
                Chart {
                    ForEach(events.bars) { reset in
                        if selected == nil || selected == reset.account {
                            RuleMark(x: .value("Reset", reset.date))
                                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                                .foregroundStyle(color(for: reset.account).opacity(0.35))
                                .accessibilityLabel("\(overview.seriesLabel(of: reset.account)), \(reset.limitName) reset")
                        }
                    }
                    ForEach(perks) { perk in
                        PointMark(x: .value("Perk", perk.date), y: .value("Used", 110.0))
                            .symbol(.diamond)
                            .symbolSize(70)
                            .foregroundStyle(color(for: perk.account))
                            .accessibilityLabel("\(overview.seriesLabel(of: perk.account)), \(perk.title)")
                            .accessibilityValue(perk.detail)
                    }
                    ForEach(visible) { line in
                        marks(for: line)
                    }
                    if let date = pointer, date <= now {
                        let reach = 5 * span.upperBound.timeIntervalSince(start) / max(1, plotWidth)
                        let nearby = events.moment(near: date, reach: reach, account: selected)
                        let pointer = WeeklyLimitSeries.hoverDate(date, in: visible, reach: reach, event: nearby?.date)
                        let moment = nearby?.date == pointer ? nearby : nil
                        HoverRule(date: pointer, extent: span) {
                            ChartCallout {
                                Text(pointer.formatted(date: .abbreviated, time: .shortened)).bold()
                                ForEach(moment?.bars ?? []) { reset in
                                    Text("\(overview.seriesLabel(of: reset.account)) · \(reset.limitName) reset")
                                    Text("\(DisplayFormat.points(reset.unusedPercent)) unused")
                                }
                                ForEach(moment?.perks ?? []) { perk in
                                    Text("\(overview.seriesLabel(of: perk.account)) · \(perk.title)")
                                    Text(perk.detail)
                                }
                                ForEach(visible) { line in
                                    if let value = line.usage(at: pointer) {
                                        HStack {
                                            Circle().fill(color(for: line.account)).frame(width: 8, height: 8)
                                            Text(overview.seriesLabel(of: line.account))
                                            Spacer()
                                            Text(DisplayFormat.points(value)).bold()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .chartPlotStyle { plot in
                    plot.onGeometryChange(for: CGFloat.self) { $0.size.width } action: { plotWidth = $0 }
                }
                .chartXSelection(value: $pointer)
                .edgeSafeTimeAxis(unit: range.bucketComponent, span: span)
                .chartXScale(domain: span)
                .chartYScale(domain: 0...(perks.isEmpty ? 100 : 120))
                .chartYAxis {
                    AxisMarks(values: [0, 50, 100]) { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let percent = value.as(Int.self) {
                                Text(DisplayFormat.points(percent))
                            }
                        }
                    }
                }
                .frame(height: 220)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 245), alignment: .leading)], alignment: .leading) {
                    ForEach(series) { line in
                        Button {
                            selected = selected == line.account ? nil : line.account
                        } label: {
                            HStack {
                                Image(systemName: selected == line.account ? "checkmark.circle.fill" : "circle.fill")
                                    .foregroundStyle(color(for: line.account))
                                VStack(alignment: .leading) {
                                    Text(line.account.app.displayName).fontWeight(.semibold)
                                    if overview.accounts.filter({ $0.app == line.account.app }).count > 1 {
                                        Text(overview.label(of: line.account)).font(.callout)
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(6)
                            .background(selected == line.account ? Color.accentColor.opacity(0.15) : .clear,
                                        in: RoundedRectangle(cornerRadius: 7))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.bordered)
                        .accessibilityHint(selected == line.account ? "Show all accounts" : "Show only this account")
                        .help(selected == line.account ? "Show all accounts" : "Show only this account")
                    }
                }
            } else {
                ContentUnavailableView("No weekly limits in this range", systemImage: "chart.xyaxis.line")
                    .frame(height: 220)
            }
        }
        .onChange(of: range) { pointer = nil }
        .onChange(of: series.map(\.account)) {
            if let selected, !series.contains(where: { $0.account == selected }) {
                self.selected = nil
            }
        }
    }

    private func color(for account: BarAppAccount) -> Color {
        account.app.brandColor(step: overview.colorStep(of: account))
    }

    @ChartContentBuilder
    private func marks(for line: WeeklyLimitSeries) -> some ChartContent {
        let label = overview.seriesLabel(of: line.account)
        let color = color(for: line.account)
        ForEach(Array(line.segments.enumerated()), id: \.offset) { index, segment in
            ForEach(segment, id: \.date) { (point: LimitHistoryRow.Point) in
                if segment.count == 1 {
                    PointMark(x: .value("Time", point.date), y: .value("Used", point.percent))
                        .foregroundStyle(color)
                        .accessibilityLabel("\(label), \(point.date.formatted())")
                        .accessibilityValue("\(point.percent.formatted())% used")
                } else {
                    LineMark(
                        x: .value("Time", point.date),
                        y: .value("Used", point.percent),
                        series: .value("Account", "\(line.id)/\(index)")
                    )
                    .interpolationMethod(.stepEnd)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineJoin: .round))
                    .foregroundStyle(color)
                    .accessibilityLabel("\(label), \(point.date.formatted())")
                    .accessibilityValue("\(point.percent.formatted())% used")
                }
            }
        }
    }
}
