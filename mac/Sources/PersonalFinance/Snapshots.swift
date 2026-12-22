#if DEBUG
import AppKit
import FinanceKit

/// Development only: draws each page to a PNG when PF_SNAPSHOTS names a folder.
@MainActor
enum Snapshots {
    static let folder = ProcessInfo.processInfo.environment["PF_SNAPSHOTS"]
    static var pastedText: String? {
        folder == nil ? nil : ProcessInfo.processInfo.environment["PF_PASTE"]
    }

    static func run(_ model: AppModel) async {
        guard let folder else { return }
        let isDark = ProcessInfo.processInfo.environment["PF_DARK"] != nil
        NSApp.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        for page in Page.allCases {
            model.page = page
            await save("\(folder)/\(page.rawValue).png")
        }
        if let t = model.book.needsCategory().last, let category = model.book.categories.first {
            model.page = .transactions
            model.setCategory(category, for: t)
            await save("\(folder)/similar.png")
        }
        model.page = .home
        for (name, sheet) in [("texts", Sheet.bankTexts), ("add", .transaction(nil)),
                              ("edit", .transaction(model.book.history().last)),
                              ("messages", .messages)] {
            model.sheet = sheet
            await save("\(folder)/sheet-\(name).png")
            model.sheet = nil
            try? await Task.sleep(for: .seconds(0.6))
        }
        NSApp.terminate(nil)
    }

    private static func save(_ path: String) async {
        try? await Task.sleep(for: .seconds(1.2))
        guard let main = NSApp.windows.first(where: { $0.isVisible && $0.sheetParent == nil }),
              let view = (main.attachedSheet ?? main).contentView?.superview,
              let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: image)
        try? image.representation(using: .png, properties: [:])?.write(to: URL(filePath: path))
    }
}
#endif
