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
    /// What the count has gained since the user last saw it, marked in a green capsule.
    var increase: NewCount?

    var body: some View {
        HStack(spacing: 0) {
            if let increase, increase.replacesSymbol {
                // The small size has no room for both, so the capsule takes the symbol's place. It takes
                // two of the four points between the columns as well, which costs a name almost nothing.
                increase
                    .padding(.leading, -Self.borrowedGap)
                    .padding(.trailing, Self.tightGap)
            } else {
                Image(systemName: symbol)
                    .font(.system(size: symbolSize, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.trailing, Self.gap)
            }
            Group {
                if short {
                    Text(verbatim: CountFormat.short(value, turkish: Strings.prefersTurkish))
                } else {
                    Text(value, format: .number)
                }
            }
            .foregroundStyle(.primary)
            if let increase, !increase.replacesSymbol {
                increase.padding(.leading, Self.gap)
            }
        }
        .font(font)
        .monospacedDigit()
        .lineLimit(1)
    }

    /// The room between a symbol or a capsule and the number it goes with.
    private static let gap: CGFloat = 3
    /// What a capsule that stands in for a symbol keeps from the number.
    private static let tightGap: CGFloat = 1
    /// What such a capsule takes from the room before its count, so that it leaves the name its due.
    private static let borrowedGap: CGFloat = 2
}

/// What a count has gained since the user saw it last, in a green capsule.
struct NewCount: View {
    let amount: Int
    let style: NoticeStyle
    /// Set where the count it marks is shortened, as in the small widget.
    var short = false
    /// What the capsule says aloud, as its number alone does not say what it counts.
    var label = ""

    @Environment(\.colorScheme) private var colorScheme

    /// Whether the capsule takes the place of the count's symbol instead of following the number.
    var replacesSymbol: Bool { style.replacesSymbol }

    var body: some View {
        let growth = StarboardColors.growth(dark: colorScheme == .dark)
        Text(verbatim: "+" + (short ? CountFormat.short(amount, turkish: Strings.prefersTurkish) : amount.formatted()))
            .font(.system(size: style.textSize, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(growth)
            .padding(.horizontal, style.inset)
            .frame(height: style.height)
            .background { Capsule().fill(growth.opacity(colorScheme == .dark ? 0.22 : 0.14)) }
            .accessibilityLabel(label)
            .transition(.scale.combined(with: .opacity))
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
