import FinanceKit
import SwiftUI

struct PlanView: View {
    @Environment(AppModel.self) private var model
    @State private var editing: Category?
    @State private var limit = ""

    var body: some View {
        let planner = model.planner
        let statuses = Dictionary(uniqueKeysWithValues: planner.budgets().map { ($0.id, $0) })
        let items = model.book.recurring.sorted { ($0.day, $0.name) < ($1.day, $1.name) }
        NavigationStack {
            List {
                Section {
                    ForEach(model.book.categories.filter { $0.kind == .spending }) { category in
                        Button {
                            limit = category.monthlyLimit.map { "\(Decimal($0) / 100)" } ?? ""
                            editing = category
                        } label: {
                            BudgetRow(category: category, status: statuses[category.id], monthProgress: planner.monthProgress)
                        }
                    }
                } header: {
                    Text("Monthly budgets")
                } footer: {
                    Text("The line on each bar shows how far through the month you are.")
                }
                Section("Bills and income") {
                    ForEach(items) { item in
                        Button { model.sheet = .recurring(item) } label: {
                            HStack(spacing: 12) {
                                CategoryIcon(symbol: model.book.category(item.categoryID)?.symbol ?? "calendar")
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name)
                                    Text("Day \(item.day) of the month").font(.callout).foregroundStyle(.secondary)
                                }
                                Spacer()
                                AmountText(amount: item.amount, direction: item.direction)
                            }
                        }
                    }
                    Button("Add bill or income", systemImage: "plus") { model.sheet = .recurring(nil) }
                        .foregroundStyle(Theme.accent)
                }
            }
            .foregroundStyle(.primary)
            .navigationTitle("Plan")
            .alert(editing?.name ?? "", isPresented: Binding(
                get: { editing != nil }, set: { if !$0 { editing = nil } }), presenting: editing) { category in
                TextField("No limit", text: $limit).keyboardType(.decimalPad)
                Button("Cancel", role: .cancel) {}
                Button("Save") { save(category) }
            } message: { _ in
                Text("Monthly limit in Rs. Leave it empty for no limit.")
            }
        }
    }

    private func save(_ category: Category) {
        let value = Money.parse(limit)
        guard value != nil || limit.trimmingCharacters(in: .whitespaces).isEmpty || limit == "0" else {
            model.message = "\"\(limit)\" isn't an amount."
            return
        }
        model.change { book in
            guard let i = book.categories.firstIndex(where: { $0.id == category.id }) else { return }
            book.categories[i].monthlyLimit = value
        }
    }
}

struct BudgetRow: View {
    var category: Category
    var status: Planner.BudgetStatus?
    var monthProgress: Double

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(symbol: category.symbol)
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(category.name)
                    Spacer()
                    if let status {
                        if status.state != .fine {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning)
                        }
                        Text(status.message)
                            .foregroundStyle(status.state == .fine ? AnyShapeStyle(.secondary) : AnyShapeStyle(Theme.warning))
                    } else {
                        Text("Set limit").foregroundStyle(.secondary)
                    }
                }
                if let status { BudgetBar(status: status, monthProgress: monthProgress) }
            }
        }
        .contentShape(.rect)
    }
}
