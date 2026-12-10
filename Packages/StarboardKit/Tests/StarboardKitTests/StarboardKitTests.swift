import Foundation
import Testing
@testable import StarboardKit

/// Serves canned GitHub responses without touching the network.
final class StubURLProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (status: Int, headers: [String: String], body: Data))?
    nonisolated(unsafe) static var requests: [URLRequest] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.requests.append(request)
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        do {
            let canned = try handler(request)
            let response = HTTPURLResponse(url: request.url!, statusCode: canned.status, httpVersion: nil, headerFields: canned.headers)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: canned.body)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

private func makeClient() -> GitHubClient {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [StubURLProtocol.self]
    return GitHubClient(session: URLSession(configuration: configuration))
}

/// A repository list in GitHub's JSON shape. Odd entries are forks; stars come from `stars(index)`.
private func canned(_ names: [String], stars: (Int) -> Int = { $0 }) -> String {
    "[" + names.enumerated().map { index, name in
        """
        {"name":"\(name)","stargazers_count":\(stars(index)),"forks_count":\(index),"fork":\(index % 2 == 1),"html_url":"https://github.com/ada/\(name)"}
        """
    }.joined(separator: ",") + "]"
}

/// Answers every API request the same way. Profile pictures come from github.com rather than the API,
/// so they are reported missing unless a test sets up its own handler.
private func reply(_ status: Int, _ headers: [String: String] = [:], _ body: String = "[]") {
    StubURLProtocol.handler = { request in
        if request.url?.host == "github.com" { return (404, [:], Data()) }
        return (status, headers, Data(body.utf8))
    }
}

private func isPictureRequest(_ request: URLRequest) -> Bool {
    request.url?.host == "github.com"
}

private func page(in request: URLRequest) -> String? {
    URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "page" }?.value
}

private func repo(_ name: String, stars: Int, forks: Int = 0, fork: Bool = false) -> Repo {
    Repo(
        name: name,
        stars: stars,
        forks: forks,
        isFork: fork,
        url: URL(string: "https://github.com/ada/\(name)")!
    )
}

/// A repository list in GitHub's JSON shape, from repos with the counts a test chooses.
private func json(_ repos: [Repo]) -> String {
    "[" + repos.map {
        "{\"name\":\"\($0.name)\",\"stargazers_count\":\($0.stars),\"forks_count\":\($0.forks),\"fork\":\($0.isFork),\"html_url\":\"\($0.url.absoluteString)\"}"
    }.joined(separator: ",") + "]"
}

/// Fetches `ada` as a refresh would and returns what was shown, or nil when nothing was.
private func refresh(_ repos: [Repo], loader: AccountLoader) async -> AccountSnapshot? {
    reply(200, [:], json(repos))
    guard case .ready(let snapshot, isStale: false) = await loader.state(username: "ada") else { return nil }
    return snapshot
}

private var nothing: SeenCounts { SeenCounts(stars: 0, forks: 0) }

private final class MemoryStore: SnapshotStore, @unchecked Sendable {
    var snapshots: [String: AccountSnapshot] = [:]

    func snapshot(forUsername username: String) -> AccountSnapshot? { snapshots[username] }

    func save(_ snapshot: AccountSnapshot) { snapshots[snapshot.username] = snapshot }
}

private extension AccountState {
    var snapshot: AccountSnapshot? {
        if case .ready(let snapshot, _) = self { return snapshot }
        return nil
    }
}

@Suite(.serialized)
struct StarboardKitTests {
    @Test
    func usernameAcceptsHandlesAndProfileURLs() throws {
        #expect(try GitHubClient.username(from: "  Ada ") == "ada")
        #expect(try GitHubClient.username(from: "@ada") == "ada")
        #expect(try GitHubClient.username(from: "https://GitHub.com/Ada?tab=repositories") == "ada")
        #expect(try GitHubClient.username(from: "github.com/ada/") == "ada")
    }

    @Test(arguments: ["", "   ", "ada lovelace", "-ada", "ada-", "ada_lovelace", "github.com/"])
    func usernameRejectsAnythingElse(_ raw: String) throws {
        #expect(throws: GitHubError.invalidUsername) {
            try GitHubClient.username(from: raw)
        }
    }

    @Test
    func largeCountsAreShortenedForTheSmallWidget() {
        #expect(CountFormat.short(0, turkish: true) == "0")
        #expect(CountFormat.short(999, turkish: true) == "999")
        #expect(CountFormat.short(1_000, turkish: true) == "1B")
        #expect(CountFormat.short(1_234, turkish: true) == "1,2B")
        #expect(CountFormat.short(12_345, turkish: true) == "12B")
        #expect(CountFormat.short(999_600, turkish: true) == "1M")
        #expect(CountFormat.short(999, turkish: false) == "999")
        #expect(CountFormat.short(1_234, turkish: false) == "1.2K")
        #expect(CountFormat.short(123_456, turkish: false) == "123K")
        #expect(CountFormat.short(1_500_000, turkish: false) == "1.5M")
        #expect(CountFormat.short(12_000_000, turkish: false) == "12M")
    }

    @Test
    func panelsAreKeptFromOneLaunchToTheNext() {
        let defaults = UserDefaults(suiteName: "social.selin.starboard.tests.\(UUID())")!
        let store = PanelStore(defaults: defaults)
        let panels = [
            PanelSettings(username: "grace", size: .medium),
            PanelSettings(username: "ada", limit: 99, size: .small),
        ]

        store.save(panels)

        #expect(store.load() == panels)
        #expect(panels[1].limit == 6, "a limit outside what a panel can hold is brought back in")
        #expect(panels[1].selection == RepoSelection(limit: 6))
    }

    @Test
    func panelsSavedByAnEarlierVersionStillLoad() {
        let defaults = UserDefaults(suiteName: "social.selin.starboard.tests.\(UUID())")!
        // The first version kept whether to list forks, a setting that is gone now.
        let saved = Data(#"[{"id":"6C9A3F0E-2E6B-4E3F-9F4E-2F5F0A3B4C5D","username":"grace","limit":4,"includeForks":false,"size":"medium"}]"#.utf8)
        defaults.set(saved, forKey: "panels")

        let loaded = PanelStore(defaults: defaults).load()

        #expect(loaded.count == 1)
        #expect(loaded.first?.username == "grace")
        #expect(loaded.first?.limit == 4)
        #expect(loaded.first?.size == .medium)
    }

    @Test
    func readsTheFieldsGitHubSends() async throws {
        reply(200, [:], canned(["moonshot", "clipboard"], stars: { $0 * 7 }))
        StubURLProtocol.requests = []

        let repos = try await makeClient().publicRepos(username: "ada")

        #expect(repos == [
            repo("moonshot", stars: 0),
            repo("clipboard", stars: 7, forks: 1, fork: true),
        ])
        #expect(StubURLProtocol.requests.first?.url?.path == "/users/ada/repos")
    }

    @Test
    func anInvalidUsernameNeverReachesTheNetwork() async {
        reply(200)
        StubURLProtocol.requests = []

        await #expect(throws: GitHubError.invalidUsername) {
            try await makeClient().publicRepos(username: "not a name")
        }
        #expect(StubURLProtocol.requests.isEmpty)
    }

    @Test
    func rateLimitCarriesTheResetTime() async {
        reply(403, ["X-RateLimit-Remaining": "0", "X-RateLimit-Reset": "1796830053"])

        await #expect(throws: GitHubError.rateLimited(reset: Date(timeIntervalSince1970: 1_796_830_053))) {
            try await makeClient().publicRepos(username: "ada")
        }
    }

    @Test
    func otherFailuresKeepTheirMeaning() async {
        reply(404)
        await #expect(throws: GitHubError.notFound) {
            try await makeClient().publicRepos(username: "ada")
        }

        reply(403, ["X-RateLimit-Remaining": "42"])
        await #expect(throws: GitHubError.badResponse) {
            try await makeClient().publicRepos(username: "ada")
        }

        reply(200, [:], "<html>not json</html>")
        await #expect(throws: GitHubError.badResponse) {
            try await makeClient().publicRepos(username: "ada")
        }

        StubURLProtocol.handler = nil
        await #expect(throws: GitHubError.offline) {
            try await makeClient().publicRepos(username: "ada")
        }
    }

    @Test
    func followsPaginationUntilAShortPage() async throws {
        let hundred = (0..<100).map { "repo\($0)" }
        StubURLProtocol.handler = { request in
            let body = page(in: request) == "1" ? canned(hundred) : canned(["repo100", "repo101", "repo102"])
            return (200, [:], Data(body.utf8))
        }
        StubURLProtocol.requests = []

        let repos = try await makeClient().publicRepos(username: "ada")

        #expect(repos.count == 103)
        #expect(StubURLProtocol.requests.map { page(in: $0) } == ["1", "2"])
    }

    @Test
    func aFreshFetchIsShownAndKept() async {
        reply(200, [:], canned(["moonshot"], stars: { _ in 8 }))
        let store = MemoryStore()
        let fetchedAt = Date(timeIntervalSince1970: 1_800_000_000)
        let loader = AccountLoader(client: makeClient(), store: store, now: { fetchedAt })

        let state = await loader.state(username: "@ada")

        let snapshot = AccountSnapshot(username: "ada", repos: [repo("moonshot", stars: 8)], fetchedAt: fetchedAt)
        #expect(state == .ready(snapshot, isStale: false))
        #expect(store.snapshot(forUsername: "ada") == snapshot)
    }

    @Test
    func aRecordSavedBeforeCountsWereKeptStillLoads() async throws {
        // The first version kept no seen counts.
        let saved = Data(
            #"{"username":"ada","repos":[{"name":"moonshot","stars":8,"forks":0,"isFork":false,"url":"https://github.com/ada/moonshot"}],"fetchedAt":0}"#.utf8
        )
        let defaults = UserDefaults(suiteName: "social.selin.starboard.tests.\(UUID())")!
        defaults.set(saved, forKey: "snapshot.ada")
        let store = UserDefaultsSnapshotStore(defaults: defaults)
        let loader = AccountLoader(client: makeClient(), store: store)

        let record = try #require(store.snapshot(forUsername: "ada"))
        #expect(record.unseen(for: record.repos[0]) == nothing, "nothing in the old record is news")

        // The first fetch after the update starts the record from what it finds.
        let grown = repo("moonshot", stars: 12)
        let shown = await refresh([grown], loader: loader)
        #expect(shown?.unseen(for: grown) == nothing)
        let later = await refresh([repo("moonshot", stars: 13)], loader: loader)
        #expect(later?.unseen(for: repo("moonshot", stars: 13)) == SeenCounts(stars: 1, forks: 0))
    }

    @Test
    func whatIsGainedSinceTheLastFetchIsNews() async {
        let loader = AccountLoader(client: makeClient(), store: MemoryStore())
        let moonshot = repo("moonshot", stars: 8, forks: 1)

        let first = await refresh([moonshot], loader: loader)
        #expect(first?.unseen(for: moonshot) == nothing, "the first fetch has nothing older to compare with")

        let grown = repo("moonshot", stars: 11, forks: 2)
        let second = await refresh([grown], loader: loader)
        #expect(second?.unseen(for: grown) == SeenCounts(stars: 3, forks: 1))
    }

    @Test
    func countsThatWentDownAreNotNews() async {
        let loader = AccountLoader(client: makeClient(), store: MemoryStore())
        _ = await refresh([repo("moonshot", stars: 8)], loader: loader)

        let lower = repo("moonshot", stars: 5)
        #expect(await refresh([lower], loader: loader)?.unseen(for: lower) == nothing)
        let partly = repo("moonshot", stars: 7)
        let partway = await refresh([partly], loader: loader)
        #expect(partway?.unseen(for: partly) == nothing, "only what climbs past the old counts is news")
        let past = repo("moonshot", stars: 9)
        #expect(await refresh([past], loader: loader)?.unseen(for: past) == SeenCounts(stars: 1, forks: 0))
    }

    @Test
    func aRepositoryIsSeenOnceItIsOpened() async {
        let store = MemoryStore()
        let loader = AccountLoader(client: makeClient(), store: store)
        _ = await refresh([repo("moonshot", stars: 5)], loader: loader)

        let grown = repo("moonshot", stars: 8)
        let shown = await refresh([grown], loader: loader)
        #expect(shown?.unseen(for: grown) == SeenCounts(stars: 3, forks: 0))

        loader.acknowledge(grown, username: "ada")

        #expect(loader.seenCounts(username: "ada") == ["moonshot": SeenCounts(stars: 8, forks: 0)])
        #expect(store.snapshot(forUsername: "ada")?.repos == [grown], "the counts are left as the fetch found them")
        // The next fetch brings the same numbers, and they are not news again.
        let again = await refresh([grown], loader: loader)
        #expect(again?.unseen(for: grown) == nothing)
        let oneMore = repo("moonshot", stars: 9)
        #expect(await refresh([oneMore], loader: loader)?.unseen(for: oneMore) == SeenCounts(stars: 1, forks: 0))
    }

    @Test
    func countsSeenWhileAPictureDownloadsStaySeen() async {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let loader = AccountLoader(client: makeClient(), store: MemoryStore())
        _ = await refresh([repo("moonshot", stars: 5), repo("clipboard", stars: 2)], loader: loader)
        let moonshot = repo("moonshot", stars: 8)
        let clipboard = repo("clipboard", stars: 5)
        // The user opens moonshot while the next fetch is waiting for the profile picture.
        StubURLProtocol.handler = { request in
            if isPictureRequest(request) {
                loader.acknowledge(moonshot, username: "ada")
                return (200, [:], png)
            }
            return (200, [:], Data(json([moonshot, clipboard]).utf8))
        }

        let state = await loader.state(username: "ada")

        #expect(state.snapshot?.unseen(for: moonshot) == nothing, "what was seen on the way is not news")
        #expect(state.snapshot?.unseen(for: clipboard) == SeenCounts(stars: 3, forks: 0), "and what was not seen still is")
    }

    @Test
    func aNewRepositoryStartsSeenAndOneThatIsGoneIsForgotten() async {
        let loader = AccountLoader(client: makeClient(), store: MemoryStore())
        _ = await refresh([repo("moonshot", stars: 5)], loader: loader)
        loader.acknowledge(repo("moonshot", stars: 5), username: "ada")

        let clipboard = repo("clipboard", stars: 2)
        let both = await refresh([repo("moonshot", stars: 5), clipboard], loader: loader)
        #expect(both?.unseen(for: clipboard) == nothing, "a repository new to the list is not news")

        let alone = await refresh([repo("clipboard", stars: 3)], loader: loader)
        #expect(alone?.unseen(for: repo("clipboard", stars: 3)) == SeenCounts(stars: 1, forks: 0))
        #expect(alone?.seen == ["clipboard": SeenCounts(stars: 2, forks: 0)], "what was seen is kept, and what left the list is forgotten")
    }

    @Test
    func seenCountsLastFromOneLaunchToTheNext() throws {
        let defaults = UserDefaults(suiteName: "social.selin.starboard.tests.\(UUID())")!
        var snapshot = AccountSnapshot(username: "ada", repos: [repo("moonshot", stars: 8)], fetchedAt: .now)
        snapshot.acknowledge(repo("moonshot", stars: 6))
        UserDefaultsSnapshotStore(defaults: defaults).save(snapshot)

        let loaded = try #require(UserDefaultsSnapshotStore(defaults: defaults).snapshot(forUsername: "ada"))

        #expect(loaded == snapshot)
        #expect(loaded.unseen(for: loaded.repos[0]) == SeenCounts(stars: 2, forks: 0))
    }

    @Test
    func theProfilePictureIsDownloadedOnceAndKept() async {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        StubURLProtocol.handler = { request in
            isPictureRequest(request) ? (200, [:], png) : (200, [:], Data(canned(["moonshot"]).utf8))
        }
        let loader = AccountLoader(client: makeClient(), store: MemoryStore(), now: { Date(timeIntervalSince1970: 1_800_000_000) })

        let first = await loader.state(username: "ada")
        StubURLProtocol.requests = []
        let second = await loader.state(username: "ada")

        #expect(first.snapshot?.avatarPNG == png)
        #expect(second.snapshot?.avatarPNG == png)
        #expect(!StubURLProtocol.requests.contains(where: isPictureRequest), "a kept picture is not downloaded again")
    }

    @Test
    func aMissingProfilePictureIsNotAnError() async {
        reply(200, [:], canned(["moonshot"]))

        let state = await AccountLoader(client: makeClient(), store: MemoryStore()).state(username: "ada")

        #expect(state.snapshot?.avatarPNG == nil)
    }

    @Test
    func aDroppedConnectionFallsBackToTheLastSnapshot() async {
        let cached = AccountSnapshot(
            username: "ada",
            repos: [repo("moonshot", stars: 8)],
            fetchedAt: Date(timeIntervalSince1970: 0)
        )
        let store = MemoryStore()
        store.save(cached)
        StubURLProtocol.handler = nil

        let state = await AccountLoader(client: makeClient(), store: store).state(username: "ada")

        #expect(state == .ready(cached, isStale: true))
    }

    @Test
    func aMissingAccountIsReportedInsteadOfShownStale() async {
        let store = MemoryStore()
        store.save(AccountSnapshot(username: "ada", repos: [], fetchedAt: .now))
        reply(404)

        let state = await AccountLoader(client: makeClient(), store: store).state(username: "ada")

        #expect(state == .failed(Failure(reason: .notFound)))
    }

    @Test
    func aRateLimitSaysWhenToTryAgain() async {
        reply(403, ["X-RateLimit-Remaining": "0", "X-RateLimit-Reset": "1796830053"])

        let state = await AccountLoader(client: makeClient(), store: MemoryStore()).state(username: "ada")

        #expect(state == .failed(Failure(reason: .rateLimited, retryAt: Date(timeIntervalSince1970: 1_796_830_053))))
    }

    @Test
    func noUsernameMeansUnconfigured() async {
        let state = await AccountLoader(client: makeClient(), store: MemoryStore()).state(username: "  ")

        #expect(state == .unconfigured)
    }

    @Test
    func mostStarsFirstAndForksRankedWithTheRest() {
        let repos = [
            repo("b", stars: 1),
            repo("fork", stars: 99, fork: true),
            repo("c", stars: 5),
            repo("a", stars: 5),
            repo("d", stars: 0),
        ]

        #expect(RepoSelection().ranked(repos).map(\.name) == ["fork", "a", "c", "b", "d"])
        #expect(RepoSelection(limit: 2).apply(to: repos).map(\.name) == ["fork", "a"])
        #expect(RepoSelection(limit: 99).limit == RepoSelection.limitRange.upperBound)
    }
}
