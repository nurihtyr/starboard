import SwiftUI

/// Starboard's colors.
public enum StarboardColors {
    /// The accent, with the same values as AccentColor in Shared/Assets.xcassets, in the look
    /// for the given appearance.
    public static func accent(dark: Bool) -> Color {
        dark
            ? Color(red: 0.545, green: 0.612, blue: 1)
            : Color(red: 0.404, green: 0.310, blue: 1)
    }

    /// The green that marks growth. It is set by hand, as the system green is too pale to read as
    /// small text on a light background.
    public static func growth(dark: Bool) -> Color {
        dark
            ? Color(red: 0.42, green: 0.86, blue: 0.60)
            : Color(red: 0.11, green: 0.52, blue: 0.30)
    }
}
