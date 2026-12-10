import StarboardKit
import WidgetKit

extension PanelSettings.Size {
    /// The system widget size whose content area is this big, so a panel lays out like a widget.
    public var family: WidgetFamily {
        switch self {
        case .small: .systemSmall
        case .medium: .systemMedium
        case .large: .systemLarge
        }
    }
}

extension WidgetFamily {
    /// The panel size that lays out like this system widget size.
    var panelSize: PanelSettings.Size {
        switch self {
        case .systemSmall: .small
        case .systemLarge: .large
        default: .medium
        }
    }
}
