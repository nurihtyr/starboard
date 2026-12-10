import Foundation

/// Counts written to fit the room a widget has.
public enum CountFormat {
    /// A count as a small widget needs it: in full below a thousand, after that in thousands or
    /// millions with a suffix, such as 12,3B in Turkish and 12.3K in English.
    public static func short(_ value: Int, turkish: Bool) -> String {
        guard value >= 1_000 else { return "\(value)" }

        var scaled = Double(value) / 1_000
        var suffix = turkish ? "B" : "K"
        if scaled >= 1_000 {
            scaled /= 1_000
            suffix = "M"
        }

        // Below ten the fraction says more than the room it takes costs; from ten on it is dropped.
        if scaled < 10 {
            let text = String(format: "%.1f", scaled)
            if text.hasSuffix(".0") { return String(text.dropLast(2)) + suffix }
            return (turkish ? text.replacingOccurrences(of: ".", with: ",") : text) + suffix
        }
        let whole = Int(scaled.rounded())
        // 999.999 rounds up to a million, not to a thousand thousands.
        if whole == 1_000, suffix != "M" { return "1M" }
        return "\(whole)" + suffix
    }
}
