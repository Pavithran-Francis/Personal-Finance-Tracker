import FinanceKit
import SwiftUI

@main
struct PersonalFinanceApp: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        WindowGroup {
            RootView().environment(AppModel.shared).tint(Theme.accent)
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // Set here, not in a view, because a tap on a notification can launch the app
        UNUserNotificationCenter.current().delegate = Notifications.shared
        return true
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.tab) {
            Tab("Home", systemImage: "house", value: .home) { HomeView() }
            Tab("Transactions", systemImage: "list.bullet", value: .transactions) { TransactionsView() }
                .badge(model.book.needsCategory().count)
            Tab("Plan", systemImage: "gauge.with.needle", value: .plan) { PlanView() }
            Tab("Ask", systemImage: "sparkles", value: .ask) { AskView() }
        }
        .sheet(item: $model.sheet) { sheet in
            switch sheet {
            case .paste: PasteSheet()
            case .transaction(let t): TransactionSheet(editing: t)
            case .recurring(let r): RecurringSheet(editing: r)
            case .settings: SettingsSheet()
            }
        }
        .alert("Personal Finance", isPresented: Binding(
            get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
        } message: {
            Text(model.message ?? "")
        }
    }
}
