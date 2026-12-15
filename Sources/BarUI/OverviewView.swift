import BarUICore
import SwiftUI

struct OverviewView: View {
    /// Nil when the Archive couldn't be opened; `archiveFailure` says why.
    let overview: LimitsOverview?
    let archiveFailure: String?

    @State private var range: TimeRange = .week
    /// Who this view is to the overview, which reads as far back as the
    /// longest range any view shows.
    @State private var viewer = UUID()

    var body: some View {
        Group {
            if let overview {
                // The countdowns move on their own; samples only arrive every
                // few minutes, so a half-minute tick keeps them honest.
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    content(overview: overview, cards: overview.cards(now: context.date), problem: overview.problem, now: context.date)
                }
                .task(id: range) {
                    await overview.show(range, by: viewer)
                }
                .onDisappear {
                    overview.stopShowing(by: viewer)
                }
            } else {
                ContentUnavailableView(
                    "The Archive couldn't be opened",
                    systemImage: "externaldrive.badge.exclamationmark",
                    description: Text(archiveFailure ?? "")
                )
            }
        }
        .navigationTitle("Overview")
    }

    @ViewBuilder
    private func content(overview: LimitsOverview, cards: [LimitCard], problem: String?, now: Date) -> some View {
        switch overview.layout {
        case .nothingArchived:
            ContentUnavailableView {
                Label("No Telemetry yet", systemImage: "chart.bar.xaxis")
            } description: {
                Text("Usage from your Bar Apps shows up here once they record Telemetry.")
            } actions: {
                if let problem {
                    ProblemLabel(problem: problem)
                }
            }
        case .sections:
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let problem {
                        ProblemLabel(problem: problem)
                    }
                    LimitsStrip(cards: cards, overview: overview)
                    WeeklyLimitsChart(overview: overview, now: now, range: $range)
                    TokensSection(overview: overview, now: now, range: range)
                    ResetsAndPerksSection(
                        overview: overview,
                        events: overview.events(range: range, now: now),
                        range: range,
                        now: now,
                        tokensDomain: overview.tokenUsage(range: range, now: now).timeDomain(component: range.bucketComponent)
                    )
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 16)
            }
        }
    }
}

struct ProblemLabel: View {
    let problem: String

    var body: some View {
        Label(problem, systemImage: "exclamationmark.triangle")
            .font(.callout)
            .foregroundStyle(.red)
            .textSelection(.enabled)
    }
}

private struct LimitsStrip: View {
    let cards: [LimitCard]
    let overview: LimitsOverview

    @State private var showModels = false

    var body: some View {
        if cards.isEmpty {
            ContentUnavailableView(
                "No Limits being Tracked",
                systemImage: "gauge.with.dots.needle.0percent",
                description: Text("Current Limits show here while a Bar App is Tracking. Each Bar App's page keeps its Limit history.")
            )
            .frame(height: 160)
        } else {
            let plans = cards.filter { !$0.isModelSpecific }
            let models = cards.filter(\.isModelSpecific)
            VStack(alignment: .leading, spacing: 12) {
                Text("Current limits").font(.title2.bold())
                if !plans.isEmpty {
                    rows(plans)
                }
                if !models.isEmpty {
                    DisclosureGroup(isExpanded: $showModels) {
                        rows(models).padding(.top, 8)
                    } label: {
                        HStack {
                            Text("Model limits (\(models.count))").fontWeight(.medium)
                            if let highest = models.max(by: { $0.utilization < $1.utilization }),
                               let warning = highest.severity.label {
                                Text("\(warning) · \(highest.percentUsed)% used")
                                    .foregroundStyle(highest.severity.labelColor)
                            }
                        }
                    }
                }
            }
        }
    }

    private func rows(_ limits: [LimitCard]) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(limits) { card in
                if card.id != limits.first?.id { Divider() }
                LimitRow(card: card, overview: overview)
                    .padding(.vertical, 9)
            }
        }
        .padding(.horizontal, 16)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct LimitRow: View {
    let card: LimitCard
    let overview: LimitsOverview

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                identity.frame(width: 270, alignment: .leading)
                usage.frame(minWidth: 180)
                pace.frame(width: 124, alignment: .leading)
                reset.frame(width: 212, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    identity
                    Spacer()
                    pace
                }
                usage
                reset
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var step: Int { overview.colorStep(of: card.account) }

    private var identity: some View {
        HStack(spacing: 10) {
            BarAppTile(app: card.app, step: step, size: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Text(card.appName).bold()) · \(card.windowName)")
                if overview.accounts.filter({ $0.app == card.app }).count > 1 {
                    Text(overview.label(of: card.account)).textSelection(.enabled)
                }
            }
        }
    }

    private var usage: some View {
        HStack(spacing: 12) {
            Text(DisplayFormat.points(card.percentUsed))
                .font(.title2.bold()).monospacedDigit()
                .frame(minWidth: 54, alignment: .trailing)
                .accessibilityLabel("\(card.percentUsed)% used")
            LimitMeter(fraction: card.utilization / 100, color: card.severity.meterColor(for: card.app, step: step),
                       paceMark: card.windowElapsed, height: 8)
                .help("The tick marks how much of the limit period has elapsed.")
        }
    }

    private var pace: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let label = card.severity.label {
                Text(label).bold().foregroundStyle(card.severity.labelColor)
            }
            if let text = card.paceText, let gap = card.paceGap {
                PaceLabel(text: text, gap: gap, emphasised: true)
            }
        }
    }

    private var reset: some View {
        Text(card.resetDetailText.replacingOccurrences(of: " · in ", with: "\nin "))
            .monospacedDigit()
            .fixedSize(horizontal: false, vertical: true)
    }
}
