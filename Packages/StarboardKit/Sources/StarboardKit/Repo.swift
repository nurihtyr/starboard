import Foundation

/// One public GitHub repository with the counters Starboard shows.
public struct Repo: Identifiable, Hashable, Codable, Sendable {
    public let name: String
    public let stars: Int
    public let forks: Int
    public let isFork: Bool
    public let url: URL

    public var id: String { name }

    public init(name: String, stars: Int, forks: Int, isFork: Bool, url: URL) {
        self.name = name
        self.stars = stars
        self.forks = forks
        self.isFork = isFork
        self.url = url
    }
}

/// The part of GitHub's repository JSON that Starboard reads.
struct RepoResponse: Decodable {
    let name: String
    let stars: Int
    let forks: Int
    let isFork: Bool
    let htmlURL: String

    enum CodingKeys: String, CodingKey {
        case name
        case stars = "stargazers_count"
        case forks = "forks_count"
        case isFork = "fork"
        case htmlURL = "html_url"
    }

    var repo: Repo {
        Repo(
            name: name,
            stars: stars,
            forks: forks,
            isFork: isFork,
            url: URL(string: htmlURL) ?? URL(string: "https://github.com")!
        )
    }
}
