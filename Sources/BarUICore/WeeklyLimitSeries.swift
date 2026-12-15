import Foundation

public struct WeeklyLimitSeries: Identifiable, Sendable {
    public let account: BarAppAccount
    public var id: String { account.id }
    public private(set) var segments: [[LimitHistoryRow.Point]]

    static func series(from histories: [LimitHistory], starts: [TrackingStartedEvent]) -> [Self] {
        // Grok can switch between a weekly type and an explicit duration.
        // Keep one legend entry without connecting runs across the ID change.
        let grouped = Dictionary(grouping: histories.filter(isWeekly), by: \.account)
        return grouped.map { account, histories in
            let dates = starts.filter { $0.app == account.app }.map { Date(unixNano: $0.timeUnixNano) }
            let segments = runs(histories).flatMap {
                LimitHistoryRow.segments(of: $0, trackingStarts: dates)
            }
            return Self(account: account, segments: segments)
        }.sorted { $0.account < $1.account }
    }

    private static func runs(_ histories: [LimitHistory]) -> [[ArchivedSample]] {
        guard histories.count > 1 else { return histories.map(\.utilization) }

        // A fallback ID can recur. Prefer the explicit duration when both
        // descriptors report the same instant.
        var byTime: [Int64: (id: String, sample: ArchivedSample)] = [:]
        for history in histories {
            for sample in history.utilization {
                if history.limit.id == "credits:weekly", byTime[sample.timeUnixNano] != nil { continue }
                byTime[sample.timeUnixNano] = (history.limit.id, sample)
            }
        }
        var runs: [[ArchivedSample]] = []
        var previous: String?
        for entry in byTime.values.sorted(by: { $0.sample.timeUnixNano < $1.sample.timeUnixNano }) {
            if entry.id != previous {
                runs.append([])
                previous = entry.id
            }
            runs[runs.count - 1].append(entry.sample)
        }
        return runs
    }

    private static func isWeekly(_ history: LimitHistory) -> Bool {
        // Scoped limits can have the same duration and no model ID (Fable).
        guard history.limit.modelID == nil, !history.utilization.isEmpty else { return false }
        switch (history.app, history.limit.id) {
        case (.claudeBar, "weekly_all"), (.codexBar, "codex:10080"),
             (.grokBar, "credits:10080"), (.grokBar, "credits:weekly"):
            return true
        default:
            return false
        }
    }

    /// Snap the entire readout to a visible dot so the timestamp and all
    /// accounts refer to the same instant, even across tracking gaps.
    public static func hoverDate(_ date: Date, in lines: [Self], reach: TimeInterval) -> Date {
        let dots = lines.flatMap { line in
            line.segments.compactMap { $0.count == 1 ? $0.first?.date : nil }
        }
        guard let closest = dots.min(by: { abs($0.timeIntervalSince(date)) < abs($1.timeIntervalSince(date)) }),
              abs(closest.timeIntervalSince(date)) <= reach else { return date }
        return closest
    }

    /// The last observed level at the pointer, never carried across a tracking gap.
    public func usage(at date: Date) -> Double? {
        for run in segments {
            guard let first = run.first, let last = run.last, first.date <= date, date <= last.date else { continue }
            return run.last { $0.date <= date }?.percent
        }
        return nil
    }

    // Another window can be showing a longer range. Trim before dropping
    // redundant points so a flat stretch still starts at its first visible sample.
    func visible(in range: TimeRange, now: Date) -> Self? {
        let start = range.start(now: now) ?? .distantPast
        var result = self
        result.segments = segments.compactMap { segment in
            let points = segment.drop { $0.date < start }.prefix { $0.date <= now }
            guard !points.isEmpty else { return nil }
            return points.indices.compactMap { i in
                if i > points.startIndex, i + 1 < points.endIndex,
                   points[i - 1].percent == points[i].percent,
                   points[i].percent == points[i + 1].percent {
                    return nil
                }
                return points[i]
            }
        }
        return result.segments.isEmpty ? nil : result
    }
}
