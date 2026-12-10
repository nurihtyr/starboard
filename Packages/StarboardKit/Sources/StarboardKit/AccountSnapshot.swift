import Foundation

/// One successful fetch of an account's repositories.
public struct AccountSnapshot: Codable, Equatable, Sendable {
    public let username: String
    public let repos: [Repo]
    public let fetchedAt: Date
    /// The account's profile picture as PNG data, once one has been downloaded.
    public var avatarPNG: Data?

    public init(username: String, repos: [Repo], fetchedAt: Date, avatarPNG: Data? = nil) {
        self.username = username
        self.repos = repos
        self.fetchedAt = fetchedAt
        self.avatarPNG = avatarPNG
    }
}

/// Keeps the last successful snapshot per account.
public protocol SnapshotStore: Sendable {
    func snapshot(forUsername username: String) -> AccountSnapshot?
    func save(_ snapshot: AccountSnapshot)
}

/// A SnapshotStore backed by UserDefaults, so it lasts from one widget reload to the next.
public final class UserDefaultsSnapshotStore: SnapshotStore, @unchecked Sendable {
    private let defaults: UserDefaults
    private let prefix: String

    public init(defaults: UserDefaults = .standard, prefix: String = "snapshot.") {
        self.defaults = defaults
        self.prefix = prefix
    }

    public func snapshot(forUsername username: String) -> AccountSnapshot? {
        guard let data = defaults.data(forKey: prefix + username) else { return nil }
        return try? JSONDecoder().decode(AccountSnapshot.self, from: data)
    }

    public func save(_ snapshot: AccountSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: prefix + snapshot.username)
    }
}
