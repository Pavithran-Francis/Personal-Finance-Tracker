import FinanceKit
import SwiftUI

/// The title, content and buttons shared by every sheet.
struct SheetFrame<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    var title: String
    var confirm: String
    var isReady: Bool
    var delete: (() -> Void)?
    var save: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.system(.title2, design: .rounded, weight: .semibold))
                .padding([.horizontal, .top], 22).padding(.bottom, 4)
            content
            HStack {
                if let delete {
                    Button("Delete", role: .destructive) { delete(); dismiss() }
                }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(confirm) { save(); dismiss() }
                    .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).disabled(!isReady)
            }
            .padding(20)
        }
    }
}

struct BankTextSheet: View {
    @Environment(AppModel.self) private var model
    @State private var text = ""
    @State private var date = Date.now
    @State private var excluded: Set<Int> = []

    var body: some View {
        let result = BankText.read(text)
        let chosen = result.texts.indices.filter { !excluded.contains($0) }
        SheetFrame(title: "Add bank texts",
                   confirm: chosen.isEmpty ? "Add" : "Add \(chosen.count)",
                   isReady: !chosen.isEmpty, save: { add(chosen.map { result.texts[$0] }) }) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Select your BOC messages, copy them, and paste them here. Several at once is fine.")
                    .foregroundStyle(.secondary)
                TextEditor(text: $text)
                    .font(.body).scrollContentBackground(.hidden).padding(8)
                    .background(.background.secondary, in: .rect(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator))
                    .frame(height: result.texts.isEmpty ? 220 : 90)
                    .overlay {
                        if text.isEmpty {
                            PasteButton(payloadType: String.self) { parts in
                                Task { @MainActor in text = parts.joined(separator: "\n") }
                            }
                            .controlSize(.large)
                        }
                    }
                if !result.texts.isEmpty { preview(result.texts) }
                if !result.unread.isEmpty {
                    Label("\(result.unread.count) \(result.unread.count == 1 ? "line" : "lines") could not be read: \(result.unread[0])",
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Theme.warning).lineLimit(2)
                } else if !text.isEmpty && result.texts.isEmpty {
                    Label("No BOC transactions found in that text.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Theme.warning)
                }
            }
            .padding(.horizontal, 22)
        }
        .frame(width: 600)
        .onChange(of: text, initial: true) {
            #if DEBUG
            if text.isEmpty, let sample = Snapshots.pastedText { text = sample }
            #endif
            let texts = BankText.read(text).texts
            // Leave out repeats, both within the paste and of what is already saved
            excluded = Set(texts.indices.filter { i in
                var copy = texts[i]
                copy.date = nil
                return model.book.contains(texts[i]) || texts[..<i].contains { other in
                    var other = other
                    other.date = nil
                    return other == copy
                }
            })
        }
    }

    private func preview(_ texts: [BankText]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(texts.indices, id: \.self) { i in
                        Toggle(isOn: Binding(get: { !excluded.contains(i) },
                                             set: { if $0 { excluded.remove(i) } else { excluded.insert(i) } })) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(texts[i].label)
                                    Text(model.book.contains(texts[i]) ? "Already added"
                                         : "\((texts[i].date ?? date).short) · Balance \(Money.format(texts[i].balance))")
                                        .font(.callout).foregroundStyle(.secondary)
                                }
                                Spacer()
                                AmountText(amount: texts[i].amount, direction: texts[i].direction)
                            }
                            .padding(.leading, 6)
                        }
                        .padding(.vertical, 7)
                        Divider()
                    }
                }
                .padding(.trailing, 12)
            }
            .frame(height: min(CGFloat(texts.count) * 52, 270))
            if texts.contains(where: { $0.date == nil }) {
                DatePicker("Date for messages without one", selection: $date, in: ...Date.now,
                           displayedComponents: .date)
            }
        }
    }

    private func add(_ texts: [BankText]) {
        model.change("Add Bank Texts") { $0.add(texts, defaultDate: date) }
        if !model.book.needsCategory().isEmpty {
            model.onlyUncategorised = true
            model.page = .transactions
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

struct CategoryPicker: View {
    @Environment(AppModel.self) private var model
    @Binding var selection: UUID?
    var direction: Direction
    var body: some View {
        Picker("Category", selection: $selection) {
            Text("None").tag(UUID?.none)
            ForEach(model.book.categories(for: direction)) { Label($0.name, systemImage: $0.symbol).tag(Optional($0.id)) }
        }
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

    /// The bank's own figures are fixed. Only your category and note can change.
    private var isFromBank: Bool { editing?.balanceAfter != nil }

    var body: some View {
        SheetFrame(title: editing == nil ? "Add transaction" : "Edit transaction",
                   confirm: editing == nil ? "Add" : "Save", isReady: Money.parse(amount) != nil,
                   delete: editing.map { t in { model.delete(t) } }, save: save) {
            Form {
                if let editing, isFromBank {
                    LabeledContent(editing.bankLabel ?? "Bank text") {
                        AmountText(amount: editing.amount, direction: editing.direction)
                    }
                    LabeledContent("Balance afterwards", value: Money.format(editing.balanceAfter ?? 0))
                } else {
                    DirectionPicker(direction: $direction)
                    TextField("Amount in Rs", text: $amount, prompt: Text("0.00"))
                }
                CategoryPicker(selection: $categoryID, direction: direction)
                TextField("Note", text: $note, prompt: Text("Optional"))
                DatePicker("Date", selection: $date, in: ...Date.now)
                if !isFromBank && !model.book.accounts.isEmpty {
                    Picker("Account", selection: $accountID) {
                        ForEach(model.book.accounts) { Text($0.title).tag(Optional($0.id)) }
                        if !model.book.accounts.contains(where: { $0.ending == nil }) {
                            Text("Cash").tag(UUID?.none)
                        }
                    }
                }
            }
            .formStyle(.grouped).scrollDisabled(true).fixedSize(horizontal: false, vertical: true)
        }
        .onChange(of: direction) {
            if !model.book.categories(for: direction).contains(where: { $0.id == categoryID }) { categoryID = nil }
        }
        .frame(width: 460)
        .onAppear {
            guard let t = editing else {
                accountID = model.book.accounts.first?.id
                return
            }
            direction = t.direction
            amount = Money.format(t.amount).replacing("Rs ", with: "")
            categoryID = t.categoryID
            note = t.note
            date = t.date
            accountID = t.accountID
        }
    }

    private func save() {
        guard let cents = Money.parse(amount) else { return }
        model.change(editing == nil ? "Add Transaction" : "Edit Transaction") { book in
            var account = accountID
            if account == nil {
                let cash = Account(name: "Cash")
                book.accounts.append(cash)
                account = cash.id
            }
            var t = editing ?? Transaction(accountID: account!, date: date, amount: cents, direction: direction)
            t.accountID = account!
            t.date = date
            t.amount = cents
            t.direction = direction
            t.categoryID = categoryID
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
        SheetFrame(title: editing == nil ? "Add bill or income" : "Edit \(editing!.name)",
                   confirm: editing == nil ? "Add" : "Save",
                   isReady: Money.parse(amount) != nil && !item.name.trimmingCharacters(in: .whitespaces).isEmpty,
                   delete: editing.map { old in
                       { model.change("Delete Item") { $0.recurring.removeAll { $0.id == old.id } } }
                   }, save: save) {
            Form {
                DirectionPicker(direction: $item.direction)
                TextField("Name", text: $item.name, prompt: Text(item.direction == .in ? "Salary" : "Rent"))
                TextField("Amount in Rs", text: $amount, prompt: Text("0.00"))
                Picker("Day of the month", selection: $item.day) {
                    ForEach(1...31, id: \.self) { Text("\($0)").tag($0) }
                }
                CategoryPicker(selection: $item.categoryID, direction: item.direction)
            }
            .formStyle(.grouped).scrollDisabled(true).fixedSize(horizontal: false, vertical: true)
        }
        .onChange(of: item.direction) {
            if !model.book.categories(for: item.direction).contains(where: { $0.id == item.categoryID }) { item.categoryID = nil }
        }
        .frame(width: 440)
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
        model.change(editing == nil ? "Add Item" : "Edit Item") { book in
            if let i = book.recurring.firstIndex(where: { $0.id == item.id }) {
                book.recurring[i] = item
            } else {
                book.recurring.append(item)
            }
        }
    }
}

struct AccountSheet: View {
    @Environment(AppModel.self) private var model
    var account: Account
    @State private var name = ""

    var body: some View {
        SheetFrame(title: account.title, confirm: "Save",
                   isReady: !name.trimmingCharacters(in: .whitespaces).isEmpty, save: {
            model.change("Rename Account") { book in
                guard let i = book.accounts.firstIndex(where: { $0.id == account.id }) else { return }
                book.accounts[i].name = name.trimmingCharacters(in: .whitespaces)
            }
        }) {
            Form { TextField("Name", text: $name) }
                .formStyle(.grouped).scrollDisabled(true).fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: 380)
        .onAppear { name = account.name }
    }
}
