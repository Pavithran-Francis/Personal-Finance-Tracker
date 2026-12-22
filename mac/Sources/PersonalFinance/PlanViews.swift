import FinanceKit
import SwiftUI

struct BudgetsView: View {
    @Environment(AppModel.self) private var model
    @State private var newName = ""

    var body: some View {
        let planner = model.planner
        let statuses = Dictionary(uniqueKeysWithValues: planner.budgets().map { ($0.id, $0) })
        let spent = Dictionary(uniqueKeysWithValues: planner.spendingByCategory(in: planner.month)
            .compactMap { row in row.category.map { ($0.id, row.amount) } })
        Form {
            Section {
                ForEach(model.book.categories.filter { $0.kind == .spending }) { category in
                    BudgetRow(category: category, status: statuses[category.id],
                              spent: spent[category.id] ?? 0, monthProgress: planner.monthProgress)
                }
            } header: {
                Text("Monthly limits")
            } footer: {
                Text("The line on each bar shows how far through the month you are. If the bar is past it, you are spending faster than planned.")
            }
            Section("New category") {
                HStack {
                    TextField("Name", text: $newName, prompt: Text("Pets")).onSubmit(add)
                    Button("Add", action: add).disabled(trimmedName.isEmpty)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var trimmedName: String { newName.trimmingCharacters(in: .whitespaces) }

    private func add() {
        let name = trimmedName
        guard !name.isEmpty else { return }
        guard !model.book.categories.contains(where: { $0.name.lowercased() == name.lowercased() }) else {
            model.message = "You already have a category called \(name)."
            return
        }
        model.change("Add Category") { $0.categories.append(Category(name: name, symbol: "tag")) }
        newName = ""
    }
}

struct BudgetRow: View {
    @Environment(AppModel.self) private var model
    var category: Category
    var status: Planner.BudgetStatus?
    var spent: Int
    var monthProgress: Double
    @State private var limit = ""
    @FocusState private var isEditing: Bool

    var body: some View {
        HStack(spacing: 14) {
            CategoryIcon(symbol: category.symbol)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(category.name)
                    Spacer()
                    if let status {
                        if status.state != .fine {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning)
                        }
                        Text(status.message)
                            .foregroundStyle(status.state == .fine ? AnyShapeStyle(.secondary) : AnyShapeStyle(Theme.warning))
                    } else if spent > 0 {
                        Text("\(Money.format(spent, decimals: false)) spent").foregroundStyle(.secondary)
                    }
                }
                if let status { BudgetBar(status: status, monthProgress: monthProgress) }
            }
            TextField("Limit for \(category.name)", text: $limit, prompt: Text("No limit"))
                .labelsHidden().textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing).frame(width: 110)
                .focused($isEditing).onSubmit(save)
        }
        .padding(.vertical, 4)
        .onChange(of: category.monthlyLimit, initial: true) { show() }
        .onChange(of: isEditing) { if !isEditing { save() } }
        .contextMenu {
            Button("Delete Category", role: .destructive) {
                model.change("Delete Category") { $0.categories.removeAll { $0.id == category.id } }
            }
        }
    }

    private func show() {
        limit = category.monthlyLimit.map { Money.format($0, decimals: $0 % 100 != 0).replacing("Rs ", with: "") } ?? ""
    }

    private func save() {
        let text = limit.trimmingCharacters(in: .whitespaces)
        let value = Money.parse(text)
        guard text.isEmpty || text == "0" || value != nil else { return show() }
        model.change("Change Budget") { book in
            guard let i = book.categories.firstIndex(where: { $0.id == category.id }) else { return }
            book.categories[i].monthlyLimit = value
        }
        show()
    }
}

struct RecurringView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let items = model.book.recurring.sorted { ($0.day, $0.name) < ($1.day, $1.name) }
        Form {
            section("Money in", items.filter { $0.direction == .in },
                    empty: "Add your salary so the app knows when more money is coming.")
            section("Bills", items.filter { $0.direction == .out },
                    empty: "Add rent, phone, subscriptions and anything else you pay every month.")
            Section {
                Button("Add bill or income", systemImage: "plus") { model.sheet = .recurring(nil) }
            } footer: {
                Text("When a payment of about the same amount appears within 5 days of the date, it is marked as paid for that month.")
            }
        }
        .formStyle(.grouped)
    }

    private func section(_ title: String, _ items: [Recurring], empty: String) -> some View {
        Section(title) {
            if items.isEmpty { Text(empty).foregroundStyle(.secondary) }
            ForEach(items) { item in
                Button { model.sheet = .recurring(item) } label: {
                    HStack(spacing: 14) {
                        CategoryIcon(symbol: model.book.category(item.categoryID)?.symbol ?? "calendar")
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                            Text(item.day > 28 ? "Day \(item.day), or the last day of the month" : "Day \(item.day) of the month")
                                .font(.callout).foregroundStyle(.secondary)
                        }
                        Spacer()
                        AmountText(amount: item.amount, direction: item.direction)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
