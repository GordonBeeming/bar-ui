import Foundation
import Testing
@testable import BarUICore

@Suite("Weekly limits on Overview")
struct WeeklyLimitSeriesTests {
    @Test("Only account-wide weekly limits qualify, even when labels and durations match")
    func weeklyIDs() {
        for (app, id, expected) in [
            (BarApp.claudeBar, "weekly_all", true),
            (.claudeBar, "weekly_scoped:Fable", false),
            (.claudeBar, "weekly_scoped:claude-opus", false),
            (.claudeBar, "session", false),
            (.codexBar, "codex:10080", true),
            (.codexBar, "other:10080", false),
            (.grokBar, "credits:10080", true),
            (.grokBar, "credits:weekly", true),
            (.grokBar, "credits:monthly", false)
        ] {
            let limit = LimitDescriptor(id: id, name: "Weekly", windowDurationMinutes: id == "credits:weekly" ? nil : 10080, modelID: nil)
            let sample = ArchivedSample(timeUnixNano: 1, value: 50)
            let history = LimitHistory(app: app, limit: limit, utilization: [sample], latest: sample, resets: [])
            #expect(WeeklyLimitSeries.histories(from: [history], starts: []).count == (expected ? 1 : 0), "Limit \(id)")
        }
    }

    @Test("Returning to Grok’s weekly fallback never joins points across another limit ID")
    func alternatingWeeklyIDs() throws {
        func history(_ id: String, _ minutes: [Int64], _ value: Double) -> LimitHistory {
            let samples = minutes.map { ArchivedSample(timeUnixNano: $0 * 60_000_000_000, value: value) }
            let limit = LimitDescriptor(id: id, name: "Weekly", windowDurationMinutes: nil, modelID: nil)
            return LimitHistory(app: .grokBar, limit: limit, utilization: samples, latest: samples.last, resets: [])
        }
        let fallback = history("credits:weekly", [0, 10, 15], 25)
        let explicit = history("credits:10080", [5, 10], 70)
        for histories in [[fallback, explicit], [explicit, fallback]] {
            let lines = WeeklyLimitSeries.histories(from: histories, starts: [])
            #expect(lines.count == 1)
            let line = try #require(lines.first?.visible(in: .all, now: Date(timeIntervalSince1970: 1000)))
            #expect(line.segments.map(\.count) == [1, 2, 1])
            #expect(line.usage(at: Date(timeIntervalSince1970: 600)) == 70)
        }
    }

    @Test("An older sampling cadence cannot change the gaps in the displayed day")
    func rangeLocalGaps() throws {
        let now = Date(timeIntervalSince1970: 1_791_791_400)
        func day(_ hours: [Int]) throws -> WeeklyLimitSeries {
            let samples = hours.map {
                ArchivedSample(timeUnixNano: now.addingTimeInterval(-Double($0) * 3600).unixNano, value: 40)
            }
            let limit = LimitDescriptor(id: "weekly_all", name: "Weekly", windowDurationMinutes: 10080, modelID: nil)
            let history = LimitHistory(app: .claudeBar, limit: limit, utilization: samples, latest: samples.last, resets: [])
            let raw = WeeklyLimitSeries.histories(from: [history], starts: [])
            return try #require(raw.first?.visible(in: .day, now: now))
        }
        let longer = try day([30, 29, 28, 27, 6, 0])
        let shorter = try day([6, 0])
        #expect(longer.segments == shorter.segments)
        #expect(longer.usage(at: now.addingTimeInterval(-10800)) == 40)
    }

    @MainActor
    @Test("A shorter range clips each account independently and preserves isolated samples")
    func rangeAndAccounts() async throws {
        let fixture = try ImportFixture()
        let now = Date(timeIntervalSince1970: 1_791_791_400)
        let limit = LimitDescriptor(id: "weekly_all", name: "Weekly", windowDurationMinutes: 10080, modelID: nil)
        func sample(_ account: String, _ minutesAgo: Int64, _ value: Double) -> LimitSample {
            LimitSample(app: .claudeBar, accountID: account, limit: limit, metric: .utilization,
                        timeUnixNano: (1_791_791_400 - minutesAgo * 60) * 1_000_000_000, value: value)
        }
        let records = TelemetryRecords(limitSamples: [
            sample("a", 3000, 30), sample("a", 20, 40), sample("a", 15, 40),
            sample("a", 10, 40), sample("a", 5, 2), sample("b", 5, 70), sample("c", 3000, 10)
        ])
        try await fixture.archive.record(records, progress: ImportProgress(app: .claudeBar, fileName: "seed.jsonl", byteOffset: 1, droppedRecords: 0))
        let overview = LimitsOverview(archive: fixture.archive, now: { now })
        await overview.show(.week, by: UUID())
        let week = overview.weeklyLimits(range: .week, now: now)
        #expect(week.count == 3)
        #expect(week.first { $0.account.accountID == "a" }?.segments.count == 2)
        let account = try #require(week.first { $0.account.accountID == "a" })
        #expect(account.usage(at: now.addingTimeInterval(-3600)) == nil)
        #expect(account.usage(at: now.addingTimeInterval(-420)) == 40)
        #expect(account.usage(at: now.addingTimeInterval(-300)) == 2)
        #expect(account.usage(at: now) == nil)
        let day = overview.weeklyLimits(range: .day, now: now).sorted { $0.account < $1.account }
        let nearDot = now.addingTimeInterval(-295)
        let snapped = WeeklyLimitSeries.hoverDate(nearDot, in: day, reach: 10)
        #expect(snapped == now.addingTimeInterval(-300))
        #expect(day.last?.usage(at: snapped) == 70)
        let reset = now.addingTimeInterval(-288)
        #expect(WeeklyLimitSeries.hoverDate(nearDot, in: day, reach: 10, event: reset) == snapped)
        #expect(WeeklyLimitSeries.hoverDate(reset.addingTimeInterval(-3), in: day, reach: 10, event: reset) == reset)
        #expect(WeeklyLimitSeries.hoverDate(now, in: day, reach: 10) == now)
        #expect(day.map(\.account.accountID) == ["a", "b"])
        #expect(day.map { $0.segments.flatMap { $0.map(\.percent) } } == [[40, 40, 2], [70]])
    }
}
