import FinanceKit
import SwiftUI

enum Page: String, CaseIterable, Identifiable {
    case home, transactions, budgets, recurring, ask
    var id: Self { self }

    var title: String {
        switch self {
        case .home: "Home"
        case .transactions: "Transactions"
        case .budgets: "Budgets"
        case .recurring: "Bills & Income"
        case .ask: "Ask"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house"
        case .transactions: "list.bullet"
        case .budgets: "gauge.with.needle"
        case .recurring: "calendar"
        case .ask: "sparkles"
        }
    }
}

enum Sheet: Identifiable {
    case bankTexts, transaction(Transaction?), recurring(Recurring?), account(Account), messages

    var id: String {
        switch self {
        case .bankTexts: "texts"
        case .transaction(let t): "transaction \(t?.id.uuidString ?? "")"
        case .recurring(let r): "recurring \(r?.id.uuidString ?? "")"
        case .account(let a): "account \(a.id)"
        case .messages: "messages"
        }
    }
}

@MainActor @Observable
final class AppModel {
    private(set) var book = Book()
    var page = Page.home
    var sheet: Sheet?
    var message: String?
    var isImporting = false
    var isExporting = false
    var isCopying = false
    /// Limits the transactions page to those without a category.
    var onlyUncategorised = false
    @ObservationIgnored weak var undoManager: UndoManager?

    enum SyncState: Equatable { case off, waiting, needsAccess, updated(Date), failed(String) }
    private(set) var sync = SyncState.off
    /// Texts from BOC that mention money but have a format the app doesn't know.
    var unknownTexts: [String] = []
    /// After choosing a category: others just like it that could have the same one.
    var similar: (category: Category, transactions: [Transaction])?
    private let reader: MessagesReader
    private let file: BookFile
    /// Set when the data could not be opened, so that it is never overwritten.
    private var isReadOnly = false

    /// Set PF_DATA to try the app with a different data file.
    static var defaultURL: URL {
        ProcessInfo.processInfo.environment["PF_DATA"].map { URL(filePath: $0) }
            ?? URL.applicationSupportDirectory.appending(path: "Personal Finance/book.json")
    }

    init(url: URL = AppModel.defaultURL, reader: MessagesReader = MessagesReader()) {
        file = BookFile(url: url)
        self.reader = reader
        do {
            let loaded = try file.load()
            book = loaded.book
            message = loaded.warning
        } catch {
            isReadOnly = true
            message = "Your data could not be opened, so nothing will be saved.\n\n\(error.localizedDescription)"
        }
    }

    var planner: Planner { Planner(book: book) }

    /// Every change goes through here, so it is always saved and can always be undone.
    func change(_ name: String, _ edit: (inout Book) -> Void) {
        var new = book
        edit(&new)
        replace(with: new, name: name)
    }

    private func replace(with new: Book, name: String) {
        guard new != book else { return }
        guard !isReadOnly else {
            message = "Your data could not be opened, so changes can't be saved."
            return
        }
        do {
            try file.save(new)
        } catch {
            message = "That change was not saved.\n\n\(error.localizedDescription)"
            return
        }
        let old = book
        book = new
        similar = nil
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated { model.undo(to: old, from: new, name: name) }
        }
        undoManager?.setActionName(name)
    }

    /// Texts may have arrived since the change, so they are carried over to the restored copy.
    private func undo(to old: Book, from changed: Book, name: String) {
        var restored = old
        let known = Set(changed.transactions.map(\.id))
        restored.transactions += book.transactions.filter { !known.contains($0.id) }
        for account in book.accounts where !changed.accounts.contains(where: { $0.id == account.id }) {
            restored.accounts.append(account)
        }
        restored.lastMessageRow = book.lastMessageRow
        replace(with: restored, name: name)
    }

    // MARK: Messages

    /// Kept in preferences rather than the book, since it is about this Mac.
    static let syncKey = "readsMessages"

    func startSync() {
        UserDefaults.standard.set(true, forKey: Self.syncKey)
        sync = .waiting
        updateFromMessages()
    }

    func stopSync() {
        UserDefaults.standard.set(false, forKey: Self.syncKey)
        sync = .off
    }

    /// Checks for new texts every few seconds for as long as the app is open.
    func keepUpdated() async {
        guard UserDefaults.standard.bool(forKey: Self.syncKey) else { return }
        if sync == .off { sync = .waiting }
        while !Task.isCancelled && sync != .off {
            updateFromMessages()
            try? await Task.sleep(for: .seconds(10))
        }
    }

    func updateFromMessages() {
        guard !isReadOnly else { return }
        do {
            let messages = try reader.messages(after: book.lastMessageRow ?? 0)
            if !messages.isEmpty {
                var new = book
                let result = new.sync(messages)
                // Saved without an undo step: undoing would only skip these texts for good
                try file.save(new)
                book = new
                unknownTexts += result.unread
            }
            sync = .updated(.now)
        } catch MessagesReader.Failure.noAccess {
            sync = .needsAccess
        } catch {
            sync = .failed(error.localizedDescription)
        }
    }

    func importFile(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let isScoped = url.startAccessingSecurityScopedResource()
            defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
            let (rows, skipped) = try Exchange.read(Data(contentsOf: url))
            guard !rows.isEmpty else {
                message = "There were no transactions to import in that file."
                return
            }
            // Kept apart from bank accounts, whose balances come from the bank
            change("Import") { book in
                let account = book.accounts.first { $0.ending == nil && $0.name == "Imported" }
                book.add(rows, to: account ?? Account(name: "Imported"))
            }
            page = .transactions
            onlyUncategorised = false
            message = "Imported \(rows.count) transactions."
                + (skipped > 0 ? " \(skipped) could not be read and were left out." : "")
        } catch {
            message = "That file could not be imported.\n\n\(error.localizedDescription)"
        }
    }

    func setCategory(_ category: Category?, for transaction: Transaction) {
        change("Change Category") { book in
            var t = transaction
            t.categoryID = category?.id
            book.update(t)
        }
        let others = book.uncategorisedLike(transaction)
        similar = category.flatMap { others.isEmpty ? nil : ($0, others) }
    }

    func applyToSimilar() {
        guard let similar else { return }
        change("Change Categories") { book in
            for var t in similar.transactions {
                t.categoryID = similar.category.id
                book.update(t)
            }
        }
        self.similar = nil
    }
}
