import BarUICore
import SwiftUI

/// A Bar App's tokens by model for a chosen range.
struct ModelTokensSection: View {
    let account: BarAppAccount
    let overview: LimitsOverview

    @State private var range: TimeRange = .week
    /// Who this view is to the overview, which reads as far back as the
    /// longest range any view shows.
    @State private var viewer = UUID()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Tokens by model")
                    .font(.title2.bold())
                Spacer()
                Picker("Range", selection: $range) {
                    ForEach(TimeRange.allCases) { range in
                        Text(range.label).tag(range)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }

            // Samples arrive every few minutes, so the range only needs to
            // slide that often.
            TimelineView(.everyMinute) { context in
                let usage = overview.tokenUsage(range: range, now: context.date)
                let table = ModelTokensTable(usage: usage, account: account)
                if table.isEmpty {
                    ContentUnavailableView(
                        "No tokens in this range",
                        systemImage: "tablecells",
                        description: Text("Tokens \(overview.seriesLabel(of: account)) counts show up here.")
                    )
                    .frame(height: 160)
                } else {
                    ModelTokensGrid(table: table)
                }
            }
        }
        .task(id: range) {
            await overview.show(range, by: viewer)
        }
        .onDisappear {
            overview.stopShowing(by: viewer)
        }
    }
}

private struct ModelTokensGrid: View {
    let table: ModelTokensTable

    var body: some View {
        ViewThatFits(in: .horizontal) {
            grid
            ScrollView(.horizontal) { grid.fixedSize(horizontal: true, vertical: false) }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(.separator, lineWidth: 1)
        }
    }

    private var grid: some View {
        Grid(alignment: .trailing, horizontalSpacing: 20, verticalSpacing: 8) {
            GridRow {
                Text("Model").gridColumnAlignment(.leading)
                ForEach(table.columns, id: \.self) { type in
                    Text(Self.label(for: type))
                }
                Text("Total")
            }
            .font(.callout)
            .foregroundStyle(.secondary)

            Divider()

            ForEach(table.rows, id: \.model) { row in
                line(row)
            }

            Divider()

            line(table.totals)
                .fontWeight(.semibold)
        }
        .monospacedDigit()
    }

    private func line(_ row: ModelTokensTable.Row) -> some View {
        GridRow {
            Text(row.model)
                .gridColumnAlignment(.leading)
                .textSelection(.enabled)
            ForEach(table.columns, id: \.self) { type in
                if let count = row.tokens[type] {
                    Text(count.formatted())
                } else {
                    Text("–").foregroundStyle(.secondary)
                }
            }
            Text(row.total.formatted())
        }
    }

    private static func label(for type: TokenType) -> String {
        switch type {
        case .input: "Input"
        case .cacheRead: "Cache read"
        case .cacheWrite5m: "Cache write 5m"
        case .cacheWrite1h: "Cache write 1h"
        case .cacheWrite: "Cache write"
        case .output: "Output"
        case .reasoning: "Reasoning"
        }
    }
}
