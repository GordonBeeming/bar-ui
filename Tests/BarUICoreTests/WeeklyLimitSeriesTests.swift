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
            #expect(WeeklyLimitSeries.series(from: [history], starts: []).count == (expected ? 1 : 0), "Limit \(id)")
        }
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
        #expect(WeeklyLimitSeries.hoverDate(now, in: day, reach: 10) == now)
        #expect(day.map(\.account.accountID) == ["a", "b"])
        #expect(day.map { $0.segments.flatMap { $0.map(\.percent) } } == [[40, 40, 2], [70]])
    }
}
