import Foundation

public enum Direction: String, Codable, Sendable, CaseIterable {
    case out, `in`
}

public struct Account: Codable, Identifiable, Hashable, Sendable {
    public var id = UUID()
    public var name: String
    /// The last digits shown in bank texts, such as "074". Nil for cash.
    public var ending: String?
    /// The balance before the first transaction. Bank texts replace it with the real one.
    public var openingBalance: Int

    public init(name: String, ending: String? = nil, openingBalance: Int = 0) {
        self.name = name
        self.ending = ending
        self.openingBalance = openingBalance
    }
}

public struct Category: Codable, Identifiable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case spending, income
        /// Moving money between your own accounts is neither spending nor income.
        case transfer
    }

    public var id = UUID()
    public var name: String
    public var symbol: String
    public var monthlyLimit: Int?
    public var kind: Kind

    public init(name: String, symbol: String, kind: Kind = .spending) {
        self.name = name
        self.symbol = symbol
        self.kind = kind
    }

    public static var defaults: [Category] {
        [("Groceries", "basket"), ("Eating out", "fork.knife"), ("Transport", "bus"),
         ("Bills", "bolt"), ("Rent", "house"), ("Shopping", "bag"), ("Health", "cross.case"),
         ("Education", "book"), ("Fun", "ticket"), ("Family", "person.2"), ("Other", "square.grid.2x2")]
            .map { Category(name: $0.0, symbol: $0.1) }
            + [Category(name: "Salary", symbol: "briefcase", kind: .income),
               Category(name: "Other income", symbol: "arrow.down.circle", kind: .income),
               Category(name: "Own transfer", symbol: "arrow.left.arrow.right", kind: .transfer)]
    }
}

public struct Transaction: Codable, Identifiable, Hashable, Sendable {
    public var id = UUID()
    public var accountID: UUID
    public var date: Date
    /// Keeps transactions with the same time in the order they happened.
    public var order = 0
    public var amount: Int
    public var direction: Direction
    public var categoryID: UUID?
    public var note = ""
    /// How the bank described it, such as "CEFT Transfer Debit".
    public var bankLabel: String?
    /// The balance the bank reported straight afterwards.
    public var balanceAfter: Int?
    /// Set when the bank quietly gave the money back: the transaction whose balance showed it.
    public var refundedBy: UUID?

    public var isRefunded: Bool { refundedBy != nil }
    public var signed: Int { direction == .in ? amount : -amount }

    public init(accountID: UUID, date: Date, amount: Int, direction: Direction,
                categoryID: UUID? = nil, note: String = "", bankLabel: String? = nil,
                balanceAfter: Int? = nil) {
        self.accountID = accountID
        self.date = date
        self.amount = amount
        self.direction = direction
        self.categoryID = categoryID
        self.note = note
        self.bankLabel = bankLabel
        self.balanceAfter = balanceAfter
    }
}

/// Something that happens every month, such as rent or a salary.
public struct Recurring: Codable, Identifiable, Hashable, Sendable {
    public var id = UUID()
    public var name: String
    public var amount: Int
    public var direction: Direction
    public var day: Int
    public var categoryID: UUID?

    public init(name: String, amount: Int, direction: Direction, day: Int, categoryID: UUID? = nil) {
        self.name = name
        self.amount = amount
        self.direction = direction
        self.day = day
        self.categoryID = categoryID
    }
}

/// Everything the app knows. A plain value, so undo is just keeping the previous copy.
public struct Book: Codable, Equatable, Sendable {
    public static let currentVersion = 1
    public var version = Book.currentVersion
    public var accounts: [Account] = []
    public var categories: [Category] = Category.defaults
    public var transactions: [Transaction] = []
    public var recurring: [Recurring] = []
    /// The last row read from the Messages app, so each message is only considered once.
    public var lastMessageRow: Int?

    public init() {}

    public func category(_ id: UUID?) -> Category? { categories.first { $0.id == id } }
    public func account(_ id: UUID) -> Account? { accounts.first { $0.id == id } }

    public func isTransfer(_ t: Transaction) -> Bool { category(t.categoryID)?.kind == .transfer }

    /// Income categories are only offered for money coming in.
    public func categories(for direction: Direction) -> [Category] {
        categories.filter { direction == .in || $0.kind != .income }
    }

    /// Oldest first.
    public func history(of account: UUID? = nil) -> [Transaction] {
        transactions.filter { account == nil || $0.accountID == account }
            .sorted { ($0.date, $0.order) < ($1.date, $1.order) }
    }

    public mutating func add(_ transaction: Transaction) {
        var transaction = transaction
        transaction.order = (transactions.map(\.order).max() ?? 0) + 1
        transactions.append(transaction)
    }

    public mutating func update(_ transaction: Transaction) {
        guard let i = transactions.firstIndex(where: { $0.id == transaction.id }) else { return }
        transactions[i] = transaction
    }

    // MARK: Balances

    /// Starts from the last balance the bank reported, then applies anything newer.
    public func balance(of account: Account, at now: Date = .now) -> Int {
        history(of: account.id).filter { $0.date <= now }
            .reduce(account.openingBalance) { $1.balanceAfter ?? ($0 + $1.signed) }
    }

    public func totalBalance(at now: Date = .now) -> Int {
        accounts.reduce(0) { $0 + balance(of: $1, at: now) }
    }

    public struct Gap: Identifiable, Hashable, Sendable {
        /// The transaction whose balance does not follow from the one before it.
        public var id: UUID
        public var accountID: UUID
        public var date: Date
        /// Negative if money left the account without a record here.
        public var difference: Int
    }

    /// Places where the bank's balance jumped by more than the transactions explain.
    public func gaps() -> [Gap] {
        let refunds = transactions.reduce(into: [UUID: Int]()) { total, t in
            if let id = t.refundedBy { total[id, default: 0] -= t.signed }
        }
        return accounts.flatMap { account in
            var running: Int?
            var found: [Gap] = []
            for t in history(of: account.id) {
                running = running.map { $0 + (refunds[t.id] ?? 0) }
                if let known = running, let reported = t.balanceAfter, known + t.signed != reported {
                    found.append(Gap(id: t.id, accountID: account.id, date: t.date,
                                     difference: reported - known - t.signed))
                }
                running = t.balanceAfter ?? running.map { $0 + t.signed }
            }
            return found
        }
    }

    /// Records the missing money as one uncategorised transaction just before the gap.
    public mutating func fill(_ gap: Gap) {
        guard gap.difference != 0, let next = transactions.first(where: { $0.id == gap.id }) else { return }
        for i in transactions.indices where transactions[i].order >= next.order {
            transactions[i].order += 1
        }
        var missing = Transaction(accountID: gap.accountID, date: next.date,
                                  amount: abs(gap.difference),
                                  direction: gap.difference > 0 ? .in : .out,
                                  note: "Missing from bank texts")
        missing.order = next.order
        transactions.append(missing)
    }

    /// BOC sends no text when a failed payment is returned; the next balance is just higher.
    /// If the rise equals a recent payment, that payment is marked as refunded.
    public mutating func markRefunds(shownBy ids: Set<UUID>) {
        for gap in gaps() where ids.contains(gap.id) && gap.difference > 0 {
            let history = history(of: gap.accountID)
            guard let end = history.firstIndex(where: { $0.id == gap.id }) else { continue }
            let recent = history[..<end].suffix(10).filter {
                $0.direction == .out && !$0.isRefunded && gap.date.timeIntervalSince($0.date) < 14 * 86_400
            }
            if var payment = recent.last(where: { $0.amount == gap.difference }) {
                payment.refundedBy = gap.id
                update(payment)
            }
        }
    }

    // MARK: Categories

    /// Newest first. Older ones are left alone, so a long history is not a long to-do list.
    public func needsCategory(now: Date = .now) -> [Transaction] {
        history().reversed().filter {
            category($0.categoryID) == nil && !$0.isRefunded && $0.date > now.addingTimeInterval(-31 * 86_400)
        }
    }

    /// Others of the same kind and amount that have no category, such as a daily bus fare.
    public func uncategorisedLike(_ t: Transaction) -> [Transaction] {
        transactions.filter {
            $0.id != t.id && $0.amount == t.amount && $0.direction == t.direction
                && $0.bankLabel == t.bankLabel && !$0.isRefunded && category($0.categoryID) == nil
        }
    }

    /// The category you chose before for the same note, or for payments like this one.
    public func suggestedCategory(for t: Transaction) -> Category? {
        let past = transactions.filter {
            $0.id != t.id && $0.direction == t.direction && category($0.categoryID) != nil
        }
        func favourite(_ matches: [Transaction], atLeast minimum: Int) -> Category? {
            let counts = Dictionary(grouping: matches, by: \.categoryID).mapValues(\.count)
            guard let best = counts.max(by: { $0.value < $1.value }), best.value >= minimum,
                  best.value * 2 > matches.count else { return nil }
            return category(best.key ?? nil)
        }
        let note = t.note.lowercased().trimmingCharacters(in: .whitespaces)
        if !note.isEmpty, let match = favourite(past.filter { $0.note.lowercased() == note }, atLeast: 1) {
            return match
        }
        let sameKind = past.filter { $0.bankLabel == t.bankLabel }
        return favourite(sameKind.filter { $0.amount == t.amount }, atLeast: 1)
            ?? favourite(sameKind.filter { abs($0.amount - t.amount) * 5 <= t.amount }, atLeast: 3)
    }
}
