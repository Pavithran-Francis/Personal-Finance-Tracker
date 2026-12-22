// Also part of the iPhone app
import FinanceKit
import SwiftUI

// SwiftUI and the system have types with these names too
typealias Transaction = FinanceKit.Transaction
typealias Category = FinanceKit.Category

enum Theme {
    static let accent = adaptive(light: 0x1B7355, dark: 0x4DB98F)
    static let warning = adaptive(light: 0xB45A0A, dark: 0xF0A04B)
    /// The dark green panel on the home page, and the colours that sit on it.
    static let panel = adaptive(light: 0x12382F, dark: 0x16302A)
    static let onPanel = Color(hex: 0xF3F7F1)
    static let onPanelMuted = Color(hex: 0xA9C4B8)
    static let onPanelLine = Color(hex: 0x8FE3BF)

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        #if canImport(UIKit)
        Color(uiColor: UIColor { UIColor(Color(hex: $0.userInterfaceStyle == .dark ? dark : light)) })
        #else
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(Color(hex: isDark ? dark : light))
        })
        #endif
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

extension Date {
    var short: String { formatted(.dateTime.day().month(.abbreviated)) }
}

extension Account {
    var title: String { ending.map { "\(name) ••\($0)" } ?? name }
}

/// A quiet card that groups related things.
struct Card<Content: View>: View {
    var title: String
    var actionTitle: String?
    var action: () -> Void = {}
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                if let actionTitle {
                    Button(actionTitle, action: action).buttonStyle(.borderless).foregroundStyle(Theme.accent)
                }
            }
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.background.secondary, in: .rect(cornerRadius: 14))
    }
}

struct CategoryIcon: View {
    var symbol: String
    var color = Theme.accent
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(color)
            .frame(width: 30, height: 30)
            .background(color.opacity(0.13), in: .circle)
            .accessibilityHidden(true)
    }
}

/// How much of a budget is used. The tick shows how far through the month it is.
struct BudgetBar: View {
    var status: Planner.BudgetStatus
    var monthProgress: Double

    var body: some View {
        GeometryReader { space in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule().fill(status.state == .fine ? Theme.accent : Theme.warning)
                    .frame(width: space.size.width * min(1, Double(status.spent) / Double(status.limit)))
                Rectangle().fill(.primary.opacity(0.55))
                    .frame(width: 2, height: 14)
                    .offset(x: space.size.width * monthProgress - 1)
            }
        }
        .frame(height: 8)
        .accessibilityElement()
        .accessibilityLabel("\(status.category.name), \(status.message)")
    }
}

extension Planner.BudgetStatus {
    var message: String {
        switch state {
        case .over: "Over by \(Money.format(-left, decimals: false))"
        case .headingOver: "On pace for \(Money.format(projected, decimals: false))"
        case .fine: "\(Money.format(left, decimals: false)) left"
        }
    }
}

extension Planner {
    var monthProgress: Double { now.timeIntervalSince(month.start) / month.duration }
}

/// The amount, with + and green for money in. Never colour alone.
struct AmountText: View {
    var amount: Int
    var direction: Direction
    var body: some View {
        Text((direction == .in ? "+" : "") + Money.format(amount))
            .monospacedDigit()
            .foregroundStyle(direction == .in ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.primary))
    }
}
