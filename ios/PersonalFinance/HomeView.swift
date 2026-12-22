import FinanceKit
import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            Group {
                if model.book.accounts.isEmpty {
                    WelcomeView()
                } else {
                    let planner = model.planner
                    ScrollView {
                        VStack(spacing: 14) {
                            SafeToSpendPanel(planner: planner)
                            AttentionList(planner: planner)
                            MonthCard(planner: planner)
                            ComingUpCard(planner: planner)
                        }
                        .padding(.horizontal, 16).padding(.bottom, 24)
                    }
                }
            }
            .navigationTitle("Home")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Settings", systemImage: "gearshape") { model.sheet = .settings }
                }
                AddMenu()
            }
        }
    }
}

struct AddMenu: ToolbarContent {
    @Environment(AppModel.self) private var model

    var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Menu("Add", systemImage: "plus") {
                Button("Add transaction", systemImage: "square.and.pencil") { model.sheet = .transaction(nil) }
                Button("Paste bank texts", systemImage: "text.bubble") { model.sheet = .paste }
            }
        }
    }
}

struct WelcomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Image(systemName: "text.bubble").font(.system(size: 48, weight: .light))
                    .foregroundStyle(Theme.accent).padding(.top, 48)
                VStack(spacing: 8) {
                    Text("Start with your bank texts")
                        .font(.system(.title, design: .rounded, weight: .semibold)).multilineTextAlignment(.center)
                    Text("Each BOC text becomes a transaction. Everything stays on this iPhone.")
                        .foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                VStack(spacing: 10) {
                    Button { model.sheet = .settings } label: {
                        Text("Set up automatic updates").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    Button { model.sheet = .paste } label: {
                        Text("Paste bank texts").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                .controlSize(.large)
                Text("Already using the Mac app? You can bring your data over in Settings.")
                    .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .padding(24)
        }
    }
}

struct SafeToSpendPanel: View {
    var planner: Planner

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let allowance = planner.allowance() {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Safe to spend").foregroundStyle(Theme.onPanelMuted)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(Money.format(allowance.perDay, decimals: false))
                            .font(.system(.largeTitle, design: .rounded, weight: .semibold))
                            .minimumScaleFactor(0.6).lineLimit(1)
                        Text("a day").font(.title3).foregroundStyle(Theme.onPanelMuted)
                    }
                    Text(explanation(allowance)).font(.callout).foregroundStyle(Theme.onPanelMuted)
                }
                .accessibilityElement(children: .combine)
            }
            HStack {
                Text("Balance now").foregroundStyle(Theme.onPanelMuted)
                Spacer()
                Text(Money.format(planner.book.totalBalance(at: planner.now))).fontWeight(.semibold).monospacedDigit()
            }
            .accessibilityElement(children: .combine)
            if let forecast = planner.forecast() {
                ForecastChart(forecast: forecast)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Likely \(Money.format(forecast.end.expected, decimals: false)) on \(forecast.end.date.short)")
                        .fontWeight(.semibold)
                    Text("Between \(Money.format(forecast.end.low, decimals: false)) and \(Money.format(forecast.end.high, decimals: false))")
                        .foregroundStyle(Theme.onPanelMuted)
                    if let date = forecast.runsOut {
                        Label("Runs out around \(date.short)", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(Color(hex: 0xFFC079))
                    }
                }
                .font(.callout)
            } else {
                Text("Your balance forecast appears after a week of transactions.")
                    .font(.callout).foregroundStyle(Theme.onPanelMuted)
            }
        }
        .foregroundStyle(Theme.onPanel)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel, in: .rect(cornerRadius: 22))
    }

    private func explanation(_ a: Planner.Allowance) -> String {
        let end = a.income.map { "until \($0.name) on \(a.until.short)" }
            ?? "until \(a.until.addingTimeInterval(-1).short)"
        return a.billsBefore > 0 ? "\(end), after paying \(Money.format(a.billsBefore, decimals: false)) in bills" : end
    }
}

/// Things that need a decision. Nothing is shown when all is well.
struct AttentionList: View {
    @Environment(AppModel.self) private var model
    var planner: Planner

    var body: some View {
        let waiting = model.book.needsCategory().count
        let gaps = model.book.gaps().filter { $0.date > planner.now.addingTimeInterval(-31 * 86_400) }.count
        VStack(spacing: 8) {
            ForEach(planner.budgets().filter { $0.state != .fine }) { budget in
                row("exclamationmark.triangle.fill", "\(budget.category.name): \(budget.message)") { model.tab = .plan }
            }
            if gaps > 0 {
                row("questionmark.circle.fill",
                    gaps == 1 ? "A bank text seems to be missing" : "\(gaps) bank texts seem to be missing") {
                    model.onlyUncategorised = false
                    model.tab = .transactions
                }
            }
            if waiting > 0 {
                row("tag.fill", waiting == 1 ? "1 transaction needs a category" : "\(waiting) transactions need a category") {
                    model.onlyUncategorised = true
                    model.tab = .transactions
                }
            }
        }
    }

    private func row(_ symbol: String, _ text: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            HStack(spacing: 12) {
                Image(systemName: symbol).foregroundStyle(Theme.warning).accessibilityHidden(true)
                Text(text).multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .foregroundStyle(.primary)
            .padding(14).background(Theme.warning.opacity(0.12), in: .rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }
}

struct MonthCard: View {
    @Environment(AppModel.self) private var model
    var planner: Planner

    var body: some View {
        let budgets = planner.budgets(), spending = planner.spendingByCategory(in: planner.month)
        Card(title: "Spent this month", actionTitle: "Budgets", action: { model.tab = .plan }) {
            VStack(alignment: .leading, spacing: 3) {
                Text(Money.format(planner.spentThisMonth))
                    .font(.system(.title, design: .rounded, weight: .semibold)).monospacedDigit()
                if let last = planner.spentByNowLastMonth {
                    let change = planner.spentThisMonth - last
                    Text("\(Money.format(abs(change), decimals: false)) \(change >= 0 ? "more" : "less") than by this day last month")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            ForEach(spending.prefix(5), id: \.category) { row in
                VStack(spacing: 6) {
                    HStack {
                        Text(row.category?.name ?? "No category")
                        Spacer()
                        Text(Money.format(row.amount, decimals: false)).monospacedDigit().foregroundStyle(.secondary)
                    }
                    if let budget = budgets.first(where: { $0.category.id == row.category?.id }) {
                        BudgetBar(status: budget, monthProgress: planner.monthProgress)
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
        Card(title: "Coming up", actionTitle: "Edit", action: { model.tab = .plan }) {
            if due.isEmpty {
                Text(model.book.recurring.isEmpty
                     ? "Add your salary, rent and other regular payments under Plan so the forecast counts them."
                     : "Nothing else due before \(planner.horizon.short).").foregroundStyle(.secondary)
            }
            ForEach(due.prefix(5)) { item in
                HStack(spacing: 12) {
                    Text(item.date.short).foregroundStyle(.secondary).frame(minWidth: 58, alignment: .leading)
                    Text(item.item.name).lineLimit(1)
                    Spacer()
                    AmountText(amount: item.item.amount, direction: item.item.direction)
                }
            }
        }
    }
}
