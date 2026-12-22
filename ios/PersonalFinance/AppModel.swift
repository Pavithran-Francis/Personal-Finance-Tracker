import FinanceKit
import SwiftUI

enum AppTab: Hashable { case home, transactions, plan, ask }

enum Sheet: Identifiable {
    case paste, settings, transaction(Transaction?), recurring(Recurring?)

    var id: String {
        switch self {
        case .paste: "paste"
        case .settings: "settings"
        case .transaction(let t): "transaction \(t?.id.uuidString ?? "")"
        case .recurring(let r): "recurring \(r?.id.uuidString ?? "")"
        }
    }
}

/// One copy is shared by the screens, the Shortcuts action and the notification buttons,
/// so none of them can overwrite what another has just saved.
@MainActor @Observable
final class AppModel {
    static let shared = AppModel()

    private(set) var book = Book()
    var tab = AppTab.home
    var sheet: Sheet?
    var message: String?
    var onlyUncategorised = false
    /// When the Shortcuts automation last delivered a text.
    private(set) var lastReceived = UserDefaults.standard.object(forKey: "lastReceived") as? Date
    private let file: BookFile
    /// Set when the data could not be opened, so that it is never overwritten.
    private var isReadOnly = false

    init(url: URL = .applicationSupportDirectory.appending(path: "book.json")) {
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

    /// Every change goes through here, so the screen never shows something that wasn't saved.
    @discardableResult
    func change(_ edit: (inout Book) -> Void) -> Bool {
        var new = book
        edit(&new)
        guard new != book else { return true }
        do {
            try save(new)
            return true
        } catch {
            message = "That change was not saved.\n\n\(error.localizedDescription)"
            return false
        }
    }

    private func save(_ new: Book) throws {
        guard !isReadOnly else { throw Failure.readOnly }
        try file.save(new)
        book = new
    }

    enum Failure: LocalizedError {
        case readOnly
        var errorDescription: String? { "Your saved data could not be opened." }
    }

    func setCategory(_ id: UUID?, for transactionID: UUID) {
        change { book in
            guard var t = book.transactions.first(where: { $0.id == transactionID }) else { return }
            t.categoryID = id
            book.update(t)
        }
    }

    /// Called by the Shortcuts automation, usually while the app is in the background.
    func receive(_ text: String, at date: Date = .now) async throws {
        let before = planner
        var new = book
        let result = new.receive(text, at: date)
        try save(new)
        lastReceived = date
        UserDefaults.standard.set(date, forKey: "lastReceived")
        await Notifications.shared.report(added: result.added, unread: result.unread, before: before, after: planner)
    }

    func replace(withCopyAt url: URL) {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let copy = try BookFile.decode(Data(contentsOf: url))
            if change({ $0 = copy }) { message = "Copied \(copy.transactions.count) transactions from your Mac." }
        } catch {
            message = "That file could not be used. On your Mac, choose File > Save Copy for iPhone.\n\n\(error.localizedDescription)"
        }
    }
}
