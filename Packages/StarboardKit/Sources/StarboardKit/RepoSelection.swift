import Foundation

/// How many of an account's repositories one panel shows.
public struct RepoSelection: Equatable, Sendable {
    /// Six is the most the small size can hold, so a limit is never cut short by a larger size.
    public static let limitRange = 2...6

    public var limit: Int

    /// Six fits every size, so the same repositories show up in all of them.
    public init(limit: Int = 6) {
        self.limit = min(max(limit, Self.limitRange.lowerBound), Self.limitRange.upperBound)
    }

    /// The account's repositories, most-starred first.
    public func ranked(_ repos: [Repo]) -> [Repo] {
        repos.sorted { lhs, rhs in
            if lhs.stars != rhs.stars { return lhs.stars > rhs.stars }
            if lhs.forks != rhs.forks { return lhs.forks > rhs.forks }
            return lhs.name.lowercased() < rhs.name.lowercased()
        }
    }

    /// The ranked list cut down to the requested length.
    public func apply(to repos: [Repo]) -> [Repo] {
        Array(ranked(repos).prefix(limit))
    }
}
