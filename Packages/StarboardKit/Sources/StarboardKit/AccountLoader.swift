import Foundation

/// What the widget should draw for one GitHub account.
public enum AccountState: Equatable, Sendable {
    /// No username has been entered yet.
    case unconfigured
    /// Repositories to show. `isStale` means GitHub could not be reached and the last snapshot is reused.
    case ready(AccountSnapshot, isStale: Bool)
    /// Nothing could be shown.
    case failed(Failure)
}

/// Why nothing could be shown.
public struct Failure: Equatable, Sendable {
    public enum Reason: Equatable, Sendable {
        case invalidUsername
        case notFound
        case rateLimited
        case offline
        case badResponse
    }

    public let reason: Reason
    /// When asking GitHub again becomes worthwhile. Only rate limits know this.
    public let retryAt: Date?

    public init(reason: Reason, retryAt: Date? = nil) {
        self.reason = reason
        self.retryAt = retryAt
    }

    init(_ error: GitHubError) {
        switch error {
        case .invalidUsername: self.init(reason: .invalidUsername)
        case .notFound: self.init(reason: .notFound)
        case .rateLimited(let reset): self.init(reason: .rateLimited, retryAt: reset)
        case .offline: self.init(reason: .offline)
        case .badResponse: self.init(reason: .badResponse)
        }
    }

    /// Failures that say nothing about the account and may clear up on their own.
    var isTransient: Bool {
        reason == .offline || reason == .rateLimited || reason == .badResponse
    }
}

/// Fetches an account's repositories, reusing the last snapshot when GitHub cannot be reached.
public struct AccountLoader: Sendable {
    private let client: GitHubClient
    private let store: any SnapshotStore
    private let now: @Sendable () -> Date

    public init(
        client: GitHubClient = .production,
        store: any SnapshotStore = UserDefaultsSnapshotStore(),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.client = client
        self.store = store
        self.now = now
    }

    public func state(username raw: String) async -> AccountState {
        guard !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return .unconfigured }

        do {
            let repos = try await client.publicRepos(username: raw)
            let username = try GitHubClient.username(from: raw)
            var snapshot = AccountSnapshot(username: username, repos: repos, fetchedAt: now())
            // A profile picture rarely changes, so it is only downloaded when no snapshot carries one yet.
            snapshot.avatarPNG = store.snapshot(forUsername: username)?.avatarPNG
            if snapshot.avatarPNG == nil {
                snapshot.avatarPNG = await client.avatar(username: username)
            }
            // Read again here, with no waiting before the save: something seen while the picture was on
            // its way must not come back as news.
            snapshot.seen = AccountSnapshot.carrying(store.snapshot(forUsername: username)?.seen ?? [:], into: repos)
            store.save(snapshot)
            return .ready(snapshot, isStale: false)
        } catch {
            let failure = Failure(error as? GitHubError ?? .badResponse)
            // A missing account is a fact worth showing; a dropped connection is not.
            if failure.isTransient,
               let username = try? GitHubClient.username(from: raw),
               let cached = store.snapshot(forUsername: username) {
                return .ready(cached, isStale: true)
            }
            return .failed(failure)
        }
    }

    /// Records that the user has seen a repository. Only the saved record changes: its counts stay as
    /// the last fetch left them.
    public func acknowledge(_ repo: Repo, username: String) {
        guard var snapshot = store.snapshot(forUsername: username) else { return }
        snapshot.acknowledge(repo)
        store.save(snapshot)
    }

    /// What the user has seen of an account, for a panel that keeps the account without having saved it.
    public func seenCounts(username: String) -> [String: SeenCounts]? {
        store.snapshot(forUsername: username)?.seen
    }
}
