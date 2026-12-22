import Charts
import FinanceKit
import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.book.accounts.isEmpty {
            WelcomeView()
        } else {
            let planner = model.planner
            ScrollView {
                VStack(spacing: 16) {
                    SafeToSpendPanel(planner: planner)
                    AttentionList(planner: planner)
                    HStack(alignment: .top, spacing: 16) {
                        MonthCard(planner: planner)
                        ComingUpCard(planner: planner)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(20)
                .frame(maxWidth: 1000)
                .frame(maxWidth: .infinity)
            }
        }
    }
}

struct WelcomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 22) {
            Image(systemName: "text.bubble").font(.system(size: 44, weight: .light))
                .foregroundStyle(Theme.accent)
            VStack(spacing: 8) {
                Text("Start with your bank texts").font(.system(.largeTitle, design: .rounded, weight: .semibold))
                Text("The app can pick up your BOC texts from Messages on its own. Your account, balance and transactions are filled in for you, and everything stays on this Mac.")
                    .foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 440)
            }
            Button("Update from Messages") { model.sheet = .messages }
                .buttonStyle(.borderedProminent).controlSize(.extraLarge)
            HStack(spacing: 18) {
                Button("Paste texts instead") { model.sheet = .bankTexts }
                Button("Add one by hand") { model.sheet = .transaction(nil) }
                Button("Import from the old app") { model.isImporting = true }
            }
            .buttonStyle(.borderless).foregroundStyle(Theme.accent)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct SafeToSpendPanel: View {
    var planner: Planner

    var body: some View {
        let forecast = planner.forecast()
        VStack(alignment: .leading, spacing: 22) {
            HStack(alignment: .top) {
                if let allowance = planner.allowance() {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Safe to spend").foregroundStyle(Theme.onPanelMuted)
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(Money.format(allowance.perDay, decimals: false))
                                .font(.system(size: 46, weight: .semibold, design: .rounded))
                            Text("a day").font(.title3).foregroundStyle(Theme.onPanelMuted)
                        }
                        Text(explanation(allowance)).foregroundStyle(Theme.onPanelMuted)
                    }
                    .accessibilityElement(children: .combine)
                }
                Spacer(minLength: 24)
                VStack(alignment: .trailing, spacing: 4) {
                    Text("Balance now").foregroundStyle(Theme.onPanelMuted)
                    Text(Money.format(planner.book.totalBalance(at: planner.now)))
                        .font(.system(.title2, design: .rounded, weight: .semibold)).monospacedDigit()
                }
                .accessibilityElement(children: .combine)
            }
            if let forecast {
                ForecastChart(forecast: forecast)
                HStack {
                    Text("Likely \(Money.format(forecast.end.expected, decimals: false)) on \(forecast.end.date.short)")
                        .fontWeight(.semibold)
                    Text("between \(Money.format(forecast.end.low, decimals: false)) and \(Money.format(forecast.end.high, decimals: false))")
                        .foregroundStyle(Theme.onPanelMuted)
                    Spacer()
                    if let date = forecast.runsOut {
                        Label("Runs out around \(date.short)", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(Color(hex: 0xFFC079))
                    }
                }
                .font(.callout)
            } else {
                let left = 7 - planner.historyDays
                Text("Your balance forecast appears after a week of transactions. \(left) more \(left == 1 ? "day" : "days") to go, or paste older texts to see it now.")
                    .font(.callout).foregroundStyle(Theme.onPanelMuted)
            }
        }
        .foregroundStyle(Theme.onPanel)
        .padding(24)
        .background(Theme.panel, in: .rect(cornerRadius: 18))
    }

    private func explanation(_ a: Planner.Allowance) -> String {
        let end = a.income.map { "until \($0.name) on \(a.until.short)" }
            ?? "until \(a.until.addingTimeInterval(-1).short)"
        return a.billsBefore > 0
            ? "\(end), after paying \(Money.format(a.billsBefore, decimals: false)) in bills" : end
    }
}

struct ForecastChart: View {
    var forecast: Planner.Forecast
    @State private var hovered: Date?

    private var selected: Planner.Point? {
        guard let hovered else { return nil }
        return forecast.points.last { $0.date <= hovered } ?? forecast.points.first
    }

    var body: some View {
        Chart {
            ForEach(forecast.points) { point in
                AreaMark(x: .value("Date", point.date), yStart: .value("Low", rupees(point.low)),
                         yEnd: .value("High", rupees(point.high)))
                    .foregroundStyle(Theme.onPanelLine.opacity(0.16))
                LineMark(x: .value("Date", point.date), y: .value("Balance", rupees(point.expected)))
                    .foregroundStyle(Theme.onPanelLine)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineJoin: .round))
            }
            if forecast.points.contains(where: { $0.low < 0 }) {
                RuleMark(y: .value("Zero", 0)).foregroundStyle(Theme.onPanel.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
            if let selected {
                RuleMark(x: .value("Date", selected.date)).foregroundStyle(Theme.onPanel.opacity(0.4))
                    .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(selected.date.short).foregroundStyle(Theme.onPanelMuted)
                            Text(Money.format(selected.expected, decimals: false)).fontWeight(.semibold)
                            Text("\(Money.format(selected.low, decimals: false)) to \(Money.format(selected.high, decimals: false))")
                                .foregroundStyle(Theme.onPanelMuted)
                        }
                        .font(.caption).padding(8)
                        .background(Color(hex: 0x0B241E), in: .rect(cornerRadius: 8))
                    }
                PointMark(x: .value("Date", selected.date), y: .value("Balance", rupees(selected.expected)))
                    .foregroundStyle(Theme.onPanel).symbolSize(60)
            }
        }
        .chartXSelection(value: $hovered)
        .chartOverlay { proxy in
            GeometryReader { space in
                Rectangle().fill(.clear).contentShape(.rect)
                    .onContinuousHover { phase in
                        guard case .active(let location) = phase, let frame = proxy.plotFrame else {
                            hovered = nil
                            return
                        }
                        hovered = proxy.value(atX: location.x - space[frame].origin.x)
                    }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 6)) { _ in
                AxisValueLabel(format: .dateTime.day().month(.abbreviated)).foregroundStyle(Theme.onPanelMuted)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine().foregroundStyle(Theme.onPanel.opacity(0.1))
                AxisValueLabel {
                    if let amount = value.as(Double.self) {
                        Text(amount.formatted(.number.notation(.compactName)
                            .locale(Locale(identifier: "en_US")))).foregroundStyle(Theme.onPanelMuted)
                    }
                }
            }
        }
        .frame(height: 170)
        .accessibilityLabel("Predicted balance")
    }

    private func rupees(_ cents: Int) -> Double { Double(cents) / 100 }
}

/// Things that need a decision. Nothing is shown when all is well.
struct AttentionList: View {
    @Environment(AppModel.self) private var model
    var planner: Planner

    var body: some View {
        let uncategorised = model.book.needsCategory().count
        let gaps = model.book.gaps().filter { $0.date > planner.now.addingTimeInterval(-31 * 86_400) }.count
        VStack(spacing: 8) {
            if let text = model.unknownTexts.first {
                row(symbol: "text.bubble.fill", text: "A BOC text was not understood: \(text)",
                    action: "Dismiss") { model.unknownTexts.removeFirst() }
            }
            ForEach(planner.budgets().filter { $0.state != .fine }) { budget in
                row(symbol: "exclamationmark.triangle.fill",
                    text: budget.state == .over
                        ? "\(budget.category.name) is \(Money.format(-budget.left, decimals: false)) over budget"
                        : "\(budget.category.name) is heading over: on pace for \(Money.format(budget.projected, decimals: false)) of \(Money.format(budget.limit, decimals: false))",
                    action: "See budget") { model.page = .budgets }
            }
            if gaps > 0 {
                row(symbol: "questionmark.circle.fill",
                    text: gaps == 1 ? "A bank text seems to be missing" : "\(gaps) bank texts seem to be missing",
                    action: "Review") { show(onlyUncategorised: false) }
            }
            if uncategorised > 0 {
                row(symbol: "tag.fill",
                    text: uncategorised == 1 ? "1 transaction needs a category" : "\(uncategorised) transactions need a category",
                    action: "Sort them") { show(onlyUncategorised: true) }
            }
        }
    }

    private func show(onlyUncategorised: Bool) {
        model.onlyUncategorised = onlyUncategorised
        model.page = .transactions
    }

    private func row(symbol: String, text: String, action: String, perform: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(Theme.warning).accessibilityHidden(true)
            Text(text)
            Spacer()
            Button(action, action: perform)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(Theme.warning.opacity(0.1), in: .rect(cornerRadius: 10))
    }
}

struct MonthCard: View {
    @Environment(AppModel.self) private var model
    var planner: Planner

    var body: some View {
        let budgets = planner.budgets()
        let spending = planner.spendingByCategory(in: planner.month)
        Card(title: "Spent this month", actionTitle: budgets.isEmpty ? "Set budgets" : "Budgets",
             action: { model.page = .budgets }) {
            VStack(alignment: .leading, spacing: 3) {
                Text(Money.format(planner.spentThisMonth))
                    .font(.system(.title, design: .rounded, weight: .semibold)).monospacedDigit()
                if let last = planner.spentByNowLastMonth {
                    let change = planner.spentThisMonth - last
                    Text("\(Money.format(abs(change), decimals: false)) \(change >= 0 ? "more" : "less") than by this day last month")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            if spending.isEmpty {
                Text("Nothing spent yet.").foregroundStyle(.secondary)
            }
            let largest = spending.first?.amount ?? 1
            ForEach(spending.prefix(6), id: \.category) { row in
                VStack(spacing: 6) {
                    HStack {
                        Text(row.category?.name ?? "No category")
                        Spacer()
                        Text(Money.format(row.amount, decimals: false)).monospacedDigit().foregroundStyle(.secondary)
                    }
                    if let budget = budgets.first(where: { $0.category.id == row.category?.id }) {
                        BudgetBar(status: budget, monthProgress: planner.monthProgress)
                    } else {
                        GeometryReader { space in
                            Capsule().fill(Theme.accent.opacity(0.35))
                                .frame(width: space.size.width * Double(row.amount) / Double(largest))
                        }
                        .frame(height: 8).accessibilityHidden(true)
                    }
                }
            }
        }
    }
}

struct ComingUpCard: View {
    @Environment(AppModel.self) private var model
    var planner: Planner

    var body: some View {
        let due = planner.upcoming(through: planner.horizon)
        Card(title: "Coming up", actionTitle: "Bills & income", action: { model.page = .recurring }) {
            if due.isEmpty {
                Text(model.book.recurring.isEmpty
                     ? "Add your salary, rent and other regular payments so they count towards the forecast."
                     : "Nothing else due before \(planner.horizon.short).")
                    .foregroundStyle(.secondary)
            }
            ForEach(due.prefix(7)) { item in
                HStack(spacing: 12) {
                    Text(item.date.short).foregroundStyle(.secondary).frame(width: 52, alignment: .leading)
                    Text(item.item.name).lineLimit(1)
                    Spacer()
                    AmountText(amount: item.item.amount, direction: item.item.direction)
                }
            }
        }
    }
}
