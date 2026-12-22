import Foundation
import SQLite3

/// Reads texts from BOC, and nobody else, out of the Messages app's own database.
/// It is opened read-only. macOS requires Full Disk Access for this.
struct MessagesReader: Sendable {
    enum Failure: LocalizedError {
        case noAccess, unreadable(String)
        var errorDescription: String? {
            switch self {
            case .noAccess: "Personal Finance needs Full Disk Access to read your bank texts."
            case .unreadable(let reason): "Your bank texts could not be read. \(reason)"
            }
        }
    }

    static let sender = "BOC"
    var url = URL.homeDirectory.appending(path: "Library/Messages/chat.db")

    func messages(after row: Int) throws -> [(row: Int, date: Date, text: String)] {
        guard let file = try? FileHandle(forReadingFrom: url) else { throw Failure.noAccess }
        try? file.close()
        var database: OpaquePointer?
        defer { sqlite3_close(database) }
        guard sqlite3_open_v2(url.path, &database, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            throw failure(database)
        }
        sqlite3_busy_timeout(database, 2000)

        // On a new Mac the rows start again, so a position past the end means start over
        let newest = try rows(database, "SELECT MAX(ROWID) FROM message") { Int(sqlite3_column_int64($0, 0)) }.first ?? 0
        let start = row > newest ? 0 : row
        return try rows(database, """
            SELECT message.ROWID, message.date, message.text, message.attributedBody
            FROM message JOIN handle ON handle.ROWID = message.handle_id
            WHERE handle.id = '\(Self.sender)' COLLATE NOCASE AND message.is_from_me = 0
              AND message.ROWID > \(start)
            ORDER BY message.ROWID
            """) { statement -> (row: Int, date: Date, text: String)? in
            let text: String
            if let plain = sqlite3_column_text(statement, 2) {
                text = String(cString: plain)
            } else if let bytes = sqlite3_column_blob(statement, 3) {
                let body = Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, 3)))
                guard let found = Self.text(inAttributedBody: body) else { return nil }
                text = found
            } else {
                return nil
            }
            let nanoseconds = Double(sqlite3_column_int64(statement, 1))
            return (Int(sqlite3_column_int64(statement, 0)),
                    Date(timeIntervalSinceReferenceDate: (nanoseconds / 1e9).rounded(.down)), text)
        }.compactMap { $0 }
    }

    private func rows<Row>(_ database: OpaquePointer?, _ query: String,
                           _ read: (OpaquePointer?) -> Row) throws -> [Row] {
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(database, query, -1, &statement, nil) == SQLITE_OK else { throw failure(database) }
        var found: [Row] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: found.append(read(statement))
            case SQLITE_DONE: return found
            default: throw failure(database)
            }
        }
    }

    private func failure(_ database: OpaquePointer?) -> Failure {
        let code = sqlite3_errcode(database)
        return code == SQLITE_AUTH || code == SQLITE_PERM || code == SQLITE_CANTOPEN
            ? .noAccess : .unreadable(String(cString: sqlite3_errmsg(database)))
    }

    /// Newer messages keep their text only in an old archive format. The text follows the first
    /// "NSString" as a "+", its length in bytes, and then the text itself.
    static func text(inAttributedBody data: Data) -> String? {
        let bytes = [UInt8](data)
        guard let name = data.firstRange(of: Data("NSString".utf8)) else { return nil }
        var i = name.upperBound - data.startIndex
        guard let plus = bytes[i...].prefix(12).firstIndex(of: 0x2B), plus + 1 < bytes.count else { return nil }
        i = plus + 1
        var length = Int(bytes[i])
        i += 1
        let width = length == 0x81 ? 2 : length == 0x82 ? 4 : 0
        if width > 0 {
            guard i + width <= bytes.count else { return nil }
            length = (0..<width).reduce(0) { $0 | Int(bytes[i + $1]) << (8 * $1) }
            i += width
        }
        guard i + length <= bytes.count else { return nil }
        return String(bytes: bytes[i..<(i + length)], encoding: .utf8)
    }
}
