import Foundation
import Testing
@testable import StarboardKit

private final class ThreadSafeMemoryStore: SnapshotStore, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: AccountSnapshot] = [:]

    func snapshot(forUsername username: String) -> AccountSnapshot? {
        lock.lock(); defer { lock.unlock() }
        return storage[username]
    }

    func save(_ snapshot: AccountSnapshot) {
        lock.lock(); defer { lock.unlock() }
        storage[snapshot.username] = snapshot
    }
}

private final class CountingProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (Int, [String: String], Data))?
    private static let lock = NSLock()
    nonisolated(unsafe) private static var _requests: [URLRequest] = []
    static var requests: [URLRequest] {
        get { lock.lock(); defer { lock.unlock() }; return _requests }
        set { lock.lock(); defer { lock.unlock() }; _requests = newValue }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lock.lock(); Self._requests.append(request); Self.lock.unlock()
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        do {
            let (status, headers, data) = try handler(request)
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: headers)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

private func makeIsolatedClient() -> GitHubClient {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [CountingProtocol.self]
    return GitHubClient(session: URLSession(configuration: config))
}

@Suite(.serialized)
struct StarboardEnhancementsTests {
    @Test
    func sortOrderForkFilterAndHiddenRepos() {
        let repos = [
            Repo(name: "beta", stars: 10, forks: 2, isFork: false, url: URL(string: "https://github.com/a/beta")!),
            Repo(name: "alpha", stars: 5, forks: 8, isFork: false, url: URL(string: "https://github.com/a/alpha")!),
            Repo(name: "forked", stars: 50, forks: 20, isFork: true, url: URL(string: "https://github.com/a/forked")!),
        ]

        #expect(RepoSelection(includeForks: false).ranked(repos).map(\.name) == ["beta", "alpha"])
        #expect(RepoSelection(includeForks: false, sortOrder: .forks).ranked(repos).map(\.name) == ["alpha", "beta"])
        #expect(RepoSelection(sortOrder: .name).ranked(repos).map(\.name) == ["alpha", "beta", "forked"])
        #expect(RepoSelection(hiddenRepos: ["forked"]).ranked(repos).map(\.name) == ["beta", "alpha"])
    }

    @Test
    func starDeltasAreComputedAgainstPreviousSnapshot() {
        let previous = AccountSnapshot(
            username: "ada",
            repos: [
                Repo(name: "one", stars: 10, forks: 1, isFork: false, url: URL(string: "https://github.com/ada/one")!),
                Repo(name: "two", stars: 5, forks: 0, isFork: false, url: URL(string: "https://github.com/ada/two")!),
            ],
            fetchedAt: Date(timeIntervalSince1970: 1_000)
        )
        let current = [
            Repo(name: "one", stars: 13, forks: 1, isFork: false, url: URL(string: "https://github.com/ada/one")!),
            Repo(name: "two", stars: 5, forks: 0, isFork: false, url: URL(string: "https://github.com/ada/two")!),
            Repo(name: "three", stars: 2, forks: 0, isFork: false, url: URL(string: "https://github.com/ada/three")!),
        ]
        let deltas = AccountSnapshot.computeStarDeltas(previous: previous, current: current)
        #expect(deltas == ["one": 3])
    }

    @Test
    func concurrentLoadsForSameUserAreCoalesced() async {
        CountingProtocol.requests = []
        let body = Data(#"[{"name":"starboard","stargazers_count":7,"forks_count":2,"fork":false,"html_url":"https://github.com/ada/starboard"}]"#.utf8)
        CountingProtocol.handler = { req in
            if req.url?.host == "github.com" { return (404, [:], Data()) }
            Thread.sleep(forTimeInterval: 0.08)
            return (200, [:], body)
        }

        let loader = AccountLoader(client: makeIsolatedClient(), store: ThreadSafeMemoryStore())
        async let first = loader.state(username: "ada")
        async let second = loader.state(username: "@ADA")
        let (s1, s2) = await (first, second)

        #expect(s1 == s2)
        let apiCalls = CountingProtocol.requests.filter { $0.url?.host != "github.com" }
        #expect(apiCalls.count == 1)
    }

    @Test
    func rateLimitBackoffSkipsRequestsUntilReset() async {
        CountingProtocol.requests = []
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        let reset = base.addingTimeInterval(300)
        CountingProtocol.handler = { _ in
            (403, ["X-RateLimit-Remaining": "0", "X-RateLimit-Reset": "\(Int(reset.timeIntervalSince1970))"], Data())
        }

        let clock = LockedClock(base)
        let loader = AccountLoader(client: makeIsolatedClient(), store: ThreadSafeMemoryStore(), now: { clock.now })

        let first = await loader.state(username: "ada")
        #expect(first == .failed(Failure(reason: .rateLimited, retryAt: reset)))
        #expect(CountingProtocol.requests.count == 1)

        // Still before reset: should NOT hit the network again.
        clock.now = base.addingTimeInterval(60)
        let second = await loader.state(username: "ada")
        #expect(second == .failed(Failure(reason: .rateLimited, retryAt: reset)))
        #expect(CountingProtocol.requests.count == 1)

        // After reset: should try again.
        clock.now = reset.addingTimeInterval(1)
        CountingProtocol.handler = { req in
            if req.url?.host == "github.com" { return (404, [:], Data()) }
            return (200, [:], Data("[]".utf8))
        }
        let third = await loader.state(username: "ada")
        if case .ready = third {} else { Issue.record("Expected ready after reset, got \(third)") }
        #expect(CountingProtocol.requests.filter { $0.url?.host != "github.com" }.count == 2)
    }

    @Test
    func avatarRefreshesAfterTTLExpires() async {
        CountingProtocol.requests = []
        let png1 = Data([1, 2, 3])
        let png2 = Data([4, 5, 6])
        let currentPNG = LockedData(png1)
        CountingProtocol.handler = { req in
            if req.url?.host == "github.com" { return (200, [:], currentPNG.data) }
            return (200, [:], Data("[]".utf8))
        }

        let base = Date(timeIntervalSince1970: 1_800_000_000)
        let clock = LockedClock(base)
        let loader = AccountLoader(
            client: makeIsolatedClient(),
            store: ThreadSafeMemoryStore(),
            now: { clock.now },
            avatarTTL: 60
        )

        let first = await loader.state(username: "ada")
        if case .ready(let snap, _) = first {
            #expect(snap.avatarPNG == png1)
        }

        // Within TTL: avatar should not be re-downloaded.
        CountingProtocol.requests = []
        clock.now = base.addingTimeInterval(30)
        _ = await loader.state(username: "ada")
        #expect(!CountingProtocol.requests.contains { $0.url?.host == "github.com" })

        // Past TTL: avatar should refresh.
        currentPNG.data = png2
        clock.now = base.addingTimeInterval(90)
        let refreshed = await loader.state(username: "ada")
        if case .ready(let snap, _) = refreshed {
            #expect(snap.avatarPNG == png2)
        }
    }

    @Test
    func panelSettingsPersistsNewFieldsAndVersionsCompare() throws {
        let defaults = UserDefaults(suiteName: "social.selin.starboard.tests.\(UUID())")!
        let store = PanelStore(defaults: defaults)
        let panel = PanelSettings(
            username: "nurihtyr",
            limit: 5,
            size: .medium,
            includeForks: false,
            sortOrder: .forks,
            hiddenRepos: ["old-repo"],
            isLocked: true
        )
        store.save([panel])
        #expect(store.load() == [panel])

        #expect(StarboardVersion("1.0") == StarboardVersion(major: 1, minor: 0, patch: 0))
        #expect(StarboardVersion("v1.2.0")! > StarboardVersion("1.0.9")!)
        let checker = UpdateChecker()
        let json = #"{"tag_name":"v1.1.0","html_url":"https://github.com/nurihtyr/starboard/releases/tag/v1.1.0","draft":false,"prerelease":false}"#
        let parsed = checker.parseLatestRelease(data: Data(json.utf8))
        #expect(parsed?.tagName == "v1.1.0")
    }
}

private final class LockedClock: @unchecked Sendable {
    private let lock = NSLock()
    private var _now: Date
    init(_ now: Date) { _now = now }
    var now: Date {
        get { lock.lock(); defer { lock.unlock() }; return _now }
        set { lock.lock(); defer { lock.unlock() }; _now = newValue }
    }
}

private final class LockedData: @unchecked Sendable {
    private let lock = NSLock()
    private var _data: Data
    init(_ data: Data) { _data = data }
    var data: Data {
        get { lock.lock(); defer { lock.unlock() }; return _data }
        set { lock.lock(); defer { lock.unlock() }; _data = newValue }
    }
}
