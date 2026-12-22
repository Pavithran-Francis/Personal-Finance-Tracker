import FinanceKit
import UserNotifications

/// Says when spending is running over, and asks what each new payment was for.
@MainActor
final class Notifications: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifications()
    private var center: UNUserNotificationCenter { .current() }
    private nonisolated static let transactionKey = "transaction"

    func requestPermission() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func report(added: [Transaction], unread: [String], before: Planner, after: Planner) async {
        for t in added where t.categoryID == nil && !t.isRefunded { await askCategory(t, book: after.book) }

        let earlier = Dictionary(uniqueKeysWithValues: before.budgets().map { ($0.id, $0.state) })
        for budget in after.budgets() where budget.state != .fine && budget.state != earlier[budget.id] {
            await send(budget.state == .over ? "\(budget.category.name) is over budget" : "\(budget.category.name) is heading over budget",
                       "\(budget.message) of \(Money.format(budget.limit, decimals: false)) this month.",
                       id: "budget \(budget.id)")
        }
        if let date = after.forecast()?.runsOut, before.forecast()?.runsOut == nil {
            await send("Your money may run out", "At your usual pace, your balance reaches zero around \(date.short).", id: "runs out")
        }
        if let line = unread.first {
            await send("A bank text was not understood", line, id: "unread")
        }
    }

    private func askCategory(_ t: Transaction, book: Book) async {
        // The categories used most, since a notification only has room for a few buttons
        let uses = Dictionary(grouping: book.transactions.filter { $0.direction == t.direction }, by: \.categoryID)
            .mapValues(\.count)
        let choices = book.categories(for: t.direction)
            .filter { t.direction == .out || $0.kind == .income }
            .enumerated().sorted { (uses[$1.element.id] ?? 0, $0.offset) < (uses[$0.element.id] ?? 0, $1.offset) }
            .prefix(4).map(\.element)
        let kind = "category \(choices.map(\.id.uuidString).joined(separator: " "))"
        var known = await center.notificationCategories()
        known.insert(UNNotificationCategory(
            identifier: kind,
            actions: choices.map { UNNotificationAction(identifier: $0.id.uuidString, title: $0.name) },
            intentIdentifiers: []))
        center.setNotificationCategories(known)
        await send(t.direction == .out ? "\(Money.format(t.amount)) spent" : "\(Money.format(t.amount)) received",
                   "What was it for? Hold to choose.", id: t.id.uuidString, category: kind,
                   info: [Self.transactionKey: t.id.uuidString])
    }

    private func send(_ title: String, _ body: String, id: String, category: String = "",
                      info: [String: String] = [:]) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.categoryIdentifier = category
        content.userInfo = info
        content.sound = .default
        try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse) async {
        let transaction = (response.notification.request.content.userInfo[Self.transactionKey] as? String)
            .flatMap(UUID.init)
        let category = UUID(uuidString: response.actionIdentifier)
        await MainActor.run {
            let model = AppModel.shared
            if let transaction, let category {
                model.setCategory(category, for: transaction)
            } else if transaction != nil {
                model.onlyUncategorised = true
                model.tab = .transactions
            }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }
}
