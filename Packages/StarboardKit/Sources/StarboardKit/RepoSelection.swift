import Foundation

/// How a panel orders an account's repositories.
public enum RepoSortOrder: String, Codable, CaseIterable, Sendable {
    case stars
    case forks
    case name
}

/// How many of an account's repositories one panel shows, and how it filters and orders them.
public struct RepoSelection: Equatable, Sendable {
    /// Six is the most the small size can hold, so a limit is never cut short by a larger size.
    public static let limitRange = 2...6

    public var limit: Int
    public var includeForks: Bool
    public var sortOrder: RepoSortOrder
    public var hiddenRepos: Set<String>

    /// Six fits every size, so the same repositories show up in all of them.
    public init(
        limit: Int = 6,
        includeForks: Bool = true,
        sortOrder: RepoSortOrder = .stars,
        hiddenRepos: Set<String> = []
    ) {
        self.limit = min(max(limit, Self.limitRange.lowerBound), Self.limitRange.upperBound)
        self.includeForks = includeForks
        self.sortOrder = sortOrder
        self.hiddenRepos = hiddenRepos
    }

    /// The account's visible repositories, sorted according to `sortOrder`.
    public func ranked(_ repos: [Repo]) -> [Repo] {
        let filtered = repos.filter { repo in
            if !includeForks && repo.isFork { return false }
            if hiddenRepos.contains(repo.name) { return false }
            return true
        }
        return filtered.sorted { lhs, rhs in
            switch sortOrder {
            case .stars:
                if lhs.stars != rhs.stars { return lhs.stars > rhs.stars }
                if lhs.forks != rhs.forks { return lhs.forks > rhs.forks }
                return lhs.name.lowercased() < rhs.name.lowercased()
            case .forks:
                if lhs.forks != rhs.forks { return lhs.forks > rhs.forks }
                if lhs.stars != rhs.stars { return lhs.stars > rhs.stars }
                return lhs.name.lowercased() < rhs.name.lowercased()
            case .name:
                return lhs.name.lowercased() < rhs.name.lowercased()
            }
        }
    }

    /// The ranked list cut down to the requested length.
    public func apply(to repos: [Repo]) -> [Repo] {
        Array(ranked(repos).prefix(limit))
    }
}
