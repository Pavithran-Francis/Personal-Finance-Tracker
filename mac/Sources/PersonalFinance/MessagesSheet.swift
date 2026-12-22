import FinanceKit
import SwiftUI

/// Turns automatic updating on, and helps with the permission macOS asks for.
struct MessagesSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Update from Messages").font(.system(.title2, design: .rounded, weight: .semibold))
            switch model.sync {
            case .off:
                Text("While this app is open, new BOC texts are added on their own, usually within 10 seconds.")
                Text("Only texts from the sender BOC are read. Nothing in Messages is changed, and nothing leaves this Mac.")
                    .foregroundStyle(.secondary)
            case .waiting:
                ProgressView().controlSize(.small)
            case .needsAccess:
                Text("macOS needs your permission first:")
                VStack(alignment: .leading, spacing: 8) {
                    Text("1. Click Open System Settings.")
                    Text("2. Turn on Personal Finance under Full Disk Access. If it isn't listed, click + and choose it.")
                    Text("3. Let macOS quit and reopen the app.")
                }
                Text("Full Disk Access is a broad permission, and macOS has no smaller one for Messages. This app uses it only to read texts from BOC. You can keep pasting texts instead.")
                    .foregroundStyle(.secondary)
            case .updated(let date):
                Label("Working. Last checked at \(date.formatted(date: .omitted, time: .shortened)).",
                      systemImage: "checkmark.circle.fill").foregroundStyle(Theme.accent)
            case .failed(let reason):
                Label(reason, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning)
            }
            HStack {
                if model.sync != .off { Button("Turn off") { model.stopSync(); dismiss() } }
                Spacer()
                Button(model.sync == .off ? "Not now" : "Close") { dismiss() }.keyboardShortcut(.cancelAction)
                switch model.sync {
                case .off:
                    Button("Turn on") { model.startSync() }
                        .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                case .needsAccess:
                    Button("Open System Settings") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
                    }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                default: EmptyView()
                }
            }
            .padding(.top, 6)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(22).frame(width: 460)
    }
}

/// One line at the foot of the sidebar saying whether texts are being picked up.
struct SyncStatus: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button { model.sheet = .messages } label: {
            Label(text, systemImage: symbol)
                .font(.callout).lineLimit(1)
                .foregroundStyle(isProblem ? AnyShapeStyle(Theme.warning) : AnyShapeStyle(.secondary))
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
        }
        .buttonStyle(.plain).padding(.horizontal, 16).padding(.vertical, 12)
    }

    private var isProblem: Bool {
        switch model.sync {
        case .needsAccess, .failed: true
        default: false
        }
    }

    private var symbol: String {
        isProblem ? "exclamationmark.triangle.fill" : model.sync == .off ? "message" : "checkmark.message"
    }

    private var text: String {
        switch model.sync {
        case .off: "Update automatically"
        case .waiting: "Checking Messages"
        case .needsAccess: "Permission needed"
        case .updated(let date): "Checked \(date.formatted(date: .omitted, time: .shortened))"
        case .failed: "Can't read Messages"
        }
    }
}
