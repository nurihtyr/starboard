import StarboardKit
import SwiftUI

/// A counter next to its SF Symbol, such as a star and a star count.
struct CountLabel: View {
    let value: Int
    let symbol: String
    var font: Font = .subheadline
    var symbolSize: CGFloat = 9
    /// Set where the count shares a narrow row, as in the small widget: thousands are shortened.
    var short = false

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: symbol)
                .font(.system(size: symbolSize, weight: .semibold))
                .foregroundStyle(.secondary)
            Group {
                if short {
                    Text(verbatim: CountFormat.short(value, turkish: Strings.prefersTurkish))
                } else {
                    Text(value, format: .number)
                }
            }
            .foregroundStyle(.primary)
        }
        .font(font)
        .monospacedDigit()
        .lineLimit(1)
    }
}

/// A centered symbol and sentence, for states with nothing to list.
struct MessageView: View {
    let symbol: String
    let text: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(.secondary)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
