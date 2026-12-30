import BarUICore
import SwiftUI

/// The Archive keeps the unused share of each reset visible alongside the event list.
struct ResetsAndPerksPageView: View {
    /// Nil when the Archive couldn't be opened; `archiveFailure` says why.
    let overview: LimitsOverview?
    let archiveFailure: String?

    let range: TimeRange
    /// Who this view is to the overview, which reads as far back as the
    /// longest range any view shows.
    @State private var viewer = UUID()

    var body: some View {
        Group {
            if let overview {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            // A failed read keeps the last events, so without
                            // this a short history would pass for the whole Archive.
                            if let problem = overview.problem {
                                ProblemLabel(problem: problem)
                            }
                            ResetsAndPerksSection(
                                overview: overview,
                                events: overview.events(range: range, now: context.date),
                                range: range,
                                now: context.date,
                                presentation: .unusedAtReset,
                                tokensDomain: nil
                            )
                        }
                        .padding(.horizontal, 32)
                        .padding(.vertical, 16)
                    }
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
        .navigationTitle(ArchivePage.events.title)
    }
}
