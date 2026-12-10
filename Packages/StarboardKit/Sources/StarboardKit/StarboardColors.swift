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
}
