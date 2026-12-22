import Foundation

/// One successful fetch of an account's repositories.
public struct AccountSnapshot: Codable, Equatable, Sendable {
    public let username: String
    public let repos: [Repo]
    public let fetchedAt: Date
    /// The account's profile picture as PNG data, once one has been downloaded.
    public var avatarPNG: Data?
    /// When the profile picture was last downloaded, so it refreshes periodically.
    public var avatarFetchedAt: Date?
    /// Positive or negative star changes per repository compared to the previous snapshot.
    public var starDeltas: [String: Int]

    public init(
        username: String,
        repos: [Repo],
        fetchedAt: Date,
        avatarPNG: Data? = nil,
        avatarFetchedAt: Date? = nil,
        starDeltas: [String: Int] = [:]
    ) {
        self.username = username
        self.repos = repos
        self.fetchedAt = fetchedAt
        self.avatarPNG = avatarPNG
        self.avatarFetchedAt = avatarFetchedAt
        self.starDeltas = starDeltas
    }

    private enum CodingKeys: String, CodingKey {
        case username, repos, fetchedAt, avatarPNG, avatarFetchedAt, starDeltas
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        username = try container.decode(String.self, forKey: .username)
        repos = try container.decode([Repo].self, forKey: .repos)
        fetchedAt = try container.decode(Date.self, forKey: .fetchedAt)
        avatarPNG = try container.decodeIfPresent(Data.self, forKey: .avatarPNG)
        avatarFetchedAt = try container.decodeIfPresent(Date.self, forKey: .avatarFetchedAt)
        starDeltas = try container.decodeIfPresent([String: Int].self, forKey: .starDeltas) ?? [:]
    }

    public var totalStarDelta: Int {
        starDeltas.values.reduce(0, +)
    }

    public var profileURL: URL? {
        URL(string: "https://github.com/\(username)")
    }

    public static func computeStarDeltas(previous: AccountSnapshot?, current: [Repo]) -> [String: Int] {
        guard let previous else { return [:] }
        let prevByName = Dictionary(uniqueKeysWithValues: previous.repos.map { ($0.name, $0.stars) })
        var deltas: [String: Int] = [:]
        for repo in current {
            guard let oldStars = prevByName[repo.name] else { continue }
            let diff = repo.stars - oldStars
            if diff != 0 {
                deltas[repo.name] = diff
            }
        }
        return deltas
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
