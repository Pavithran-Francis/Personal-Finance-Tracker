import FinanceKit
import Foundation
import SQLite3
import Testing
@testable import PersonalFinance

@MainActor @Suite struct AppModelTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    var url: URL { folder.appending(path: "book.json") }

    func write(_ text: String, to name: String) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: name)
        try Data(text.utf8).write(to: url)
        return url
    }

    @Test func changesAreSavedAndCanBeUndone() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let model = AppModel(url: url), undo = UndoManager()
        model.undoManager = undo
        model.change("Add") { $0.accounts.append(Account(name: "Cash")) }
        #expect(AppModel(url: url).book.accounts.count == 1)
        undo.undo()
        #expect(model.book.accounts.isEmpty && AppModel(url: url).book.accounts.isEmpty)
        undo.redo()
        #expect(AppModel(url: url).book.accounts.count == 1)
    }

    @Test func importsTheOldDataFile() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let old = try write(#"{"Rent": [{"Amount": 950.0, "Transaction Type": "Expense", "Date": "2026-07-01"}]}"#, to: "old.json")
        let model = AppModel(url: url)
        model.importFile(.success(old))
        #expect(model.book.transactions.map(\.amount) == [95_000])
        #expect(model.book.category(model.book.transactions[0].categoryID)?.name == "Rent")
        model.importFile(.success(try write("nonsense", to: "bad.csv")))
        #expect(model.book.transactions.count == 1)
        #expect(model.message?.contains("could not be imported") == true)
    }

    @Test func dataFromANewerVersionIsNeverOverwritten() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        _ = try write(#"{"version": 99}"#, to: "book.json")
        let model = AppModel(url: url)
        #expect(model.message != nil)
        model.change("Add") { $0.accounts.append(Account(name: "Cash")) }
        #expect(model.book.accounts.isEmpty)
        #expect(try String(contentsOf: url, encoding: .utf8) == #"{"version": 99}"#)
    }

    // MARK: Messages

    func makeDatabase(_ rows: String) throws -> MessagesReader {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "chat.db")
        var database: OpaquePointer?
        #expect(sqlite3_open(url.path, &database) == SQLITE_OK)
        defer { sqlite3_close(database) }
        #expect(sqlite3_exec(database, """
            CREATE TABLE IF NOT EXISTS handle (ROWID INTEGER PRIMARY KEY, id TEXT);
            CREATE TABLE IF NOT EXISTS message (ROWID INTEGER PRIMARY KEY, date INTEGER, text TEXT,
                attributedBody BLOB, handle_id INTEGER, is_from_me INTEGER);
            INSERT OR IGNORE INTO handle VALUES (1, 'BOC'), (2, 'Friend');
            \(rows)
            """, nil, nil, nil) == SQLITE_OK)
        return MessagesReader(url: url)
    }

    func text(_ amount: String, _ balance: String) -> String {
        "POS/ATM Transaction Rs \(amount) From A/C No XXXXXXXXXX999. Balance available Rs \(balance) - Thank you for banking with BOC"
    }

    @Test func newTextsArriveOnTheirOwn() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let date = Int(Date.now.addingTimeInterval(-3600).timeIntervalSinceReferenceDate) * 1_000_000_000
        // The second message only has the archived form that newer versions of macOS store
        let archived = NSArchiver.archivedData(withRootObject: NSAttributedString(string: text("20.00", "970.00")))
        let hex = archived.map { String(format: "%02x", $0) }.joined()
        let reader = try makeDatabase("""
            INSERT INTO message VALUES (1, \(date), '\(text("10.00", "990.00"))', NULL, 1, 0);
            INSERT INTO message VALUES (2, \(date + 1_000_000_000), NULL, x'\(hex)', 1, 0);
            INSERT INTO message VALUES (3, \(date), '\(text("999.00", "1.00"))', NULL, 2, 0);
            """)
        let model = AppModel(url: url, reader: reader)
        model.updateFromMessages()
        #expect(model.book.history().map(\.amount) == [1_000, 2_000])
        #expect(model.book.totalBalance() == 97_000)

        let undo = UndoManager()
        model.undoManager = undo
        model.change("Add") { $0.accounts.append(Account(name: "Cash")) }
        _ = try makeDatabase("INSERT INTO message VALUES (4, \(date + 2_000_000_000), '\(text("5.00", "965.00"))', NULL, 1, 0);")
        model.updateFromMessages()
        #expect(model.book.transactions.count == 3)
        undo.undo()  // takes back the account, but keeps the text that came in afterwards
        #expect(model.book.accounts.count == 1 && model.book.transactions.count == 3)
        #expect(AppModel(url: url).book == model.book)
    }

    @Test func categoryCanBeUsedForSimilarPayments() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let model = AppModel(url: url)
        model.change("Add") { book in
            let account = Account(name: "Test")
            book.accounts = [account]
            for amount in [500, 500, 500, 700] {
                book.add(Transaction(accountID: account.id, date: .now, amount: amount, direction: .out))
            }
        }
        let food = model.book.categories[0]
        model.setCategory(food, for: model.book.transactions[0])
        #expect(model.similar?.transactions.count == 2)
        model.applyToSimilar()
        #expect(model.similar == nil)
        #expect(model.book.transactions.map { $0.categoryID == food.id } == [true, true, true, false])
    }

    @Test func missingPermissionIsReported() {
        let model = AppModel(url: url, reader: MessagesReader(url: folder.appending(path: "none.db")))
        model.updateFromMessages()
        #expect(model.sync == .needsAccess)
    }

    @Test func damagedArchivesAreIgnored() {
        let good = NSArchiver.archivedData(withRootObject: NSAttributedString(string: String(repeating: "é", count: 300)))
        #expect(MessagesReader.text(inAttributedBody: good) == String(repeating: "é", count: 300))
        for length in 0..<min(good.count, 200) {
            #expect(MessagesReader.text(inAttributedBody: good.prefix(length)) == nil)
        }
    }
}
