import AppKit
import StarboardKit
import SwiftUI
import WidgetKit

/// Everything a glass panel draws for one account.
public struct RepoWidgetView: View {
    /// The margin macOS keeps between a system widget's content and its edge, measured on the
    /// desktop. A glass panel pads its content by it, so its content is spaced like a system widget's.
    public nonisolated static let contentMargin: CGFloat = 17.5

    private let state: AccountState
    private let selection: RepoSelection
    private let family: WidgetFamily
    /// What to tell the user to do before any account is chosen.
    private let editHint: String
    /// Runs when a repository is opened from the panel, which marks its news as seen.
    private let onAcknowledge: (@MainActor (Repo) -> Void)?

    public init(
        state: AccountState,
        selection: RepoSelection,
        family: WidgetFamily,
        editHint: String,
        onAcknowledge: (@MainActor (Repo) -> Void)? = nil
    ) {
        self.state = state
        self.selection = selection
        self.family = family
        self.editHint = editHint
        self.onAcknowledge = onAcknowledge
    }

    /// The size of a panel showing this state. Its height follows the number of rows: six rows fill
    /// the height macOS gives a widget of this size, and fewer leave the rows as much room each, so
    /// that a short list has no empty space under it. With nothing to list, the panel takes its full size.
    public static func panelSize(
        for state: AccountState,
        selection: RepoSelection,
        family: WidgetFamily
    ) -> CGSize {
        let full = family.panelSize.pointSize
        guard case .ready(let snapshot, _) = state, let listed = rows(in: snapshot, selection: selection) else {
            return full
        }
        return CGSize(width: full.width, height: PanelMeasures(family: family).height(rows: listed).rounded())
    }

    /// The rows a panel lists for an account, or nil when it has nothing to list.
    static func rows(in snapshot: AccountSnapshot, selection: RepoSelection) -> Int? {
        // Six is the most any size can hold, so the same repositories show up in all of them.
        let count = min(selection.limit, PanelMeasures.mostRows, selection.ranked(snapshot.repos).count)
        return count > 0 ? count : nil
    }

    public var body: some View {
        Group {
            switch state {
            case .unconfigured:
                MessageView(symbol: "square.and.pencil", text: editHint)
            case .ready(let snapshot, let isStale):
                AccountView(
                    snapshot: snapshot,
                    selection: selection,
                    isStale: isStale,
                    family: family,
                    onAcknowledge: onAcknowledge
                )
            case .failed(let failure):
                MessageView(symbol: "exclamationmark.triangle", text: Strings.failure(failure))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// The vertical measures a panel is laid out with at one size. They are kept apart from the view so
/// that a panel's height can be worked out for a number of rows before anything is drawn.
struct PanelMeasures {
    let family: WidgetFamily

    /// The most rows any size shows: the same limit must look the same in every size.
    static let mostRows = RepoSelection.limitRange.upperBound

    /// Rows are never set closer together than this, however many of them have to fit.
    static let tightestSpacing: CGFloat = 2

    private var isSmall: Bool { family == .systemSmall }

    private var isLarge: Bool { family == .systemLarge }

    /// What a row is about high, which decides how many rows a size can hold.
    var rowHeight: CGFloat { isLarge ? 20 : 13 }

    /// The sizes come from the widgets as macOS lays them out: 162 by 162, 342 by 162 and 342 by 342.
    var avatarSize: CGFloat {
        switch family {
        case .systemSmall: 16
        case .systemLarge: 22
        default: 18
        }
    }

    var avatarPadding: CGFloat { isLarge ? 4 : 3 }

    /// The header capsule, padding included.
    var headerHeight: CGFloat { avatarSize + 2 * avatarPadding }

    var headerPadding: CGFloat { isSmall ? 8 : isLarge ? 6 : 4 }

    /// The summary line only the large size has room for.
    var summaryHeight: CGFloat { isLarge ? 20 : 0 }

    /// How the capsule marking new stars or forks is drawn. It stays shorter than a row's text.
    var notice: NoticeStyle {
        switch family {
        case .systemLarge: .large
        case .systemSmall: .small
        default: .medium
        }
    }

    /// Everything in a panel of this size that is not a row: the margins, the header and the summary.
    var fixedHeight: CGFloat {
        2 * RepoWidgetView.contentMargin + headerHeight + headerPadding + summaryHeight
    }

    /// The room the rows share in a panel of the full height.
    private var fullRoom: CGFloat { family.panelSize.pointSize.height - fixedHeight }

    /// The height of a panel that lists `rows` rows at this size. Six rows give the full height. Fewer
    /// rows keep the room each of them has there, so the panel is shorter by what the missing rows took.
    func height(rows: Int) -> CGFloat {
        let count = max(rows, 1)
        let spacing = rowSpacing(count: Self.mostRows, in: fullRoom)
        return fixedHeight + CGFloat(count) * rowHeight + CGFloat(count - 1) * spacing
    }

    /// Leftover height is shared out between the rows, so the list fills the space it is given.
    func rowSpacing(count: Int, in room: CGFloat) -> CGFloat {
        guard count > 1 else { return 0 }
        let spare = room - CGFloat(count) * rowHeight
        let widest: CGFloat = isLarge ? 30 : 8
        return min(widest, max(Self.tightestSpacing, spare / CGFloat(count - 1)))
    }
}

/// How the capsule marking new stars or forks is drawn at one size.
struct NoticeStyle {
    let textSize: CGFloat
    /// The capsule's height. It stays under the height of a row's text, so a row with a capsule is as
    /// tall as one without.
    let height: CGFloat
    /// How far the capsule's text keeps from its ends.
    let inset: CGFloat
    /// The small size has no room beside its counts, so its capsule takes the place of the symbol and
    /// sits close up against the number: a wide one would leave no room for the repository's name.
    let replacesSymbol: Bool

    static let large = NoticeStyle(textSize: 9.5, height: 15, inset: 3.5, replacesSymbol: false)
    static let medium = NoticeStyle(textSize: 8, height: 11.5, inset: 3, replacesSymbol: false)
    static let small = NoticeStyle(textSize: 7.5, height: 11, inset: 2, replacesSymbol: true)
}

/// A configured account. Every size shows the same header and the same columns: each repository's
/// place, its name, and its stars and forks. Only how many rows fit differs.
private struct AccountView: View {
    let snapshot: AccountSnapshot
    let selection: RepoSelection
    let isStale: Bool
    let family: WidgetFamily
    /// Runs when a repository is opened, which marks its news as seen.
    var onAcknowledge: (@MainActor (Repo) -> Void)?

    private var measures: PanelMeasures { PanelMeasures(family: family) }

    private var isSmall: Bool { family == .systemSmall }

    private var isLarge: Bool { family == .systemLarge }

    /// The account's repositories, most-starred first.
    private var ranked: [Repo] { selection.ranked(snapshot.repos) }

    private var totalStars: Int { ranked.reduce(0) { $0 + $1.stars } }

    private var totalForks: Int { ranked.reduce(0) { $0 + $1.forks } }

    /// The large size has room to spare, so it says everything a little bigger.
    private var rowFont: Font {
        switch family {
        case .systemLarge: .title3.weight(.medium)
        case .systemSmall: .caption.weight(.medium)
        default: .caption.weight(.semibold)
        }
    }

    private var countFont: Font {
        switch family {
        case .systemLarge: .body.weight(.semibold)
        default: rowFont
        }
    }

    /// The disc a row's place is written in: as tall as the row, except in the small size, where
    /// every point of width is needed for the names.
    private var rankDiameter: CGFloat { isLarge ? 20 : isSmall ? 10 : 13 }

    private var rankTextSize: CGFloat { isLarge ? 12 : isSmall ? 7.5 : 9 }

    private var symbolSize: CGFloat { isLarge ? 10 : 8 }

    var body: some View {
        GeometryReader { proxy in
            let room = proxy.size.height - measures.headerHeight - measures.headerPadding - measures.summaryHeight
            let rows = rows(fitting: room)
            VStack(alignment: .leading, spacing: 0) {
                header
                if rows.isEmpty {
                    MessageView(symbol: "tray", text: Strings.noRepos)
                } else {
                    Grid(
                        alignment: .leading,
                        horizontalSpacing: isSmall ? 4 : 8,
                        verticalSpacing: measures.rowSpacing(count: rows.count, in: room)
                    ) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { place, repo in
                            row(repo, rank: place + 1)
                        }
                    }
                }
            }
            .opacity(isStale ? 0.55 : 1)
        }
    }

    /// The rows the panel lists, should the height it is given not be enough for all of them.
    private func rows(fitting room: CGFloat) -> [Repo] {
        let wanted = RepoWidgetView.rows(in: snapshot, selection: selection) ?? 0
        for count in stride(from: wanted, through: 1, by: -1) {
            let height = CGFloat(count) * measures.rowHeight + CGFloat(count - 1) * PanelMeasures.tightestSpacing
            if height <= room { return Array(ranked.prefix(count)) }
        }
        return Array(ranked.prefix(min(wanted, 1)))
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: isLarge ? 6 : 0) {
            HStack(spacing: isSmall ? 4 : 6) {
                AvatarView(snapshot: snapshot, size: measures.avatarSize)
                Text(verbatim: "@\(snapshot.username)")
                    .font(isSmall ? .caption.weight(.semibold) : .headline)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if isStale {
                    Image(systemName: "clock")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(Strings.staleLabel)
                }
                Spacer(minLength: isSmall ? 4 : 8)
                // The total always shows in full; a long name gives way first.
                CountLabel(
                    value: totalStars,
                    symbol: "star.fill",
                    font: isSmall ? .caption.weight(.bold) : .system(.title3, design: .rounded).weight(.bold),
                    symbolSize: isSmall ? 9 : 11,
                    short: isSmall
                )
                .fixedSize()
                .layoutPriority(1)
            }
            .padding(.horizontal, isSmall ? 6 : 8)
            .padding(.vertical, measures.avatarPadding)
            .modifier(GlassCapsule(strength: (dark: 0.16, light: 0.08)))

            if isLarge {
                Text(Strings.summary(repoCount: ranked.count, forks: totalForks))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .padding(.leading, 8)
            }
        }
        .padding(.bottom, measures.headerPadding)
    }

    /// Each cell opens the repository, which marks its news as seen too. A link tints its label blue,
    /// so the cells draw themselves instead.
    private func row(_ repo: Repo, rank: Int) -> some View {
        let unseen = snapshot.unseen(for: repo)
        let open: @MainActor () -> Void = { onAcknowledge?(repo) }
        return GridRow {
            RankLabel(rank: rank, diameter: rankDiameter, textSize: rankTextSize)
            RepoLink(url: repo.url, onOpen: open) {
                Text(verbatim: repo.name)
                    .font(rowFont)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    // The name takes whatever the counts leave, so they line up at the right edge.
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            RepoLink(url: repo.url, onOpen: open) {
                CountLabel(
                    value: repo.stars,
                    symbol: "star.fill",
                    font: countFont,
                    symbolSize: symbolSize,
                    short: isSmall,
                    increase: news(unseen.stars, said: Strings.newStars(unseen.stars))
                )
            }
            .gridColumnAlignment(.trailing)
            .fixedSize()
            RepoLink(url: repo.url, onOpen: open) {
                CountLabel(
                    value: repo.forks,
                    symbol: "arrow.triangle.branch",
                    font: countFont,
                    symbolSize: symbolSize,
                    short: isSmall,
                    increase: news(unseen.forks, said: Strings.newForks(unseen.forks))
                )
            }
            .gridColumnAlignment(.trailing)
            .fixedSize()
        }
    }

    /// The capsule marking what a count has gained, or nothing when it has gained nothing.
    private func news(_ amount: Int, said label: String) -> NewCount? {
        guard amount > 0 else { return nil }
        return NewCount(amount: amount, style: measures.notice, short: isSmall, label: label)
    }
}

/// `content` with a see-through link laid over it, which keeps the content's own colors.
private struct RepoLink<Content: View>: View {
    let url: URL
    /// Runs as the link is followed, before the repository opens.
    var onOpen: @MainActor () -> Void = {}
    @ViewBuilder let content: () -> Content

    var body: some View {
        let open = onOpen
        return content()
            .overlay { Link(destination: url) { Color.clear } }
            .environment(\.openURL, OpenURLAction { _ in
                open()
                return .systemAction
            })
    }
}

/// The account's profile picture, or its initial when the picture could not be downloaded.
private struct AvatarView: View {
    let snapshot: AccountSnapshot
    let size: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if let image = snapshot.avatarPNG.flatMap({ NSImage(data: $0) }) {
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(Circle())
        } else {
            let accent = StarboardColors.accent(dark: colorScheme == .dark)
            ZStack {
                Circle().fill(accent.opacity(0.22))
                Text(verbatim: String(snapshot.username.prefix(1)).uppercased(with: .current))
                    .font(.system(size: size * 0.5, weight: .bold, design: .rounded))
                    .foregroundStyle(accent)
            }
            .frame(width: size, height: size)
        }
    }
}

/// A repository's place in the list, so that the order reads at a glance. The leader sits on a disc.
private struct RankLabel: View {
    let rank: Int
    let diameter: CGFloat
    let textSize: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    private var leader: Bool { rank == 1 }

    private var accent: Color { StarboardColors.accent(dark: colorScheme == .dark) }

    var body: some View {
        label
            .foregroundStyle(leader ? AnyShapeStyle(accent) : AnyShapeStyle(.primary.opacity(0.75)))
            .background {
                if leader {
                    Circle().fill(accent.opacity(colorScheme == .dark ? 0.3 : 0.18))
                }
            }
            .frame(width: diameter, height: diameter)
    }

    private var label: some View {
        Text(rank, format: .number)
            .font(.system(size: textSize, weight: leader ? .bold : .semibold, design: .rounded))
            .monospacedDigit()
    }
}

/// A glass capsule drawn by hand from plain shapes, so that the header looks the same on every macOS
/// Starboard runs on.
private struct GlassCapsule: ViewModifier {
    /// How much of the tint shows in each appearance.
    var strength: (dark: Double, light: Double)

    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let dark = colorScheme == .dark
        let tint = StarboardColors.accent(dark: dark).opacity(dark ? strength.dark : strength.light)
        content.background {
            Capsule()
                .fill(tint)
                .overlay {
                    // The rim of a glass shape: bright along the top edge, fading down the sides.
                    Capsule().strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(dark ? 0.26 : 0.6), .white.opacity(0.04)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.8
                    )
                }
                .overlay {
                    // A soft sheen across the upper half.
                    Capsule()
                        .fill(LinearGradient(colors: [.white.opacity(dark ? 0.14 : 0.3), .clear], startPoint: .top, endPoint: .center))
                        .padding(1)
                }
        }
    }
}
