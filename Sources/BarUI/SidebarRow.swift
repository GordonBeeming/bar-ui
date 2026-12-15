import AppKit
import BarUICore
import SwiftUI

struct SidebarRow: View {
    let item: SidebarItem
    /// Only set for Bar App rows.
    var barAppState: TrackingState?
    /// What an Account row says, such as its email address.
    var accountTitle: String?
    /// The shade of the Bar App's colour the Account's dot is drawn in.
    var accountStep = 0

    var body: some View {
        switch item {
        case .overview:
            Label(item.title, systemImage: "square.grid.2x2")
        case .barApp(let app):
            Label {
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title)
                    if let barAppState {
                        TrackingStateLabel(state: barAppState)
                    }
                }
            } icon: {
                BarAppTile(app: app)
            }
            .accessibilityElement(children: .combine)
        case .account(let account):
            Label {
                let title = accountTitle ?? item.title
                ViewThatFits(in: .horizontal) {
                    Text(title).fixedSize()
                    Text(title.replacingOccurrences(of: "@", with: "\n@"))
                        .lineLimit(2)
                        .truncationMode(.middle)
                }
                .font(.callout)
                .help(title)
                .accessibilityLabel(title)
            } icon: {
                Circle()
                    .fill(account.app.brandColor(step: accountStep))
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
            }
            .padding(.leading, 6)
        case .archive(let page):
            Label(item.title, systemImage: page.systemImage)
        }
    }
}

private struct TrackingStateLabel: View {
    let state: TrackingState

    var body: some View {
        HStack(spacing: 4) {
            if state == .tracking {
                // Colour alone doesn't carry meaning here; the text does, the
                // dot just makes the one active state easy to spot.
                Circle()
                    .fill(.green)
                    .frame(width: 6, height: 6)
                    .accessibilityHidden(true)
            }
            Text(state.title)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

struct BarAppTile: View {
    let app: BarApp
    var step = 0
    var size: CGFloat = 18

    var body: some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(app.brandColor(step: step))
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: app.systemImage)
                    .font(.system(size: size * 0.55, weight: .bold))
                    .foregroundStyle(app.symbolColor)
            }
            .accessibilityHidden(true)
    }
}

private extension ArchivePage {
    var systemImage: String {
        switch self {
        case .events: "text.alignleft"
        case .imports: "square.and.arrow.down"
        }
    }
}

private extension BarApp {
    var systemImage: String {
        switch self {
        case .claudeBar: "asterisk"
        case .codexBar: "chevron.forward"
        case .grokBar: "sparkle"
        }
    }
}
