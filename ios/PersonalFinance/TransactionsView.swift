import FinanceKit
import SwiftUI

struct TransactionsView: View {
    @Environment(AppModel.self) private var model
    @State private var search = ""

    private var shown: [Transaction] {
        let search = search.trimmingCharacters(in: .whitespaces).lowercased()
        let list = model.onlyUncategorised ? model.book.needsCategory() : model.book.history().reversed()
        guard !search.isEmpty else { return list }
        return list.filter { t in
            [t.note, t.bankLabel ?? "", model.book.category(t.categoryID)?.name ?? "", Money.format(t.amount)]
                .contains { $0.lowercased().contains(search) }
        }
    }

    var body: some View {
        @Bindable var model = model
        let gaps = Dictionary(uniqueKeysWithValues: model.book.gaps().map { ($0.id, $0) })
        let days = Dictionary(grouping: shown) { Calendar.current.startOfDay(for: $0.date) }.sorted { $0.key > $1.key }
        NavigationStack {
            List {
                Picker("Show", selection: $model.onlyUncategorised) {
                    Text("All").tag(false)
                    Text("Needs a category").tag(true)
                }
                .pickerStyle(.segmented).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                ForEach(days, id: \.key) { day, transactions in
                    Section(day.formatted(.dateTime.weekday(.wide).day().month(.wide))) {
                        ForEach(transactions) { t in
                            TransactionRow(transaction: t)
                            if let gap = gaps[t.id] { GapRow(gap: gap) }
                        }
                    }
                }
            }
            .overlay {
                if days.isEmpty {
                    if !search.isEmpty {
                        ContentUnavailableView.search(text: search)
                    } else if model.onlyUncategorised {
                        ContentUnavailableView("Everything has a category", systemImage: "checkmark.circle")
                    } else {
                        ContentUnavailableView("No transactions yet", systemImage: "list.bullet")
                    }
                }
            }
            .searchable(text: $search, prompt: "Note, category or amount")
            .navigationTitle("Transactions")
            .toolbar { AddMenu() }
        }
    }
}

struct TransactionRow: View {
    @Environment(AppModel.self) private var model
    var transaction: Transaction

    var body: some View {
        let t = transaction, category = model.book.category(t.categoryID)
        HStack(spacing: 12) {
            CategoryIcon(symbol: t.isRefunded ? "arrow.uturn.backward" : category?.symbol ?? "questionmark",
                         color: category == nil && !t.isRefunded ? Theme.warning : Theme.accent)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(t.note.isEmpty ? t.bankLabel ?? category?.name ?? "Transaction" : t.note).lineLimit(1)
                    Spacer()
                    AmountText(amount: t.amount, direction: t.direction).strikethrough(t.isRefunded)
                }
                HStack {
                    if t.isRefunded {
                        Text("Returned by the bank")
                    } else {
                        Menu(category?.name ?? "Choose category") {
                            ForEach(model.book.categories(for: t.direction)) { c in
                                Button(c.name, systemImage: c.symbol) { model.setCategory(c.id, for: t.id) }
                            }
                        }
                        .foregroundStyle(category == nil ? AnyShapeStyle(Theme.warning) : AnyShapeStyle(.secondary))
                    }
                    Spacer()
                    Text(t.date.formatted(date: .omitted, time: .shortened))
                }
                .font(.callout).foregroundStyle(.secondary)
            }
        }
        .contentShape(.rect)
        .onTapGesture { model.sheet = .transaction(t) }
        .accessibilityAction(named: "Edit") { model.sheet = .transaction(t) }
        .swipeActions {
            if t.isRefunded {
                Button("Count") {
                    model.change { book in
                        var t = t
                        t.refundedBy = nil
                        book.update(t)
                    }
                }
            }
        }
    }
}

struct GapRow: View {
    @Environment(AppModel.self) private var model
    var gap: Book.Gap

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(Money.format(abs(gap.difference))) \(gap.difference < 0 ? "left" : "entered") your account here with no text")
            Button("Add the difference") { model.change { $0.fill(gap) } }.buttonStyle(.bordered)
        }
        .listRowBackground(Theme.warning.opacity(0.12))
    }
}
