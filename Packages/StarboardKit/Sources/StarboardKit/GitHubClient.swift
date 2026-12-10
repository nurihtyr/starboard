import Foundation

/// Why a repository list could not be fetched.
public enum GitHubError: Error, Equatable, Sendable {
    case invalidUsername
    case notFound
    case rateLimited(reset: Date)
    case offline
    case badResponse
}

/// Reads public repository counters from GitHub's REST API.
/// Everything it touches is public, so no account, token or login is involved.
public struct GitHubClient: Sendable {
    public static let production = GitHubClient()

    private let session: URLSession
    private let baseURL: URL
    private let pageSize: Int
    private let maxPages: Int

    public init(
        session: URLSession = .shared,
        baseURL: URL = URL(string: "https://api.github.com")!,
        pageSize: Int = 100,
        maxPages: Int = 5
    ) {
        self.session = session
        self.baseURL = baseURL
        self.pageSize = pageSize
        self.maxPages = maxPages
    }

    /// Every public repository the account owns, most recently pushed first.
    public func publicRepos(username raw: String) async throws -> [Repo] {
        let username = try Self.username(from: raw)
        var repos: [Repo] = []

        for page in 1...maxPages {
            let request = Self.request(baseURL: baseURL, username: username, page: page, pageSize: pageSize)
            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await session.data(for: request)
            } catch {
                throw GitHubError.offline
            }
            try Self.verify(response)

            let batch: [RepoResponse]
            do {
                batch = try JSONDecoder().decode([RepoResponse].self, from: data)
            } catch {
                throw GitHubError.badResponse
            }
            repos += batch.map(\.repo)

            // A short page means GitHub has nothing more to send.
            if batch.count < pageSize { break }
        }

        return repos
    }

    /// Accepts "name", "@name" or a github.com URL and returns the canonical lowercase username.
    public static func username(from raw: String) throws -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { throw GitHubError.invalidUsername }

        if let marker = text.range(of: "github.com/", options: .caseInsensitive) {
            text = String(text[marker.upperBound...])
        }
        if text.hasPrefix("@") { text.removeFirst() }
        if let stop = text.firstIndex(where: { $0 == "/" || $0 == "?" || $0 == "#" }) {
            text = String(text[..<stop])
        }

        let username = text.lowercased()
        let isWellFormed = username.count <= 39
            && !username.hasPrefix("-")
            && !username.hasSuffix("-")
            && username.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        guard !username.isEmpty, isWellFormed else { throw GitHubError.invalidUsername }
        return username
    }

    /// The account's profile picture as PNG data, or nil when it cannot be downloaded.
    /// github.com serves it as a plain file, outside the rate-limited API.
    public func avatar(username raw: String, size: Int = 96) async -> Data? {
        guard let username = try? Self.username(from: raw),
              var components = URLComponents(string: "https://github.com/\(username).png") else { return nil }
        components.queryItems = [.init(name: "size", value: String(size))]

        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 20
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              !data.isEmpty else { return nil }
        return data
    }

    private static func request(baseURL: URL, username: String, page: Int, pageSize: Int) -> URLRequest {
        var components = URLComponents(
            url: baseURL.appendingPathComponent("users/\(username)/repos"),
            resolvingAgainstBaseURL: false
        )!
        components.queryItems = [
            .init(name: "per_page", value: String(pageSize)),
            .init(name: "page", value: String(page)),
            .init(name: "sort", value: "pushed"),
            .init(name: "type", value: "owner"),
        ]

        var request = URLRequest(url: components.url!)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Starboard", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 20
        return request
    }

    private static func verify(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw GitHubError.badResponse }

        func header(_ name: String) -> Double? {
            http.value(forHTTPHeaderField: name).flatMap { Double($0) }
        }

        switch http.statusCode {
        case 200:
            return
        case 404:
            throw GitHubError.notFound
        case 403 where header("X-RateLimit-Remaining") == 0:
            // The reset header is always sent, so only trust it once the allowance is really used up.
            if let reset = header("X-RateLimit-Reset") {
                throw GitHubError.rateLimited(reset: Date(timeIntervalSince1970: reset))
            }
            throw GitHubError.badResponse
        case 429:
            // A secondary (abuse) limit; GitHub says how long to back off.
            throw GitHubError.rateLimited(reset: Date(timeIntervalSinceNow: header("Retry-After") ?? 60))
        default:
            throw GitHubError.badResponse
        }
    }
}
