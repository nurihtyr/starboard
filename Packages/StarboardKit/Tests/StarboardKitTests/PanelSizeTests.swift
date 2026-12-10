import Testing
import WidgetKit
@testable import StarboardKit
@testable import StarboardUI

/// The size a panel takes for what it shows, which has to agree with what it draws into it.
@MainActor
struct PanelSizeTests {
    private let families: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge]

    private func snapshot(repos: Int) -> AccountSnapshot {
        AccountSnapshot(
            username: "ada",
            repos: (0..<repos).map {
                Repo(name: "repo\($0)", stars: repos - $0, forks: 0, isFork: false, url: URL(string: "https://github.com/ada/repo\($0)")!)
            },
            fetchedAt: Date(timeIntervalSince1970: 0)
        )
    }

    private func size(repos: Int, limit: Int = 6, family: WidgetFamily) -> CGSize {
        RepoWidgetView.panelSize(
            for: .ready(snapshot(repos: repos), isStale: false),
            selection: RepoSelection(limit: limit),
            family: family
        )
    }

    @Test
    func sixRowsFillAWidgetSizedPanel() {
        for family in families {
            #expect(size(repos: 20, family: family) == family.panelSize.pointSize)
        }
    }

    @Test
    func fewerRowsMakeAShorterPanelOfTheSameWidth() {
        for family in families {
            let full = family.panelSize.pointSize
            let heights = (1...6).map { size(repos: $0, family: family).height }

            #expect(heights == heights.sorted(), "every row added makes the panel taller")
            #expect(heights.last == full.height)
            #expect(heights.first! < full.height, "a single row does not leave the panel at its full height")
            for rows in 1...6 {
                #expect(size(repos: rows, family: family).width == full.width, "only the height follows the rows")
            }
        }
    }

    @Test
    func theLimitDecidesAsMuchAsTheAccountDoes() {
        for family in families {
            #expect(size(repos: 20, limit: 3, family: family) == size(repos: 3, family: family))
        }
    }

    @Test
    func withNothingToListThePanelTakesItsFullSize() {
        for family in families {
            let full = family.panelSize.pointSize
            #expect(RepoWidgetView.panelSize(for: .unconfigured, selection: RepoSelection(), family: family) == full)
            #expect(RepoWidgetView.panelSize(for: .failed(Failure(reason: .notFound)), selection: RepoSelection(), family: family) == full)
            #expect(size(repos: 0, family: family) == full)
        }
    }
}
