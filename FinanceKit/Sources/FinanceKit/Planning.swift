import Foundation

/// The sums behind the forecast and the overspending warnings. No AI is involved here.
public struct Planner: Sendable {
    public let book: Book
    public let now: Date
    public let calendar: Calendar
    let today: Date

    public init(book: Book, now: Date = .now, calendar: Calendar = .current) {
        self.book = book
        self.now = now
        self.calendar = calendar
        today = calendar.startOfDay(for: now)
    }

    func day(_ offset: Int, from date: Date) -> Date {
        calendar.date(byAdding: .day, value: offset, to: date)!
    }

    func days(from start: Date, to end: Date) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: start),
                                to: calendar.startOfDay(for: end)).day!
    }

    public var month: DateInterval { calendar.dateInterval(of: .month, for: now)! }

    // MARK: This month

    public func spending(in interval: DateInterval) -> [Transaction] {
        book.transactions.filter {
            $0.direction == .out && !book.isTransfer($0) && !$0.isRefunded
                && $0.date >= interval.start && $0.date < interval.end
        }
    }

    public var spentThisMonth: Int { spending(in: month).reduce(0) { $0 + $1.amount } }

    public var incomeThisMonth: Int {
        book.transactions.filter {
            $0.direction == .in && !book.isTransfer($0)
                && $0.date >= month.start && $0.date < month.end
        }.reduce(0) { $0 + $1.amount }
    }

    /// What was spent by this point last month, or nil if records don't go back that far.
    public var spentByNowLastMonth: Int? {
        let start = calendar.date(byAdding: .month, value: -1, to: month.start)!
        guard let first = book.history().first, first.date < day(3, from: start) else { return nil }
        let end = min(calendar.date(byAdding: .month, value: -1, to: now)!, month.start)
        return spending(in: DateInterval(start: start, end: end)).reduce(0) { $0 + $1.amount }
    }

    public func spendingByCategory(in interval: DateInterval) -> [(category: Category?, amount: Int)] {
        Dictionary(grouping: spending(in: interval)) { book.category($0.categoryID) }
            .map { (category: $0.key, amount: $0.value.reduce(0) { $0 + $1.amount }) }
            .sorted { ($0.amount, $1.category?.name ?? "") > ($1.amount, $0.category?.name ?? "") }
    }

    // MARK: Recurring items

    public struct Due: Identifiable, Hashable, Sendable {
        public var item: Recurring
        public var date: Date
        public var id: String { "\(item.id)-\(date.timeIntervalSince1970)" }
        public var signed: Int { item.direction == .in ? item.amount : -item.amount }
    }

    static let matchDays = 5

    func occurrences(from start: Date, through end: Date) -> [Due] {
        var found: [Due] = []
        var cursor = calendar.dateInterval(of: .month, for: start)!.start
        while cursor <= end {
            let length = calendar.range(of: .day, in: .month, for: cursor)!.count
            for item in book.recurring {
                let date = day(min(max(item.day, 1), length) - 1, from: cursor)
                if date >= calendar.startOfDay(for: start), date <= end {
                    found.append(Due(item: item, date: date))
                }
            }
            cursor = calendar.date(byAdding: .month, value: 1, to: cursor)!
        }
        return found.sorted { ($0.date, $0.item.name) < ($1.date, $1.item.name) }
    }

    /// Pairs each due item with the payment that settled it: about the same amount and date.
    func settle(_ due: [Due]) -> (paid: Set<UUID>, unpaid: [Due]) {
        var paid = Set<UUID>()
        var unpaid: [Due] = []
        for item in due {
            let match = book.transactions.filter {
                !paid.contains($0.id) && !$0.isRefunded && $0.direction == item.item.direction && $0.date <= now
                    && ($0.categoryID == nil || item.item.categoryID == nil
                        || $0.categoryID == item.item.categoryID)
                    && abs($0.amount - item.item.amount) * 100 <= item.item.amount * 15
                    && abs(days(from: item.date, to: $0.date)) <= Self.matchDays
            }.min { abs($0.amount - item.item.amount) < abs($1.amount - item.item.amount) }
            if let match { paid.insert(match.id) } else { unpaid.append(item) }
        }
        return (paid, unpaid)
    }

    /// Unpaid items through a date. Anything a few days late is treated as due today.
    public func upcoming(through end: Date) -> [Due] {
        settle(occurrences(from: day(-Self.matchDays, from: today), through: end)).unpaid
            .map { Due(item: $0.item, date: max($0.date, today)) }
    }

    // MARK: Forecast

    public struct Point: Identifiable, Hashable, Sendable {
        public var date: Date
        public var expected, low, high: Int
        public var id: Date { date }
    }

    public struct Forecast: Sendable {
        /// From today to the end date.
        public var points: [Point]
        /// Typical day-to-day spending, leaving out recurring items.
        public var dailySpending: Int
        public var historyDays: Int
        public var end: Point { points.last! }
        /// The first day the balance is expected to be below zero.
        public var runsOut: Date? { points.first { $0.expected < 0 }?.date }
    }

    /// The end of this month, or of next month when this one is nearly over.
    public var horizon: Date {
        let end = day(-1, from: month.end)
        if days(from: today, to: end) >= 10 { return end }
        let next = calendar.dateInterval(of: .month, for: month.end)!
        return day(-1, from: next.end)
    }

    static let minimumHistory = 7

    /// Full days of records before today, up to 90.
    public var historyDays: Int {
        guard let first = book.history().first else { return 0 }
        return max(0, min(90, days(from: first.date, to: today)))
    }

    /// Nil until there is a week of history to learn from.
    ///
    /// Expected balance = balance now + salary and other recurring income - bills - usual daily
    /// spending. The range covers about 8 in 10 outcomes if spending keeps varying as it has.
    public func forecast() -> Forecast? {
        let count = historyDays
        guard count >= Self.minimumHistory else { return nil }
        let start = day(-count, from: today)
        let paid = settle(occurrences(from: day(-Self.matchDays, from: start), through: today)).paid
        var perDay = [Double](repeating: 0, count: count)
        for t in spending(in: DateInterval(start: start, end: today)) where !paid.contains(t.id) {
            perDay[days(from: start, to: t.date)] += Double(t.amount)
        }
        let mean = perDay.reduce(0, +) / Double(count)
        let variance = perDay.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(count - 1)

        let due = upcoming(through: horizon)
        let balance = Double(book.totalBalance(at: now))
        let points = (0...days(from: today, to: horizon)).map { offset in
            let date = day(offset, from: today)
            let planned = due.filter { $0.date <= date && offset > 0 }.reduce(0) { $0 + $1.signed }
            let expected = balance + Double(planned) - mean * Double(offset)
            // The second part allows for the average itself being uncertain with little history
            let n = Double(offset)
            let spread = 1.28 * (variance * (n + n * n / Double(count))).squareRoot()
            return Point(date: date, expected: Int(expected.rounded()),
                         low: Int((expected - spread).rounded()),
                         high: Int((expected + spread).rounded()))
        }
        return Forecast(points: points, dailySpending: Int(mean.rounded()), historyDays: count)
    }

    public struct Allowance: Sendable {
        public var perDay: Int
        /// The day the money has to last until.
        public var until: Date
        /// The income that arrives on that date, if there is one.
        public var income: Recurring?
        public var billsBefore: Int
    }

    /// The most you can spend every day without running out before any payday in the next
    /// two months. Looking past the next payday matters: rent is often due just after it.
    ///
    /// Pass an amount to see what would be left after spending it today.
    public func allowance(afterSpending extra: Int = 0) -> Allowance? {
        guard !book.accounts.isEmpty else { return nil }
        let due = upcoming(through: day(62, from: today))
        func allowance(until end: Date, income: Recurring?) -> Allowance {
            let before = due.filter { $0.date < end }
            let bills = before.filter { $0.item.direction == .out }.reduce(0) { $0 + $1.item.amount }
            let left = before.reduce(book.totalBalance(at: now) - extra) { $0 + $1.signed }
            return Allowance(perDay: max(0, left / max(1, days(from: today, to: end))),
                             until: end, income: income, billsBefore: bills)
        }
        return due.filter { $0.item.direction == .in && $0.date > today }
            .map { allowance(until: $0.date, income: $0.item) }
            .min { $0.perDay < $1.perDay }
            ?? allowance(until: day(1, from: horizon), income: nil)
    }

    // MARK: Budgets

    public struct BudgetStatus: Identifiable, Sendable {
        public enum State: Sendable { case fine, headingOver, over }
        public var category: Category
        public var limit, spent, projected: Int
        public var state: State
        public var id: UUID { category.id }
        public var left: Int { limit - spent }
    }

    public func budgets() -> [BudgetStatus] {
        let lastDay = day(-1, from: month.end)
        let (paid, unpaid) = settle(occurrences(from: month.start, through: lastDay))
        let elapsed = days(from: month.start, to: today) + 1
        let length = days(from: month.start, to: month.end)
        return book.categories.compactMap { category in
            guard let limit = category.monthlyLimit, limit > 0 else { return nil }
            let items = spending(in: month).filter { $0.categoryID == category.id }
            let spent = items.reduce(0) { $0 + $1.amount }
            // Rent is paid once, so only day-to-day spending is scaled up to a full month
            let dayToDay = items.filter { !paid.contains($0.id) }.reduce(0) { $0 + $1.amount }
            let bills = unpaid.filter { $0.item.direction == .out && $0.item.categoryID == category.id }
                .reduce(0) { $0 + $1.item.amount }
            // The first few days say too little about the rest of the month
            let pace = elapsed >= 5 ? dayToDay * length / elapsed : dayToDay
            let projected = spent - dayToDay + bills + pace
            return BudgetStatus(category: category, limit: limit, spent: spent, projected: projected,
                                state: spent > limit ? .over : projected > limit ? .headingOver : .fine)
        }
    }

    // MARK: Facts for the language model

    /// Amounts written as "Rs 40,000", "40000", "40k" or "1.5 lakh". Small bare numbers are ignored,
    /// since they are more likely to be dates or counts.
    static func amounts(in question: String) -> [Int] {
        question.matches(of: /(Rs\.?\s*|LKR\s*)?(\d[\d,]*(?:\.\d{1,2})?)\s*(k|lakhs?)?\b/.ignoresCase()).compactMap {
            guard let cents = Money.parse(String($0.2)) else { return nil }
            let unit = $0.3?.lowercased()
            let scaled = cents * (unit == "k" ? 1_000 : unit == nil ? 1 : 100_000)
            let isYear = $0.1 == nil && unit == nil && (190_000...210_000).contains(cents)
            return ($0.1 != nil || unit != nil || cents >= 10_000) && !isYear ? scaled : nil
        }
    }

    /// Finished figures in plain words, so the model explains numbers and never works them out.
    /// Any amount in the question is treated as something you are thinking of buying today.
    public func facts(for question: String = "") -> String {
        func date(_ d: Date) -> String {
            d.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, calendar: calendar,
                                         timeZone: calendar.timeZone))
        }
        let forecast = forecast(), allowance = allowance()
        var lines = ["Today is \(date(now))."]
        if let forecast, let allowance {
            lines.append(forecast.dailySpending <= allowance.perDay
                ? "Overall verdict: doing fine. Usual spending of \(Money.format(forecast.dailySpending)) a day is within the safe \(Money.format(allowance.perDay)) a day."
                : "Overall verdict: spending too fast. Usual spending of \(Money.format(forecast.dailySpending)) a day is above the safe \(Money.format(allowance.perDay)) a day.")
        }
        for price in Self.amounts(in: question) {
            guard let after = self.allowance(afterSpending: price) else { continue }
            let cost = Money.format(price)
            if price > book.totalBalance(at: now) {
                lines.append("Buying verdict for \(cost): no, it is more than the current balance.")
            } else if let usual = forecast?.dailySpending {
                lines.append("Buying verdict for \(cost): \(after.perDay >= usual ? "affordable" : "not affordable without cutting back"). Afterwards \(Money.format(after.perDay)) a day would be safe to spend until \(date(after.until)), and usual spending is \(Money.format(usual)) a day.")
            } else {
                lines.append("Buying \(cost) would leave \(Money.format(after.perDay)) a day until \(date(after.until)). There is not enough history to say if that is enough.")
            }
        }
        lines += ["Current balance: \(Money.format(book.totalBalance(at: now))).",
                     "Income this month: \(Money.format(incomeThisMonth)).",
                     "Spent this month: \(Money.format(spentThisMonth))."]
        if let last = spentByNowLastMonth {
            let change = spentThisMonth - last
            lines.append("That is \(Money.format(abs(change))) \(change >= 0 ? "more" : "less") "
                         + "than by this day last month.")
        }
        for row in spendingByCategory(in: month).prefix(8) {
            lines.append("Spent on \(row.category?.name ?? "uncategorised items") this month: \(Money.format(row.amount)).")
        }
        for b in budgets() {
            switch b.state {
            case .over:
                lines.append("\(b.category.name) budget of \(Money.format(b.limit)) is overspent by \(Money.format(-b.left)).")
            case .headingOver:
                lines.append("\(b.category.name) budget of \(Money.format(b.limit)) has \(Money.format(b.left)) left, but at this pace it will reach \(Money.format(b.projected)).")
            case .fine:
                lines.append("\(b.category.name) budget of \(Money.format(b.limit)) has \(Money.format(b.left)) left and is on track.")
            }
        }
        if let a = allowance {
            lines.append("Safe to spend: \(Money.format(a.perDay)) a day until \(date(a.until))\(a.income.map { ", when \($0.name) is due" } ?? "").")
        }
        for due in upcoming(through: horizon).prefix(8) {
            lines.append("\(due.item.direction == .in ? "Expected income" : "Upcoming bill"): \(due.item.name), \(Money.format(due.item.amount)) on \(date(due.date)).")
        }
        if let f = forecast {
            lines.append("Predicted balance on \(date(f.end.date)): \(Money.format(f.end.expected)), likely between \(Money.format(f.end.low)) and \(Money.format(f.end.high)).")
            lines.append("Usual day-to-day spending: \(Money.format(f.dailySpending)) a day.")
            if let out = f.runsOut { lines.append("At this rate the money runs out around \(date(out)).") }
        } else {
            lines.append("There is not enough history yet to predict the balance.")
        }
        return lines.joined(separator: "\n")
    }
}
