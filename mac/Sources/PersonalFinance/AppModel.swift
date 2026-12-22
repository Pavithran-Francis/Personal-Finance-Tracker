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
    case bankTexts, transaction(Transaction?), recurring(Recurring?), account(Account)

    var id: String {
        switch self {
        case .bankTexts: "texts"
        case .transaction(let t): "transaction \(t?.id.uuidString ?? "")"
        case .recurring(let r): "recurring \(r?.id.uuidString ?? "")"
        case .account(let a): "account \(a.id)"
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
    /// Limits the transactions page to those without a category.
    var onlyUncategorised = false
    @ObservationIgnored weak var undoManager: UndoManager?
    private let file: BookFile
    /// Set when the data could not be opened, so that it is never overwritten.
    private var isReadOnly = false

    /// Set PF_DATA to try the app with a different data file.
    static var defaultURL: URL {
        ProcessInfo.processInfo.environment["PF_DATA"].map { URL(filePath: $0) }
            ?? URL.applicationSupportDirectory.appending(path: "Personal Finance/book.json")
    }

    init(url: URL = AppModel.defaultURL) {
        file = BookFile(url: url)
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
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated { model.replace(with: old, name: name) }
        }
        undoManager?.setActionName(name)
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
    }
}
