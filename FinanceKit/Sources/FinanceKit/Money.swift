import Foundation

/// Amounts are whole cents, so sums are always exact.
public enum Money {
    public static func format(_ cents: Int, decimals: Bool = true) -> String {
        let value = Decimal(abs(cents)) / 100
        let digits = decimals ? 2 : 0
        let number = value.formatted(.number.precision(.fractionLength(digits))
            .locale(Locale(identifier: "en_US")))
        return (cents < 0 ? "−Rs " : "Rs ") + number
    }

    /// Reads "1,200.50" or "Rs 700". Returns nil for anything unclear, zero or negative.
    public static func parse(_ text: String) -> Int? {
        var text = text.trimmingCharacters(in: .whitespaces)
        if let prefix = text.firstMatch(of: /^(Rs\.?|LKR)\s*/.ignoresCase()) {
            text.removeSubrange(prefix.range)
        }
        guard let match = text.wholeMatch(of: /(\d{1,3}(?:,\d{3})+|\d+)(?:\.(\d{1,2}))?/) else {
            return nil
        }
        let whole = match.1.replacing(",", with: "")
        let fraction = String(match.2 ?? "").padding(toLength: 2, withPad: "0", startingAt: 0)
        guard whole.count <= 12, let cents = Int(whole + fraction), cents > 0 else { return nil }
        return cents
    }
}
