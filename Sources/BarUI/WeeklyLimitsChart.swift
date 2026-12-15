import BarUICore
import Charts
import SwiftUI

struct WeeklyLimitsChart: View {
    let overview: LimitsOverview
    let now: Date
    @Binding var range: TimeRange

    var body: some View {
        WeeklyLimitsPlot(overview: overview, now: now, series: overview.weeklyLimits(range: range, now: now), range: $range)
    }
}

private struct WeeklyLimitsPlot: View {
    let overview: LimitsOverview
    let now: Date
    let series: [WeeklyLimitSeries]
    @Binding var range: TimeRange
    @State private var selected: BarAppAccount?
    @State private var pointer: Date?
    @State private var plotWidth: CGFloat = 1_000

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Weekly limits")
                    .font(.title2.bold())
                Spacer()
                Picker("Overview range", selection: $range) {
                    ForEach(TimeRange.allCases) { range in
                        Text(range.label).tag(range)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }

            if let earliest = series.compactMap({ $0.segments.first?.first?.date }).min() {
                let start = range.start(now: now) ?? min(earliest, now.addingTimeInterval(-1))
                let visible = series.filter { selected == nil || selected == $0.account }
                Chart {
                    ForEach(visible) { line in
                        marks(for: line)
                    }
                    if let date = pointer {
                        let reach = 5 * now.timeIntervalSince(start) / max(1, plotWidth)
                        let pointer = WeeklyLimitSeries.hoverDate(date, in: visible, reach: reach)
                        HoverRule(date: pointer, extent: start...now) {
                            ChartCallout {
                                Text(pointer.formatted(date: .abbreviated, time: .shortened)).bold()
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
                .edgeSafeTimeAxis(unit: range.bucketComponent, span: start...now)
                .chartXScale(domain: start...now)
                .chartYScale(domain: 0...100)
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
                .frame(height: 180)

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
                    .frame(height: 180)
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
