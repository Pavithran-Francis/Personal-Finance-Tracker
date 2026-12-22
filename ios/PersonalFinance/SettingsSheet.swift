import FinanceKit
import SwiftUI
import UserNotifications

struct SettingsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var notifications: UNAuthorizationStatus?
    @State private var isImporting = false
    @State private var copy: URL?

    // As in Shortcuts on iOS 27
    private let steps = [
        "Open Shortcuts, go to Automation and tap +. Then tap Edit.",
        "Tap Automation, then Message.",
        "Tap Sender and change it to Message. After contains, enter: banking with BOC",
        "Search for the action Add Bank Text and add it.",
        "Tap the action's Message, then Select Variable, and choose the Message below the first box.",
        "Tap that Message again and choose Content.",
    ]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(steps.indices, id: \.self) { i in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text("\(i + 1)").fontWeight(.semibold).foregroundStyle(Theme.accent)
                            Text(steps[i]).textSelection(.enabled)
                        }
                    }
                    Button("Open Shortcuts") { openURL(URL(string: "shortcuts://")!) }
                } header: {
                    Text("Automatic updates")
                } footer: {
                    if let date = model.lastReceived {
                        Label("Last text received \(date.formatted(date: .abbreviated, time: .shortened))",
                              systemImage: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                    } else {
                        Text("No text has arrived this way yet. iPhone apps can't read Messages, so Shortcuts passes each BOC text on.")
                    }
                }
                Section {
                    switch notifications {
                    case .authorized: Label("On", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                    case .denied:
                        Button("Turn on in Settings") { openURL(URL(string: UIApplication.openNotificationSettingsURLString)!) }
                    default:
                        Button("Turn on notifications") {
                            Task {
                                _ = await Notifications.shared.requestPermission()
                                await readStatus()
                            }
                        }
                    }
                } header: {
                    Text("Notifications")
                } footer: {
                    Text("Warns you when you're overspending, and lets you choose a category as each payment arrives.")
                }
                Section {
                    Button("Choose the copy from your Mac") { isImporting = true }
                } header: {
                    Text("Bring data from your Mac")
                } footer: {
                    Text("In the Mac app, choose File > Save Copy for iPhone and AirDrop it here. This replaces what is on this iPhone. Later changes don't sync.")
                }
            }
            .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task { await readStatus() }
            .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { result in
                guard case .success(let url) = result else { return }
                if model.book.accounts.isEmpty { use(url) } else { copy = url }
            }
            .confirmationDialog("Replace the data on this iPhone?", isPresented: Binding(
                get: { copy != nil }, set: { if !$0 { copy = nil } }), titleVisibility: .visible, presenting: copy) { url in
                Button("Replace", role: .destructive) { use(url) }
            } message: { _ in
                Text("Transactions, categories and budgets here are replaced by the copy.")
            }
        }
    }

    private func use(_ url: URL) {
        dismiss()
        model.replace(withCopyAt: url)
    }

    private func readStatus() async {
        notifications = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }
}
