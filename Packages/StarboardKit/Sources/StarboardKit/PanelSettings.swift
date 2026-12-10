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

    public init(
        id: UUID = UUID(),
        username: String = "",
        limit: Int = RepoSelection().limit,
        size: Size = .large
    ) {
        self.id = id
        self.username = username
        self.limit = RepoSelection(limit: limit).limit
        self.size = size
    }

    /// How many of the account's repositories the panel lists.
    public var selection: RepoSelection {
        RepoSelection(limit: limit)
    }
}

/// Keeps the panels from one launch of the app to the next.
public final class PanelStore: @unchecked Sendable {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> [PanelSettings] {
        // A setting an earlier version kept, such as whether to list forks, is simply ignored.
        guard let data = defaults.data(forKey: Self.key) else { return [] }
        return (try? JSONDecoder().decode([PanelSettings].self, from: data)) ?? []
    }

    public func save(_ panels: [PanelSettings]) {
        guard let data = try? JSONEncoder().encode(panels) else { return }
        defaults.set(data, forKey: Self.key)
    }

    private static let key = "panels"
}
