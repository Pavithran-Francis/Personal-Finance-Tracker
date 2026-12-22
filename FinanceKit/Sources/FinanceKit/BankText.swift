import Foundation

/// One transaction read from a Bank of Ceylon text message.
public struct BankText: Hashable, Sendable {
    public var label: String
    public var amount: Int
    public var direction: Direction
    public var accountEnding: String
    public var balance: Int
    /// Only known when the pasted text included a line such as "Yesterday 2:31 PM".
    public var date: Date?

    public struct Result: Sendable {
        public var texts: [BankText] = []
        /// Lines that mention money but could not be read.
        public var unread: [String] = []
    }

    /// Reads any number of messages from one block of text.
    public static func read(_ text: String, now: Date = .now, calendar: Calendar = .current) -> Result {
        let message = /(?<label>[A-Za-z][A-Za-z\/ \-]*?)\s+Rs\.?\s*(?<amount>[\d,]+(?:\.\d{1,2})?)\s+(?<way>From|To)\s+A\/C\s+No\.?\s*[X*x]*(?<ending>\d+)\.?\s*Balance\s+available\s+Rs\.?\s*(?<balance>-?[\d,]+(?:\.\d{1,2})?)(?:\s*[-–—]\s*Thank\s+you\s+for\s+banking\s+with\s+BOC\.?)?/
            .ignoresCase()
        var result = Result()
        var date: Date?
        var position = text.startIndex

        func readBetween(_ part: Substring) {
            for line in part.split(whereSeparator: \.isNewline) {
                let line = line.trimmingCharacters(in: .whitespaces)
                if let found = timestamp(line, now: now, calendar: calendar) {
                    date = found
                } else if line.contains(/\bRs\b|A\/C/.ignoresCase()), !line.contains(/\bOTP\b/.ignoresCase()) {
                    result.unread.append(line)
                }
            }
        }

        for match in text.matches(of: message) {
            readBetween(text[position..<match.range.lowerBound])
            position = match.range.upperBound
            let negative = match.balance.hasPrefix("-")
            let digits = String(negative ? match.balance.dropFirst() : match.balance)
            // Money.parse rejects zero, which is a valid balance
            let balance = digits.contains(/[1-9]/) ? Money.parse(digits) : 0
            guard let amount = Money.parse(String(match.amount)), let balance else {
                result.unread.append(String(match.0))
                continue
            }
            result.texts.append(BankText(
                label: match.label.split(separator: " ").joined(separator: " "),
                amount: amount, direction: match.way.lowercased() == "to" ? .in : .out,
                accountEnding: String(match.ending), balance: negative ? -balance : balance,
                date: date))
        }
        readBetween(text[position...])
        result.texts = oldestFirst(result.texts)
        return result
    }

    /// Messages may be pasted newest first. The balances show which way round they go.
    private static func oldestFirst(_ texts: [BankText]) -> [BankText] {
        func links(_ list: [BankText]) -> Int {
            zip(list, list.dropFirst()).filter { before, after in
                before.accountEnding == after.accountEnding
                    && before.balance + (after.direction == .in ? after.amount : -after.amount) == after.balance
            }.count
        }
        let reversed = Array(texts.reversed())
        return links(reversed) > links(texts) ? reversed : texts
    }

    /// Understands the headings Messages uses: "Today 5:18 PM", "Sunday 11:00 PM" and
    /// "Mon, 14 Dec at 5:40 PM".
    static func timestamp(_ line: String, now: Date, calendar: Calendar) -> Date? {
        guard let match = line.wholeMatch(
            of: /(?<day>.+?),?\s+(?:at\s+)?(?<hour>\d{1,2})[:.](?<minute>\d{2})\s*(?<half>[AP]M)?/.ignoresCase()),
              var hour = Int(match.hour), let minute = Int(match.minute),
              let day = day(match.day.lowercased(), now: now, calendar: calendar) else { return nil }
        if let half = match.half?.lowercased() {
            guard (1...12).contains(hour) else { return nil }
            hour = hour % 12 + (half == "pm" ? 12 : 0)
        }
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)
    }

    private static func day(_ name: String, now: Date, calendar: Calendar) -> Date? {
        let today = calendar.startOfDay(for: now)
        func ago(_ days: Int) -> Date? { calendar.date(byAdding: .day, value: -days, to: today) }
        if name == "today" { return today }
        if name == "yesterday" { return ago(1) }
        let days = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
        if let day = days.firstIndex(of: name) {
            let difference = (calendar.component(.weekday, from: today) - 1 - day + 7) % 7
            return ago(difference == 0 ? 7 : difference)
        }
        let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
        guard let match = name.wholeMatch(of: /(?:[a-z]+,?\s+)?(\d{1,2})\s+([a-z]{3})[a-z]*(?:,?\s+(\d{4}))?/),
              let number = Int(match.1), let month = months.firstIndex(of: String(match.2)) else { return nil }
        func date(in year: Int) -> Date? {
            let parts = DateComponents(year: year, month: month + 1, day: number)
            guard let date = calendar.date(from: parts),
                  calendar.component(.day, from: date) == number else { return nil }
            return date
        }
        if let year = match.3 { return date(in: Int(year)!) }
        // Without a year, it is the most recent one that isn't in the future
        let year = calendar.component(.year, from: now)
        return (0...4).lazy.compactMap { date(in: year - $0) }.first { $0 <= now }
    }
}

extension Book {
    /// True if this exact message, with the same amount and balance, is already recorded.
    public func contains(_ text: BankText) -> Bool {
        guard let account = accounts.first(where: { $0.ending == text.accountEnding }) else { return false }
        return transactions.contains {
            $0.accountID == account.id && $0.amount == text.amount
                && $0.direction == text.direction && $0.balanceAfter == text.balance
        }
    }

    /// Adds messages, oldest first, creating the account the first time it is seen.
    public mutating func add(_ texts: [BankText], defaultDate: Date = .now) {
        var added = Set<UUID>()
        for text in texts {
            let account: Account
            if let known = accounts.first(where: { $0.ending == text.accountEnding }) {
                account = known
            } else {
                let change = text.direction == .in ? text.amount : -text.amount
                account = Account(name: "BOC", ending: text.accountEnding,
                                  openingBalance: text.balance - change)
                accounts.append(account)
            }
            var t = Transaction(accountID: account.id, date: text.date ?? defaultDate,
                                amount: text.amount, direction: text.direction,
                                bankLabel: text.label, balanceAfter: text.balance)
            t.categoryID = suggestedCategory(for: t)?.id
            add(t)
            added.insert(t.id)
        }
        markRefunds(shownBy: added)
    }

    /// Adds messages read straight from the Messages app and remembers how far it got.
    /// Returns how many transactions were new.
    @discardableResult
    public mutating func sync(_ messages: [(row: Int, date: Date, text: String)]) -> (added: Int, unread: [String]) {
        var new: [BankText] = [], unread: [String] = []
        for message in messages.sorted(by: { ($0.date, $0.row) < ($1.date, $1.row) }) {
            let result = BankText.read(message.text)
            unread += result.unread
            for var text in result.texts {
                text.date = message.date
                // A failed payment tried again gives the same amount and balance. One is enough.
                let isRepeat = new.contains { other in
                    var other = other
                    other.date = text.date
                    return other == text
                }
                if !contains(text) && !isRepeat { new.append(text) }
            }
        }
        add(new)
        lastMessageRow = messages.map(\.row).max().map { max($0, lastMessageRow ?? 0) } ?? lastMessageRow
        return (new.count, unread)
    }
}
