import FinanceKit
import Foundation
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
}
