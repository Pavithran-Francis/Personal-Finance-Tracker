import FinanceKit
import SwiftUI

struct TransactionsView: View {
    @Environment(AppModel.self) private var model
    @State private var search = ""

    private var shown: [Transaction] {
        let search = search.trimmingCharacters(in: .whitespaces).lowercased()
        let waiting = model.onlyUncategorised ? Set(model.book.needsCategory().map(\.id)) : nil
        return model.book.history().reversed().filter { t in
            if let waiting, !waiting.contains(t.id) { return false }
            guard !search.isEmpty else { return true }
            return [t.note, t.bankLabel ?? "", model.book.category(t.categoryID)?.name ?? "",
                    Money.format(t.amount)].contains { $0.lowercased().contains(search) }
        }
    }

    var body: some View {
        @Bindable var model = model
        let gaps = Dictionary(uniqueKeysWithValues: model.book.gaps().map { ($0.id, $0) })
        let days = Dictionary(grouping: shown) { Calendar.current.startOfDay(for: $0.date) }
            .sorted { $0.key > $1.key }
        List {
            ForEach(days, id: \.key) { day, transactions in
                Section {
                    ForEach(transactions) { transaction in
                        TransactionRow(transaction: transaction)
                        if let gap = gaps[transaction.id] { GapRow(gap: gap) }
                    }
                } header: {
                    Text(day.formatted(.dateTime.weekday(.wide).day().month(.wide).year()))
                }
            }
        }
        .listStyle(.inset)
        .overlay {
            if days.isEmpty {
                if model.onlyUncategorised && search.isEmpty {
                    ContentUnavailableView("Everything has a category", systemImage: "checkmark.circle")
                } else if search.isEmpty {
                    ContentUnavailableView("No transactions yet", systemImage: "list.bullet",
                                           description: Text("Add your bank texts to fill this in."))
                } else {
                    ContentUnavailableView.search(text: search)
                }
            }
        }
        .searchable(text: $search, prompt: "Note, category or amount")
        .safeAreaInset(edge: .top, spacing: 0) {
            Picker("Show", selection: $model.onlyUncategorised) {
                Text("All").tag(false)
                Text("Needs a category").tag(true)
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            .padding(.vertical, 10).frame(maxWidth: .infinity)
            .background(.bar)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let similar = model.similar, let first = similar.transactions.first {
                HStack(spacing: 12) {
                    Text("Use \(similar.category.name) for \(similar.transactions.count) other \(Money.format(first.amount)) \(similar.transactions.count == 1 ? "transaction" : "transactions") too?")
                    Spacer()
                    Button("No") { model.similar = nil }
                    Button("Use for all") { model.applyToSimilar() }.buttonStyle(.borderedProminent)
                }
                .padding(.horizontal, 18).padding(.vertical, 12).background(.bar)
            }
        }
    }
}

struct TransactionRow: View {
    @Environment(AppModel.self) private var model
    var transaction: Transaction

    var body: some View {
        let category = model.book.category(transaction.categoryID)
        HStack(spacing: 12) {
            Button { model.sheet = .transaction(transaction) } label: {
                HStack(spacing: 12) {
                    CategoryIcon(symbol: transaction.isRefunded ? "arrow.uturn.backward" : category?.symbol ?? "questionmark",
                                 color: category == nil && !transaction.isRefunded ? Theme.warning : Theme.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(transaction.note.isEmpty
                             ? transaction.bankLabel ?? category?.name ?? "Transaction" : transaction.note)
                        Text([model.book.account(transaction.accountID)?.title,
                              transaction.date.formatted(date: .omitted, time: .shortened)]
                            .compactMap { $0 }.joined(separator: " · "))
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help("Edit")
            if transaction.isRefunded {
                Text("Returned by the bank").foregroundStyle(.secondary)
            } else {
                CategoryMenu(selection: category, direction: transaction.direction) { model.setCategory($0, for: transaction) }
            }
            AmountText(amount: transaction.amount, direction: transaction.direction)
                .strikethrough(transaction.isRefunded)
                .frame(width: 130, alignment: .trailing)
        }
        .padding(.vertical, 4)
        .contextMenu {
            Button("Edit…") { model.sheet = .transaction(transaction) }
            if transaction.isRefunded {
                Button("Count as Spending") {
                    model.change("Count as Spending") { book in
                        var t = transaction
                        t.refundedBy = nil
                        book.update(t)
                    }
                }
            }
            Button("Delete", role: .destructive) { model.delete(transaction) }
        }
    }
}

extension AppModel {
    func delete(_ transaction: Transaction) {
        change("Delete Transaction") { $0.transactions.removeAll { $0.id == transaction.id } }
    }
}

struct CategoryMenu: View {
    @Environment(AppModel.self) private var model
    var selection: Category?
    var direction: Direction
    var choose: (Category?) -> Void

    var body: some View {
        Menu {
            ForEach(model.book.categories(for: direction)) { category in
                Button(category.name, systemImage: category.symbol) { choose(category) }
            }
            if selection != nil {
                Divider()
                Button("No category") { choose(nil) }
            }
        } label: {
            Text(selection?.name ?? "Choose category")
                .foregroundStyle(selection == nil ? Theme.warning : .secondary)
        }
        .menuStyle(.borderlessButton).fixedSize()
    }
}

struct GapRow: View {
    @Environment(AppModel.self) private var model
    var gap: Book.Gap

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "questionmark.circle.fill").foregroundStyle(Theme.warning)
                .frame(width: 30).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Money.format(abs(gap.difference))) \(gap.difference < 0 ? "left" : "entered") your account here with no text")
                Text("Paste the missing text, or add the difference as one transaction.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Add difference") { model.change("Add Difference") { $0.fill(gap) } }
        }
        .padding(.vertical, 6)
        .listRowBackground(Theme.warning.opacity(0.1))
    }
}
