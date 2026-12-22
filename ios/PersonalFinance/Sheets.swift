import FinanceKit
import SwiftUI

struct SheetFrame<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    var title: String
    var confirm: String
    var isReady: Bool
    var save: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        NavigationStack {
            Form { content }
                .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(confirm) { save(); dismiss() }.disabled(!isReady)
                    }
                }
        }
    }
}

/// Asks first, since there is no undo on the phone.
struct DeleteButton: View {
    @Environment(\.dismiss) private var dismiss
    @State private var isAsking = false
    var perform: () -> Void

    var body: some View {
        Button("Delete", role: .destructive) { isAsking = true }
            .confirmationDialog("Delete this?", isPresented: $isAsking, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { perform(); dismiss() }
            }
    }
}

struct PasteSheet: View {
    @Environment(AppModel.self) private var model
    @State private var text = ""
    @State private var date = Date.now

    var body: some View {
        let result = BankText.read(text)
        let new = result.texts.filter { !model.book.contains($0) }
        SheetFrame(title: "Paste bank texts", confirm: "Add", isReady: !new.isEmpty, save: {
            model.change { $0.add(new, defaultDate: date) }
        }) {
            Section {
                TextField("Paste BOC messages here", text: $text, axis: .vertical).lineLimit(4...10)
                PasteButton(payloadType: String.self) { parts in
                    Task { @MainActor in text = parts.joined(separator: "\n") }
                }
            }
            if !result.texts.isEmpty {
                Section(new.count == result.texts.count ? "Found \(new.count)"
                        : "Found \(result.texts.count), \(result.texts.count - new.count) already added") {
                    ForEach(new, id: \.self) { item in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(item.label)
                                Text((item.date ?? date).short).font(.callout).foregroundStyle(.secondary)
                            }
                            Spacer()
                            AmountText(amount: item.amount, direction: item.direction)
                        }
                    }
                    if new.contains(where: { $0.date == nil }) {
                        DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: .date)
                    }
                }
            } else if !text.isEmpty {
                Text("No BOC transactions found in that text.").foregroundStyle(Theme.warning)
            }
            if let line = result.unread.first {
                Text("Could not read: \(line)").foregroundStyle(Theme.warning)
            }
        }
    }
}

struct CategoryPicker: View {
    @Environment(AppModel.self) private var model
    @Binding var selection: UUID?
    var direction: Direction

    var body: some View {
        Picker("Category", selection: $selection) {
            Text("None").tag(UUID?.none)
            ForEach(model.book.categories(for: direction)) { Text($0.name).tag(Optional($0.id)) }
        }
        .onChange(of: direction) {
            if !model.book.categories(for: direction).contains(where: { $0.id == selection }) { selection = nil }
        }
    }
}

struct DirectionPicker: View {
    @Binding var direction: Direction
    var body: some View {
        Picker("Type", selection: $direction) {
            Text("Money out").tag(Direction.out)
            Text("Money in").tag(Direction.in)
        }
        .pickerStyle(.segmented)
    }
}

struct TransactionSheet: View {
    @Environment(AppModel.self) private var model
    var editing: Transaction?
    @State private var direction = Direction.out
    @State private var amount = ""
    @State private var categoryID: UUID?
    @State private var note = ""
    @State private var date = Date.now
    @State private var accountID: UUID?

    /// The bank's own figures are fixed. Only your category, note and date can change.
    private var isFromBank: Bool { editing?.balanceAfter != nil }

    var body: some View {
        SheetFrame(title: editing == nil ? "Add transaction" : "Edit transaction",
                   confirm: editing == nil ? "Add" : "Save", isReady: Money.parse(amount) != nil, save: save) {
            Section {
                if let editing, isFromBank {
                    LabeledContent(editing.bankLabel ?? "Bank text") {
                        AmountText(amount: editing.amount, direction: editing.direction)
                    }
                    LabeledContent("Balance afterwards", value: Money.format(editing.balanceAfter ?? 0))
                } else {
                    DirectionPicker(direction: $direction)
                    LabeledContent("Amount in Rs") {
                        TextField("0.00", text: $amount).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    }
                }
            }
            Section {
                CategoryPicker(selection: $categoryID, direction: direction)
                TextField("Note (optional)", text: $note)
                DatePicker("Date", selection: $date, in: ...Date.now)
                if !isFromBank && !model.book.accounts.isEmpty {
                    Picker("Account", selection: $accountID) {
                        ForEach(model.book.accounts) { Text($0.title).tag(Optional($0.id)) }
                        if !model.book.accounts.contains(where: { $0.ending == nil }) { Text("Cash").tag(UUID?.none) }
                    }
                }
            }
            if let editing {
                DeleteButton { model.change { $0.transactions.removeAll { $0.id == editing.id } } }
            }
        }
        .onAppear {
            guard let t = editing else {
                accountID = model.book.accounts.first?.id
                return
            }
            direction = t.direction
            amount = Money.format(t.amount).replacing("Rs ", with: "")
            (categoryID, note, date, accountID) = (t.categoryID, t.note, t.date, t.accountID)
        }
    }

    private func save() {
        guard let cents = Money.parse(amount) else { return }
        model.change { book in
            let account: UUID
            if let accountID {
                account = accountID
            } else {
                let cash = Account(name: "Cash")
                book.accounts.append(cash)
                account = cash.id
            }
            var t = editing ?? Transaction(accountID: account, date: date, amount: cents, direction: direction)
            (t.accountID, t.date, t.amount, t.direction, t.categoryID) = (account, date, cents, direction, categoryID)
            t.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
            if editing == nil { book.add(t) } else { book.update(t) }
        }
    }
}

struct RecurringSheet: View {
    @Environment(AppModel.self) private var model
    var editing: Recurring?
    @State private var item = Recurring(name: "", amount: 0, direction: .out, day: 1)
    @State private var amount = ""

    var body: some View {
        SheetFrame(title: editing?.name ?? "Add bill or income", confirm: editing == nil ? "Add" : "Save",
                   isReady: Money.parse(amount) != nil && !item.name.trimmingCharacters(in: .whitespaces).isEmpty,
                   save: save) {
            Section {
                DirectionPicker(direction: $item.direction)
                TextField(item.direction == .in ? "Name, such as Salary" : "Name, such as Rent", text: $item.name)
                LabeledContent("Amount in Rs") {
                    TextField("0.00", text: $amount).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                }
                Picker("Day of the month", selection: $item.day) {
                    ForEach(1...31, id: \.self) { Text("\($0)").tag($0) }
                }
                CategoryPicker(selection: $item.categoryID, direction: item.direction)
            }
            if let editing {
                DeleteButton { model.change { $0.recurring.removeAll { $0.id == editing.id } } }
            }
        }
        .onAppear {
            guard let editing else { return }
            item = editing
            amount = Money.format(editing.amount).replacing("Rs ", with: "")
        }
    }

    private func save() {
        guard let cents = Money.parse(amount) else { return }
        item.amount = cents
        item.name = item.name.trimmingCharacters(in: .whitespaces)
        model.change { book in
            if let i = book.recurring.firstIndex(where: { $0.id == item.id }) {
                book.recurring[i] = item
            } else {
                book.recurring.append(item)
            }
        }
    }
}
