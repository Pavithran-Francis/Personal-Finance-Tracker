import Foundation

/// Reading files from the Python version or a spreadsheet, and writing CSV.
public enum Exchange {
    public struct Row: Hashable, Sendable {
        public var category: String
        public var amount: Int
        public var direction: Direction
        public var date: Date
    }

    public struct Failure: LocalizedError {
        public var errorDescription: String?
    }

    static func date(_ text: String, _ calendar: Calendar) -> Date? {
        guard let match = text.trimmingCharacters(in: .whitespaces)
            .wholeMatch(of: /(\d{4})[-\/.](\d{1,2})[-\/.](\d{1,2})/) else { return nil }
        let parts = DateComponents(year: Int(match.1), month: Int(match.2), day: Int(match.3), hour: 12)
        guard let date = calendar.date(from: parts),
              calendar.dateComponents([.year, .month, .day], from: date)
                == DateComponents(year: parts.year, month: parts.month, day: parts.day) else { return nil }
        return date
    }

    static func row(category: String, amount: String, type: String, date text: String,
                    calendar: Calendar) -> Row? {
        let category = category.trimmingCharacters(in: .whitespaces)
        guard !category.isEmpty, let amount = Money.parse(amount), let date = date(text, calendar),
              let direction = ["income": Direction.in, "expense": .out][
                type.trimmingCharacters(in: .whitespaces).lowercased()] else { return nil }
        return Row(category: category, amount: amount, direction: direction, date: date)
    }

    /// Returns the rows that could be read, and how many could not.
    public static func read(_ data: Data, calendar: Calendar = .current) throws -> (rows: [Row], skipped: Int) {
        if let old = try? JSONSerialization.jsonObject(with: data) as? [String: [[String: Any]]] {
            let rows = old.sorted { $0.key < $1.key }.flatMap { category, records in
                records.map { record -> Row? in
                    guard let amount = record["Amount"] as? NSNumber else { return nil }
                    return row(category: category,
                               amount: String(format: "%.2f", amount.doubleValue),
                               type: record["Transaction Type"] as? String ?? "",
                               date: record["Date"] as? String ?? "", calendar: calendar)
                }
            }
            return (rows.compactMap { $0 }, rows.filter { $0 == nil }.count)
        }
        guard var text = String(data: data, encoding: .utf8) else {
            throw Failure(errorDescription: "This file isn't a CSV or a Personal Finance Tracker data file.")
        }
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
        let lines = parseCSV(text)
        let header = (lines.first ?? []).map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        guard let category = header.firstIndex(of: "category"), let amount = header.firstIndex(of: "amount"),
              let type = header.firstIndex(where: { $0 == "transaction type" || $0 == "type" }),
              let date = header.firstIndex(of: "date") else {
            throw Failure(errorDescription: "The first line needs the headings Category, Amount, Type and Date.")
        }
        let rows = lines.dropFirst().map { fields in
            fields.count < header.count ? nil
                : row(category: fields[category], amount: fields[amount], type: fields[type],
                      date: fields[date], calendar: calendar)
        }
        return (rows.compactMap { $0 }, rows.filter { $0 == nil }.count)
    }

    static func parseCSV(_ text: String) -> [[String]] {
        var lines: [[String]] = [], fields: [String] = [], field = "", quoted = false
        func endLine() {
            fields.append(field)
            if fields.contains(where: { !$0.isEmpty }) { lines.append(fields) }
            fields = []
            field = ""
        }
        var i = text.startIndex
        while i < text.endIndex {
            let c = text[i], next = text.index(after: i)
            if quoted {
                if c == "\"", next < text.endIndex, text[next] == "\"" {
                    field.append(c)
                    i = text.index(after: next)
                    continue
                }
                if c == "\"" { quoted = false } else { field.append(c) }
            } else if c == "\"" {
                quoted = true
            } else if c == "," {
                fields.append(field)
                field = ""
            } else if c.isNewline {
                endLine()
            } else {
                field.append(c)
            }
            i = next
        }
        endLine()
        return lines
    }

    public static func csv(_ book: Book, calendar: Calendar = .current) -> String {
        func quote(_ text: String) -> String {
            text.contains { $0 == "," || $0 == "\"" || $0.isNewline }
                ? "\"" + text.replacing("\"", with: "\"\"") + "\"" : text
        }
        let lines = book.history().map { t in
            let day = calendar.dateComponents([.year, .month, .day], from: t.date)
            return [book.category(t.categoryID)?.name ?? "Uncategorised",
                    String(format: "%d.%02d", t.amount / 100, t.amount % 100),
                    t.direction == .in ? "Income" : "Expense",
                    String(format: "%04d-%02d-%02d", day.year!, day.month!, day.day!),
                    book.account(t.accountID)?.name ?? "", t.note].map(quote).joined(separator: ",")
        }
        return (["Category,Amount,Transaction Type,Date,Account,Note"] + lines).joined(separator: "\r\n") + "\r\n"
    }
}

extension Book {
    /// Adds rows to an account, creating any categories that don't exist yet.
    public mutating func add(_ rows: [Exchange.Row], to account: Account) {
        if !accounts.contains(account) { accounts.append(account) }
        for row in rows.sorted(by: { $0.date < $1.date }) {
            var id: UUID?
            if row.category.lowercased() != "uncategorised" {
                if let known = categories.first(where: { $0.name.lowercased() == row.category.lowercased() }) {
                    id = known.id
                } else {
                    let new = Category(name: row.category, symbol: "tag")
                    categories.append(new)
                    id = new.id
                }
            }
            add(Transaction(accountID: account.id, date: row.date, amount: row.amount,
                            direction: row.direction, categoryID: id))
        }
    }
}
