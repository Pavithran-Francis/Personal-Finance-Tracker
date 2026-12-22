import Foundation

/// Loads and saves the book as one JSON file.
public struct BookFile: Sendable {
    public let url: URL

    public init(url: URL) { self.url = url }

    public enum Failure: LocalizedError {
        case newerVersion
        public var errorDescription: String? {
            "This data was saved by a newer version of the app. Update the app to open it."
        }
    }

    static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    /// A damaged file is copied aside before the app can overwrite it.
    public func load() throws -> (book: Book, warning: String?) {
        guard FileManager.default.fileExists(atPath: url.path) else { return (Book(), nil) }
        let data = try Data(contentsOf: url)
        struct Header: Decodable { var version: Int }
        if let header = try? Self.decoder.decode(Header.self, from: data),
           header.version > Book.currentVersion {
            throw Failure.newerVersion
        }
        do {
            return (try Self.decoder.decode(Book.self, from: data), nil)
        } catch {
            let backup = url.deletingLastPathComponent()
                .appending(path: "Damaged data \(UUID().uuidString.prefix(8)).json")
            try FileManager.default.copyItem(at: url, to: backup)
            return (Book(), "Your data file could not be read, so you are starting fresh. "
                    + "The old file was kept at \(backup.path).")
        }
    }

    public func save(_ book: Book) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try encoder.encode(book).write(to: url, options: .atomic)
    }
}
