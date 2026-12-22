import Foundation

/// What one glass panel on the desktop shows, and how much room it has.
public struct PanelSettings: Codable, Equatable, Identifiable, Sendable {
    public enum Size: String, Codable, CaseIterable, Sendable {
        case small, medium, large

        /// The sizes macOS gives its desktop widgets, measured from the ones on the desktop.
        public var pointSize: CGSize {
            switch self {
            case .small: CGSize(width: 162, height: 162)
            case .medium: CGSize(width: 342, height: 162)
            case .large: CGSize(width: 342, height: 342)
            }
        }
    }

    public var id: UUID
    public var username: String
    public var limit: Int
    public var size: Size
    public var includeForks: Bool
    public var sortOrder: RepoSortOrder
    public var hiddenRepos: Set<String>
    public var isLocked: Bool

    public init(
        id: UUID = UUID(),
        username: String = "",
        limit: Int = RepoSelection().limit,
        size: Size = .large,
        includeForks: Bool = true,
        sortOrder: RepoSortOrder = .stars,
        hiddenRepos: Set<String> = [],
        isLocked: Bool = false
    ) {
        self.id = id
        self.username = username
        self.limit = RepoSelection(limit: limit).limit
        self.size = size
        self.includeForks = includeForks
        self.sortOrder = sortOrder
        self.hiddenRepos = hiddenRepos
        self.isLocked = isLocked
    }

    private enum CodingKeys: String, CodingKey {
        case id, username, limit, size, includeForks, sortOrder, hiddenRepos, isLocked
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        username = try container.decode(String.self, forKey: .username)
        let rawLimit = try container.decode(Int.self, forKey: .limit)
        limit = RepoSelection(limit: rawLimit).limit
        size = try container.decode(Size.self, forKey: .size)
        // Older versions stored `includeForks: false` before ignoring it; default to true only when absent.
        includeForks = try container.decodeIfPresent(Bool.self, forKey: .includeForks) ?? true
        sortOrder = try container.decodeIfPresent(RepoSortOrder.self, forKey: .sortOrder) ?? .stars
        hiddenRepos = try container.decodeIfPresent(Set<String>.self, forKey: .hiddenRepos) ?? []
        isLocked = try container.decodeIfPresent(Bool.self, forKey: .isLocked) ?? false
    }

    /// How many of the account's repositories the panel lists, and how it orders/filters them.
    public var selection: RepoSelection {
        RepoSelection(
            limit: limit,
            includeForks: includeForks,
            sortOrder: sortOrder,
            hiddenRepos: hiddenRepos
        )
    }
}

/// Keeps the panels from one launch of the app to the next.
public final class PanelStore: @unchecked Sendable {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> [PanelSettings] {
        guard let data = defaults.data(forKey: Self.key) else { return [] }
        return (try? JSONDecoder().decode([PanelSettings].self, from: data)) ?? []
    }

    public func save(_ panels: [PanelSettings]) {
        guard let data = try? JSONEncoder().encode(panels) else { return }
        defaults.set(data, forKey: Self.key)
    }

    private static let key = "panels"
}
