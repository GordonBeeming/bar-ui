import BarUICore
import SwiftUI

/// Tokens over time, stacked by kind, with the tiles that sum the same
/// range. One range control drives both so they can't disagree. The range
/// belongs to the Overview, which also uses it for the Events list.
struct TokensSection: View {
    let overview: LimitsOverview
    let now: Date

    let range: TimeRange
    @State private var includeCache = true

    var body: some View {
        let usage = overview.tokenUsage(range: range, now: now)
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Tokens over time").font(.title2.bold())
                Spacer()
                Toggle("Show cache reads on chart", isOn: $includeCache)
            }
            TokensChart(usage: usage, range: range, overview: overview, includeCache: includeCache)

            TokenTiles(usage: usage)
            if !usage.totalByAccount.isEmpty {
                DisclosureGroup("Tokens by account") {
                    ForEach(usage.totalByAccount.keys.sorted()) { account in
                        LabeledContent(overview.seriesLabel(of: account)) {
                            Text((usage.totalByAccount[account] ?? 0).formatted()).monospacedDigit()
                        }
                    }
                }
            }
        }
    }
}

private struct TokensChart: View {
    let usage: TokenUsage
    let range: TimeRange
    let overview: LimitsOverview
    let includeCache: Bool

    var body: some View {
        if usage.total == 0 {
            ContentUnavailableView(
                "No tokens in this range",
                systemImage: "chart.bar",
                description: Text("Tokens your Bar Apps count show up here.")
            )
            .frame(height: 220)
        } else if !includeCache && usage.cacheRead == usage.total {
            ContentUnavailableView("Only cache reads in this range", systemImage: "chart.bar")
                .frame(height: 220)
        } else {
            StackedTokensChart(usage: usage, unit: range.bucketComponent, includeCache: includeCache, label: overview.seriesLabel(of:))
                .frame(height: 220)
                .accessibilityLabel(includeCache ? "Tokens over time, stacked by cache reads, input and output" : "Input and output tokens over time")
        }
    }
}

private struct TokenTiles: View {
    let usage: TokenUsage

    private let columns = [GridItem(.adaptive(minimum: 220), spacing: 16, alignment: .top)]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
            TokenTile(
                title: "Total tokens",
                value: DisplayFormat.tokens(usage.total),
                detail: "Includes cache reads"
            )
            TokenTile(
                title: "Output tokens",
                value: DisplayFormat.tokens(usage.output),
                detail: usage.reasoningShareOfOutput.map { "\(DisplayFormat.share($0)) reasoning" } ?? "No output yet"
            )
            TokenTile(
                title: "Read from cache",
                value: usage.cacheReadShareOfInput.map(DisplayFormat.share) ?? "–",
                detail: usage.cacheReadShareOfInput == nil
                    ? "No input yet"
                    : "\(DisplayFormat.tokens(usage.cacheRead)) of \(DisplayFormat.tokens(usage.input)) input"
            )
        }
    }
}

private struct TokenTile: View {
    let title: String
    let value: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.callout)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 28, weight: .bold))
                .monospacedDigit()
            Text(detail.isEmpty ? " " : detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(.separator, lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }
}
