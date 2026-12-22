import Foundation

public struct StarboardVersion: Comparable, Equatable, Sendable {
    public let major: Int
    public let minor: Int
    public let patch: Int

    public init(major: Int, minor: Int, patch: Int = 0) {
        self.major = major
        self.minor = minor
        self.patch = patch
    }

    public init?(_ raw: String) {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("v") || trimmed.hasPrefix("V") {
            trimmed.removeFirst()
        }
        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        guard (2...3).contains(parts.count) else { return nil }
        let nums = parts.compactMap { Int($0) }
        guard nums.count == parts.count, nums.allSatisfy({ $0 >= 0 }) else { return nil }
        major = nums[0]
        minor = nums[1]
        patch = nums.count == 3 ? nums[2] : 0
    }

    public var displayString: String { "\(major).\(minor).\(patch)" }

    public static func < (lhs: StarboardVersion, rhs: StarboardVersion) -> Bool {
        (lhs.major, lhs.minor, lhs.patch) < (rhs.major, rhs.minor, rhs.patch)
    }
}

public struct StarboardRelease: Equatable, Sendable {
    public let version: StarboardVersion
    public let tagName: String
    public let htmlURL: URL

    public init(version: StarboardVersion, tagName: String, htmlURL: URL) {
        self.version = version
        self.tagName = tagName
        self.htmlURL = htmlURL
    }
}

public enum UpdateCheckOutcome: Equatable, Sendable {
    case upToDate
    case updateAvailable(StarboardRelease)
    case noReleaseYet
    case failed(String)
}

public struct UpdateChecker: Sendable {
    private struct Payload: Decodable {
        let tag_name: String
        let html_url: String
        let draft: Bool?
        let prerelease: Bool?
    }

    public init() {}

    public func parseLatestRelease(data: Data) -> StarboardRelease? {
        guard let payload = try? JSONDecoder().decode(Payload.self, from: data),
              payload.draft != true,
              payload.prerelease != true,
              let version = StarboardVersion(payload.tag_name),
              let url = URL(string: payload.html_url),
              url.scheme == "https" else {
            return nil
        }
        return StarboardRelease(version: version, tagName: payload.tag_name, htmlURL: url)
    }

    public func check(
        currentVersion: StarboardVersion,
        owner: String = "nurihtyr",
        repo: String = "starboard"
    ) async -> UpdateCheckOutcome {
        guard let url = URL(string: "https://api.github.com/repos/\(owner)/\(repo)/releases/latest") else {
            return .failed("Invalid URL")
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Starboard/\(currentVersion.displayString)", forHTTPHeaderField: "User-Agent")

        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .failed("Unexpected response")
            }
            if http.statusCode == 404 {
                return .noReleaseYet
            }
            guard (200...299).contains(http.statusCode) else {
                return .failed("HTTP \(http.statusCode)")
            }
            guard let release = parseLatestRelease(data: data) else {
                return .noReleaseYet
            }
            return release.version > currentVersion ? .updateAvailable(release) : .upToDate
        } catch {
            return .failed(error.localizedDescription)
        }
    }
}
