import Foundation

/// The counts a repository had when the user last saw it. What it has gained since is news.
public struct SeenCounts: Codable, Equatable, Sendable {
    public var stars: Int
    public var forks: Int

    public init(stars: Int, forks: Int) {
        self.stars = stars
        self.forks = forks
    }
}

/// One successful fetch of an account's repositories.
public struct AccountSnapshot: Codable, Equatable, Sendable {
    public let username: String
    public let repos: [Repo]
    public let fetchedAt: Date
    /// The account's profile picture as PNG data, once one has been downloaded.
    public var avatarPNG: Data?
    /// What each repository counted the last time the user saw it, by repository name.
    public var seen: [String: SeenCounts]

    public init(
        username: String,
        repos: [Repo],
        fetchedAt: Date,
        avatarPNG: Data? = nil,
        seen: [String: SeenCounts]? = nil
    ) {
        self.username = username
        self.repos = repos
        self.fetchedAt = fetchedAt
        self.avatarPNG = avatarPNG
        // A snapshot built in memory has nothing older to be compared with, so all it shows is seen.
        self.seen = seen ?? Self.carrying([:], into: repos)
    }

    private enum CodingKeys: String, CodingKey {
        case username, repos, fetchedAt, avatarPNG, seen
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        username = try container.decode(String.self, forKey: .username)
        repos = try container.decode([Repo].self, forKey: .repos)
        fetchedAt = try container.decode(Date.self, forKey: .fetchedAt)
        avatarPNG = try container.decodeIfPresent(Data.self, forKey: .avatarPNG)
        // A record saved before counts were kept has none, and its counts may be long out of date, so
        // they are no baseline: nothing in it is news, and the next fetch starts the record afresh.
        seen = try container.decodeIfPresent([String: SeenCounts].self, forKey: .seen) ?? [:]
    }

    /// What a repository has gained since the user saw it last. A repository with nothing recorded was
    /// never seen with other counts, so none of it is news. Nor is a count that went down.
    public func unseen(for repo: Repo) -> SeenCounts {
        let seen = seen[repo.name] ?? SeenCounts(stars: repo.stars, forks: repo.forks)
        return SeenCounts(stars: max(0, repo.stars - seen.stars), forks: max(0, repo.forks - seen.forks))
    }

    /// Records that the user has seen a repository as this snapshot shows it.
    public mutating func acknowledge(_ repo: Repo) {
        seen[repo.name] = SeenCounts(stars: repo.stars, forks: repo.forks)
    }

    /// The seen counts for a new list of repositories. One that is new to the list starts from what it
    /// has now, which is nothing new; one that has left the list is forgotten.
    public static func carrying(_ seen: [String: SeenCounts], into repos: [Repo]) -> [String: SeenCounts] {
        var carried: [String: SeenCounts] = [:]
        for repo in repos {
            carried[repo.name] = seen[repo.name] ?? SeenCounts(stars: repo.stars, forks: repo.forks)
        }
        return carried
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
