import FinanceKit
import SwiftUI

@main
struct PersonalFinanceApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("Personal Finance", id: "main") {
            RootView()
                .environment(model)
                .tint(Theme.accent)
                .frame(minWidth: 820, minHeight: 560)
        }
        .defaultSize(width: 1120, height: 780)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Add Bank Texts…") { model.sheet = .bankTexts }.keyboardShortcut("b")
                Button("Add Transaction…") { model.sheet = .transaction(nil) }.keyboardShortcut("n")
                Divider()
                Button("Import File…") { model.isImporting = true }.keyboardShortcut("i")
                Button("Export CSV…") { model.isExporting = true }
                    .disabled(model.book.transactions.isEmpty)
                Button("Save Copy for iPhone…") { model.isCopying = true }
                    .disabled(model.book.accounts.isEmpty)
            }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            Sidebar()
        } detail: {
            Group {
                switch model.page {
                case .home: HomeView()
                case .transactions: TransactionsView()
                case .budgets: BudgetsView()
                case .recurring: RecurringView()
                case .ask: AskView()
                }
            }
            .navigationTitle(model.page.title)
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("Add transaction", systemImage: "plus") { model.sheet = .transaction(nil) }
                        .help("Add a transaction by hand")
                    Button("Add bank texts", systemImage: "text.bubble") { model.sheet = .bankTexts }
                        .labelStyle(.titleAndIcon)
                        .buttonStyle(.borderedProminent)
                        .help("Paste messages from BOC")
                }
            }
        }
        .onChange(of: undoManager, initial: true) { model.undoManager = undoManager }
        #if DEBUG
        .task { await Snapshots.run(model) }
        #endif
        .sheet(item: $model.sheet) { sheet in
            switch sheet {
            case .bankTexts: BankTextSheet()
            case .transaction(let transaction): TransactionSheet(editing: transaction)
            case .recurring(let item): RecurringSheet(editing: item)
            case .account(let account): AccountSheet(account: account)
            case .messages: MessagesSheet()
            }
        }
        .task(id: model.sync == .off) { await model.keepUpdated() }
        .fileImporter(isPresented: $model.isImporting, allowedContentTypes: [.json, .commaSeparatedText]) {
            model.importFile($0)
        }
        .fileExporter(isPresented: $model.isExporting, item: Exchange.csv(model.book),
                      contentTypes: [.commaSeparatedText], defaultFilename: "Transactions.csv") {
            if case .failure(let error) = $0 { model.message = error.localizedDescription }
        }
        .background {
            // A view can only have one exporter, so the second sits behind it
            Color.clear.fileExporter(isPresented: $model.isCopying, item: try? BookFile.encode(model.book),
                                     contentTypes: [.json], defaultFilename: "Personal Finance copy.json") {
                if case .failure(let error) = $0 { model.message = error.localizedDescription }
            }
        }
        .alert("Personal Finance", isPresented: Binding(
            get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
        } message: {
            Text(model.message ?? "")
        }
    }
}

struct Sidebar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        List(selection: Binding(get: { model.page }, set: { if let page = $0 { model.page = page } })) {
            ForEach(Page.allCases) { page in
                Label(page.title, systemImage: page.symbol)
                    .badge(page == .transactions ? model.book.needsCategory().count : 0)
                    .tag(page)
            }
            if !model.book.accounts.isEmpty {
                Section("Accounts") {
                    ForEach(model.book.accounts) { account in
                        Button { model.sheet = .account(account) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(account.title)
                                Text(Money.format(model.book.balance(of: account)))
                                    .font(.callout).foregroundStyle(.secondary).monospacedDigit()
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .help("Rename this account")
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) { SyncStatus() }
        .navigationSplitViewColumnWidth(min: 190, ideal: 210)
    }
}
