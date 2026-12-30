import Foundation

public struct WeeklyLimitSeries: Identifiable, Sendable {
    public let account: BarAppAccount
    public var id: String { account.id }
    public let segments: [[LimitHistoryRow.Point]]

    struct History {
        let account: BarAppAccount
        let runs: [[ArchivedSample]]
        let trackingStarts: [Date]

        // The archive can serve a longer range to another window. Only
        // visible samples should determine the typical sampling interval.
        func visible(in range: TimeRange, now: Date) -> WeeklyLimitSeries? {
            let floor = range.start(now: now)?.unixNano ?? Int64.min
            let ceiling = now.unixNano
            let segments = runs.flatMap { run in
                let samples = run.filter { $0.timeUnixNano >= floor && $0.timeUnixNano <= ceiling }
                return LimitHistoryRow.segments(of: samples, trackingStarts: trackingStarts)
            }
            guard !segments.isEmpty else { return nil }
            return WeeklyLimitSeries(account: account, segments: segments.map(WeeklyLimitSeries.compact))
        }
    }

    static func histories(from histories: [LimitHistory], starts: [TrackingStartedEvent]) -> [History] {
        // Grok can switch between a weekly type and an explicit duration.
        // Keep one legend entry without connecting runs across the ID change.
        let grouped = Dictionary(grouping: histories.filter(isWeekly), by: \.account)
        return grouped.map { account, histories in
            let dates = starts.filter { $0.app == account.app }.map { Date(unixNano: $0.timeUnixNano) }
            return History(account: account, runs: runs(histories), trackingStarts: dates)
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

    /// Snap the entire readout to the nearest visible dot or event so the timestamp and all
    /// accounts refer to the same instant, even across tracking gaps.
    public static func hoverDate(_ date: Date, in lines: [Self], reach: TimeInterval, event: Date? = nil) -> Date {
        var candidates = lines.flatMap { line in
            line.segments.compactMap { $0.count == 1 ? $0.first?.date : nil }
        }
        if let event { candidates.append(event) }
        guard let closest = candidates.min(by: { abs($0.timeIntervalSince(date)) < abs($1.timeIntervalSince(date)) }),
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

    private static func compact(_ points: [LimitHistoryRow.Point]) -> [LimitHistoryRow.Point] {
        points.indices.compactMap { i in
            if i > 0, i + 1 < points.count,
               points[i - 1].percent == points[i].percent,
               points[i].percent == points[i + 1].percent {
                return nil
            }
            return points[i]
        }
    }
}
