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

/// Coordinates concurrent fetches and rate-limit backoff per normalized username.
private actor AccountFetchCoordinator {
    private var inFlight: [String: Task<AccountState, Never>] = [:]
    private var rateLimitReset: Date?

    func currentRateLimitReset(now: Date) -> Date? {
        guard let reset = rateLimitReset else { return nil }
        if now >= reset {
            rateLimitReset = nil
            return nil
        }
        return reset
    }

    func recordRateLimit(until reset: Date) {
        rateLimitReset = reset
    }

    func clearRateLimit() {
        rateLimitReset = nil
    }

    func run(username: String, operation: @escaping @Sendable () async -> AccountState) async -> AccountState {
        if let existing = inFlight[username] {
            return await existing.value
        }
        let task = Task { await operation() }
        inFlight[username] = task
        let result = await task.value
        inFlight.removeValue(forKey: username)
        return result
    }
}

/// Fetches an account's repositories, coalescing duplicate requests, respecting rate-limit
/// backoff, refreshing avatars periodically, and reusing the last snapshot offline.
public struct AccountLoader: Sendable {
    public static let defaultAvatarTTL: TimeInterval = 24 * 60 * 60

    private let client: GitHubClient
    private let store: any SnapshotStore
    private let now: @Sendable () -> Date
    private let avatarTTL: TimeInterval
    private let coordinator = AccountFetchCoordinator()

    public init(
        client: GitHubClient = .production,
        store: any SnapshotStore = UserDefaultsSnapshotStore(),
        now: @escaping @Sendable () -> Date = { Date() },
        avatarTTL: TimeInterval = defaultAvatarTTL
    ) {
        self.client = client
        self.store = store
        self.now = now
        self.avatarTTL = avatarTTL
    }

    public func state(username raw: String) async -> AccountState {
        guard !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return .unconfigured }
        guard let normalized = try? GitHubClient.username(from: raw) else {
            return .failed(Failure(reason: .invalidUsername))
        }

        let currentTime = now()
        if let reset = await coordinator.currentRateLimitReset(now: currentTime) {
            if let cached = store.snapshot(forUsername: normalized) {
                return .ready(cached, isStale: true)
            }
            return .failed(Failure(reason: .rateLimited, retryAt: reset))
        }

        return await coordinator.run(username: normalized) {
            await self.performFetch(raw: raw, username: normalized)
        }
    }

    private func performFetch(raw: String, username: String) async -> AccountState {
        do {
            let repos = try await client.publicRepos(username: raw)
            await coordinator.clearRateLimit()
            let fetchedAt = now()
            let previous = store.snapshot(forUsername: username)
            let deltas = AccountSnapshot.computeStarDeltas(previous: previous, current: repos)
            var snapshot = AccountSnapshot(
                username: username,
                repos: repos,
                fetchedAt: fetchedAt,
                starDeltas: deltas
            )

            // Keep existing avatar until its TTL expires so profile changes eventually appear
            // without re-downloading on every 15-minute poll.
            let avatarAge = previous?.avatarFetchedAt.map { fetchedAt.timeIntervalSince($0) }
            let avatarIsFresh = previous?.avatarPNG != nil
                && (avatarAge == nil || (avatarAge ?? 0) < avatarTTL)
            if avatarIsFresh {
                snapshot.avatarPNG = previous?.avatarPNG
                snapshot.avatarFetchedAt = previous?.avatarFetchedAt
            } else if let downloaded = await client.avatar(username: username) {
                snapshot.avatarPNG = downloaded
                snapshot.avatarFetchedAt = fetchedAt
            } else {
                snapshot.avatarPNG = previous?.avatarPNG
                snapshot.avatarFetchedAt = previous?.avatarFetchedAt
            }

            store.save(snapshot)
            return .ready(snapshot, isStale: false)
        } catch {
            let failure = Failure(error as? GitHubError ?? .badResponse)
            if failure.reason == .rateLimited, let reset = failure.retryAt {
                await coordinator.recordRateLimit(until: reset)
            }
            // A missing account is a fact worth showing; a dropped connection is not.
            if failure.isTransient, let cached = store.snapshot(forUsername: username) {
                return .ready(cached, isStale: true)
            }
            return .failed(failure)
        }
    }
}
