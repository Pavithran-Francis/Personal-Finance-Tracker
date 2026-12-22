import Foundation
import Testing
@testable import FinanceKit

// Every amount and account number here is made up.
let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Asia/Colombo")!
    return c
}()

func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

let now = at(2026, 6, 16)  // a Tuesday

func text(_ label: String, _ amount: String, _ way: String, _ balance: String) -> String {
    "\(label) Rs \(amount) \(way) A/C No XXXXXXXXXX999. Balance available Rs \(balance) - Thank you for banking with BOC"
}

let messages = """
Sunday 11:00 PM
\(text("CEFT Transfer Debit", "1000.00", "From", "9000.00"))
\(text("POS/ATM Transaction", "250.50", "From", "8749.50"))
Yesterday 5:18 PM
\(text("Transfer Credit", "500.00", "To", "9249.50"))
"""

@Suite struct MoneyTests {
    @Test(arguments: [("700", 70000), ("1,200.5", 120050), ("Rs 0.05", 5), ("LKR 10", 1000)])
    func reads(text: String, cents: Int) { #expect(Money.parse(text) == cents) }

    @Test(arguments: ["", "0", "-5", "1,5", "nan", "1.234", "12a", "9999999999999"])
    func rejects(text: String) { #expect(Money.parse(text) == nil) }

    @Test func formats() {
        #expect(Money.format(3_402_462) == "Rs 34,024.62")
        #expect(Money.format(-5) == "−Rs 0.05")
    }
}

@Suite struct BankTextTests {
    @Test func readsMessagesAndTimes() {
        let result = BankText.read(messages, now: now, calendar: calendar)
        #expect(result.unread.isEmpty)
        #expect(result.texts.map(\.amount) == [100_000, 25_050, 50_000])
        #expect(result.texts.map(\.direction) == [.out, .out, .in])
        #expect(result.texts.map(\.balance) == [900_000, 874_950, 924_950])
        #expect(result.texts.map(\.label) == ["CEFT Transfer Debit", "POS/ATM Transaction", "Transfer Credit"])
        #expect(result.texts.allSatisfy { $0.accountEnding == "999" })
        #expect(result.texts.map(\.date) == [at(2026, 6, 14, 23), at(2026, 6, 14, 23), at(2026, 6, 15, 17, 18)])
    }

    @Test func messagesWrappedOrRunTogether() {
        let wrapped = messages.replacing(" Balance", with: "\nBalance")
        #expect(BankText.read(wrapped, now: now, calendar: calendar).texts.count == 3)
        let joined = text("POS/ATM Transaction", "1.00", "From", "0.00") + " "
            + text("Transfer Credit", "2.00", "To", "2.00")
        #expect(BankText.read(joined).texts.map(\.label) == ["POS/ATM Transaction", "Transfer Credit"])
    }

    @Test func newestFirstIsTurnedAround() {
        let backwards = [text("Transfer Credit", "500.00", "To", "9249.50"),
                         text("POS/ATM Transaction", "250.50", "From", "8749.50"),
                         text("CEFT Transfer Debit", "1000.00", "From", "9000.00")].joined(separator: "\n")
        #expect(BankText.read(backwards).texts.map(\.amount) == [100_000, 25_050, 50_000])
    }

    @Test(arguments: ["POS/ATM Transaction", "CEFT Transfer Debit", "Online Transfer Debit", "Transfer Debit",
                      "Transfer Credit", "Online Transfer Credit", "Transfer Credit S/A", "No Book Deposit S/A"])
    func everyLabelSeenSoFar(label: String) {
        let way = label.contains("Credit") || label.contains("Deposit") ? "To" : "From"
        let texts = BankText.read(text(label, "10.00", way, "90.00")).texts
        #expect(texts.map(\.label) == [label])
        #expect(texts.map(\.direction) == [way == "To" ? .in : .out])
    }

    @Test func olderDateHeadings() {
        func date(_ line: String) -> Date? { BankText.timestamp(line, now: now, calendar: calendar) }
        #expect(date("Mon, 1 Jun at 5:40 PM") == at(2026, 6, 1, 17, 40))
        #expect(date("Thu, 25 Dec at 12:05 AM") == at(2025, 12, 25, 0, 5))  // last year
        #expect(date("3 Feb 2024 at 09:30") == at(2024, 2, 3, 9, 30))
        #expect(date("Mon, 31 Feb at 5:40 PM") == nil)
        #expect(date("Balance at 5:40 PM") == nil)
    }

    @Test func noticesAreIgnored() {
        let notice = "Dear Customer, a service will be discontinued from 01.02.2027. Please use other channels."
        let result = BankText.read(notice + "\nYour OTP for Rs 50.00 is 1234\n" + messages)
        #expect(result.unread.isEmpty && result.texts.count == 3)
    }

    @Test func reportsWhatItCannotRead() {
        let result = BankText.read("Your OTP is 1234\nCheque deposit of Rs 500 pending\n" + messages)
        #expect(result.unread == ["Cheque deposit of Rs 500 pending"])
        #expect(result.texts.count == 3)
    }
}

@Suite struct BookTests {
    func imported() -> Book {
        var book = Book()
        book.add(BankText.read(messages, now: now, calendar: calendar).texts, defaultDate: now)
        return book
    }

    @Test func importSetsBalanceAndSpotsRepeats() {
        let book = imported()
        #expect(book.accounts.map(\.ending) == ["999"])
        #expect(book.accounts[0].openingBalance == 1_000_000)
        #expect(book.totalBalance(at: now) == 924_950)
        #expect(book.gaps().isEmpty)
        #expect(BankText.read(messages).texts.allSatisfy(book.contains))
    }

    @Test func missingMessageIsFoundAndFilled() {
        var book = imported()
        book.add(BankText.read(text("POS/ATM Transaction", "100.00", "From", "8849.50")).texts, defaultDate: now)
        #expect(book.gaps().map(\.difference) == [-30_000])
        book.fill(book.gaps()[0])
        #expect(book.gaps().isEmpty)
        #expect(book.totalBalance(at: now) == 884_950)
        #expect(book.needsCategory(now: now).contains { $0.amount == 30_000 && $0.direction == .out })
    }

    @Test func failedPaymentsAreNotSpending() {
        // Two attempts fail and are returned without a text. The third goes through.
        var book = Book()
        book.add(BankText.read([text("POS/ATM Transaction", "10.00", "From", "1000.00"),
                                text("POS/ATM Transaction", "90.00", "From", "910.00"),
                                text("POS/ATM Transaction", "80.00", "From", "920.00"),
                                text("POS/ATM Transaction", "70.00", "From", "930.00")].joined(separator: "\n")).texts,
                 defaultDate: now)
        #expect(book.history().map(\.isRefunded) == [false, true, true, false])
        #expect(book.gaps().isEmpty)
        #expect(book.totalBalance(at: now) == 93_000)
        #expect(Planner(book: book, now: now, calendar: calendar).spentThisMonth == 8_000)
    }

    @Test func refundSeenAfterAnotherPayment() {
        var book = Book()
        book.add(BankText.read([text("POS/ATM Transaction", "90.00", "From", "910.00"),
                                text("POS/ATM Transaction", "10.00", "From", "900.00"),
                                text("POS/ATM Transaction", "20.00", "From", "970.00")].joined(separator: "\n")).texts,
                 defaultDate: now)
        #expect(book.history().map(\.isRefunded) == [true, false, false])
        #expect(book.gaps().isEmpty)
    }

    @Test func syncAddsEachMessageOnce() {
        var book = imported()
        let old = text("Transfer Credit", "500.00", "To", "9249.50")
        let new = text("POS/ATM Transaction", "49.50", "From", "9200.00")
        let messages = [(row: 8, date: now, text: new), (row: 7, date: at(2026, 6, 15), text: old), (row: 9, date: now, text: new)]
        #expect(book.sync(messages).added == 1)
        #expect(book.lastMessageRow == 9)
        #expect(book.totalBalance(at: now) == 920_000)
        #expect(book.sync(messages).added == 0)
        #expect(book.sync([]).added == 0 && book.lastMessageRow == 9)
    }

    @Test func textsArrivingInAnyOrder() {
        let texts = [text("POS/ATM Transaction", "10.00", "From", "990.00"),
                     text("POS/ATM Transaction", "10.00", "From", "980.00"),
                     text("Transfer Credit", "500.00", "To", "1480.00")]
        for order in [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]] {
            var book = Book()
            for (i, n) in order.enumerated() {
                #expect(book.receive(texts[n], at: now.addingTimeInterval(Double(i))).added.count == 1)
            }
            #expect(book.gaps().isEmpty, "\(order)")
            #expect(book.totalBalance(at: now.addingTimeInterval(9)) == 148_000, "\(order)")
            #expect(!book.transactions.contains { $0.isRefunded }, "\(order)")
            #expect(book.receive(texts[0], at: now).added.isEmpty)
        }
    }

    @Test func receivedTextsShowReturnedPayments() {
        var book = Book()
        for (i, message) in [text("POS/ATM Transaction", "90.00", "From", "910.00"),
                             text("POS/ATM Transaction", "80.00", "From", "920.00")].enumerated() {
            _ = book.receive(message, at: now.addingTimeInterval(Double(i) * 60))
        }
        #expect(book.history().map(\.isRefunded) == [true, false])
        #expect(book.receive("Your cheque for Rs 5 is late", at: now).unread.count == 1)
    }

    @Test func suggestsFromPastChoices() {
        var book = imported()
        let food = book.categories[0], id = book.accounts[0].id
        var similar = Transaction(accountID: id, date: now, amount: 50_000, direction: .out, bankLabel: "POS/ATM Transaction")
        #expect(book.suggestedCategory(for: similar) == nil)
        for amount in [48_000, 50_500, 52_000] {
            book.add(Transaction(accountID: id, date: now, amount: amount, direction: .out,
                                 categoryID: food.id, bankLabel: "POS/ATM Transaction"))
        }
        #expect(book.suggestedCategory(for: similar) == food)
        similar.amount = 900_000
        #expect(book.suggestedCategory(for: similar) == nil)
    }
}

@Suite struct PlannerTests {
    /// 30 days of spending Rs 100 a day, with Rs 10,000 left.
    func steady() -> Book {
        var book = Book()
        let account = Account(name: "Test", openingBalance: 1_300_000)
        book.accounts = [account]
        for offset in 1...30 {
            book.add(Transaction(accountID: account.id, date: calendar.date(byAdding: .day, value: -offset, to: now)!,
                                 amount: 10_000, direction: .out, categoryID: book.categories[0].id))
        }
        return book
    }

    func planner(_ book: Book, _ date: Date = now) -> Planner { Planner(book: book, now: date, calendar: calendar) }

    @Test func forecastOfSteadySpendingIsExact() throws {
        let forecast = try #require(planner(steady()).forecast())
        #expect(forecast.points.first?.expected == 1_000_000)
        #expect(forecast.end.date == calendar.startOfDay(for: at(2026, 6, 30)))
        #expect(forecast.end.expected == 1_000_000 - 14 * 10_000)
        #expect(forecast.end.low == forecast.end.high)
    }

    @Test func forecastIncludesBillsAndIncomeOnce() throws {
        var book = steady()
        book.recurring = [Recurring(name: "Rent", amount: 500_000, direction: .out, day: 20),
                          Recurring(name: "Salary", amount: 2_000_000, direction: .in, day: 25)]
        #expect(try #require(planner(book).forecast()).end.expected == 1_000_000 - 140_000 + 1_500_000)
        // Paying the rent early must not count it twice
        book.add(Transaction(accountID: book.accounts[0].id, date: now, amount: 500_000, direction: .out))
        let after = try #require(planner(book).forecast())
        #expect(after.end.expected == 500_000 - 140_000 + 2_000_000)
        #expect(after.dailySpending == 10_000)
    }

    @Test func needsAWeekOfHistory() {
        var book = steady()
        book.transactions = book.transactions.filter { $0.date > at(2026, 6, 12) }
        #expect(planner(book).forecast() == nil)
        #expect(planner(Book()).forecast() == nil)
        #expect(planner(Book()).allowance() == nil)
    }

    @Test func horizonMovesOnLateInTheMonth() {
        #expect(planner(steady(), at(2026, 6, 25)).horizon == calendar.startOfDay(for: at(2026, 7, 31)))
    }

    @Test func allowanceSetsBillsAside() throws {
        var book = steady()
        book.recurring = [Recurring(name: "Rent", amount: 100_000, direction: .out, day: 20),
                          Recurring(name: "Salary", amount: 2_000_000, direction: .in, day: 25)]
        let allowance = try #require(planner(book).allowance())
        // To 25 June: (10,000 - 1,000) / 9 = 1,000 a day. To 25 July: (10,000 + 20,000 - 2,000) / 39.
        #expect(allowance.perDay == 2_800_000 / 39)
        #expect(allowance.until == calendar.startOfDay(for: at(2026, 7, 25)))
        #expect(allowance.income?.name == "Salary")
        #expect(allowance.billsBefore == 200_000)
    }

    @Test func allowanceDoesNotSpendNextMonthsRent() throws {
        var book = steady()
        book.recurring = [Recurring(name: "Salary", amount: 2_000_000, direction: .in, day: 17),
                          Recurring(name: "Rent", amount: 1_900_000, direction: .out, day: 20)]
        // Tomorrow is payday, but spending all Rs 10,000 today would leave the rent short
        #expect(try #require(planner(book).allowance()).perDay == 1_200_000 / 62)
    }

    @Test func allowanceWithoutIncomeLastsToTheHorizon() throws {
        #expect(try #require(planner(steady()).allowance()).perDay == 1_000_000 / 15)
    }

    @Test func buyingVerdicts() {
        let planner = planner(steady())  // Rs 10,000 for 15 days, usually spending Rs 100 a day
        #expect(planner.facts(for: "Can I afford Rs 5,000?").contains("Rs 5,000.00: affordable"))
        #expect(planner.facts(for: "a 9.5k bag?").contains("Rs 9,500.00: not affordable"))
        #expect(planner.facts(for: "1 lakh trip").contains("Rs 100,000.00: no"))
        #expect(!planner.facts(for: "How was 2026, or the last 30 days?").contains("Buying"))
    }

    @Test func madeUpAmountsAreNoticed() {
        let facts = planner(steady()).facts()
        #expect(facts.contains("Rs 10,000.00"))
        #expect(Assistant.unknownAmounts(in: "You have Rs 10,000 left.", facts: facts).isEmpty)
        #expect(Assistant.unknownAmounts(in: "You have Rs 10,000.00 and Rs 77.", facts: facts) == ["77"])
    }

    @Test func shortMonthsUseTheirLastDay() {
        var book = Book()
        book.recurring = [Recurring(name: "Rent", amount: 1, direction: .out, day: 31)]
        let due = planner(book, at(2026, 2, 1)).occurrences(from: at(2026, 2, 1), through: at(2026, 3, 31, 0))
        #expect(due.map(\.date) == [calendar.startOfDay(for: at(2026, 2, 28)), calendar.startOfDay(for: at(2026, 3, 31))])
    }

    @Test func budgetWarnings() {
        var book = steady()  // 15 days of June, Rs 1,500 spent
        for (limit, state) in [(140_000, Planner.BudgetStatus.State.over), (200_000, .headingOver), (400_000, .fine)] {
            book.categories[0].monthlyLimit = limit
            let status = planner(book).budgets()[0]
            #expect(status.spent == 150_000)
            #expect(status.projected == 281_250)
            #expect(status.state == state)
        }
    }

    @Test func rentDoesNotLookLikeOverspending() {
        var book = Book()
        let account = Account(name: "Test", openingBalance: 5_000_000), rent = book.categories[4]
        book.accounts = [account]
        book.categories[4].monthlyLimit = 1_000_000
        book.recurring = [Recurring(name: "Rent", amount: 1_000_000, direction: .out, day: 1, categoryID: rent.id)]
        book.add(Transaction(accountID: account.id, date: at(2026, 6, 1), amount: 1_000_000,
                             direction: .out, categoryID: rent.id))
        #expect(planner(book).budgets()[0].state == .fine)
    }

    @Test func ownTransfersAreNotSpending() {
        var book = steady()
        let before = planner(book).spentThisMonth
        book.add(Transaction(accountID: book.accounts[0].id, date: now, amount: 99_900, direction: .out,
                             categoryID: book.categories.first { $0.kind == .transfer }!.id))
        #expect(planner(book).spentThisMonth == before)
    }
}

@Suite struct FileTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

    @Test func savesAndLoads() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = BookFile(url: folder.appending(path: "book.json"))
        #expect(try file.load().book.transactions.isEmpty)
        var book = Book()
        book.add(BankText.read(messages, now: now, calendar: calendar).texts, defaultDate: now)
        try file.save(book)
        let loaded = try file.load()
        #expect(loaded.book == book && loaded.warning == nil)
        var copy = book
        copy.lastMessageRow = 5
        let decoded = try BookFile.decode(try BookFile.encode(copy))
        #expect(decoded == book)
    }

    @Test func damagedFileIsKept() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "book.json")
        try Data("{broken".utf8).write(to: url)
        #expect(try BookFile(url: url).load().warning != nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 2)
        try Data(#"{"version": 99}"#.utf8).write(to: url)
        #expect(throws: BookFile.Failure.self) { try BookFile(url: url).load() }
    }

    @Test func readsPythonVersionData() throws {
        let old = #"{"Rent": [{"Amount": 950.1, "Transaction Type": "Expense", "Date": "2026-06-01"}, {"Amount": 1, "Transaction Type": "Expense", "Date": "2026-13-45"}]}"#
        let result = try Exchange.read(Data(old.utf8), calendar: calendar)
        #expect(result.rows == [.init(category: "Rent", amount: 95_010, direction: .out, date: at(2026, 6, 1))])
        #expect(result.skipped == 1)
    }

    @Test func csvRoundTrip() throws {
        var book = Book()
        let rows = [Exchange.Row(category: "Tea, \"Coffee\"", amount: 5, direction: .out, date: at(2026, 6, 1)),
                    Exchange.Row(category: "Salary", amount: 100_000, direction: .in, date: at(2026, 6, 2))]
        book.add(rows, to: Account(name: "Cash"))
        #expect(book.categories.count == Category.defaults.count + 1)
        let result = try Exchange.read(Data(Exchange.csv(book, calendar: calendar).utf8), calendar: calendar)
        #expect(result.rows == rows && result.skipped == 0)
        #expect(throws: Exchange.Failure.self) { try Exchange.read(Data("a,b\n1,2".utf8)) }
    }
}
