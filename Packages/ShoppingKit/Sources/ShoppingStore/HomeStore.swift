import Foundation
import ShoppingCore

/// Owns the one file on this device, which holds the Home and the undo list together.
/// All file I/O is here.
public actor HomeStore {
    /// Everything in the file. It is written whole and atomically, so the Home and the undo
    /// list on disk always belong to the same moment. What a later build keeps on this
    /// device beside them (the Restore notices, for one) becomes another field here, read
    /// with a default.
    public struct Contents: Codable, Equatable, Sendable {
        public var home: Home
        public var undo: UndoList
        /// Where the Home lives in iCloud and what has not been sent there. `nil` while
        /// the Home is on this device only.
        public var sync: SyncState?
        /// The Restore notices not yet dismissed.
        public var notices: [Notice]

        public init(home: Home, undo: UndoList = UndoList(), sync: SyncState? = nil, notices: [Notice] = []) {
            self.home = home
            self.undo = undo
            self.sync = sync
            self.notices = notices
        }

        /// The Home must be readable. An undo list that is absent or unreadable is empty:
        /// losing Undo is better than refusing to open the Home. The same goes for the
        /// notices, and for the sync state: without it the Home is on this device only
        /// and can be put in iCloud again.
        public init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            home = try container.decode(Home.self, forKey: .home)
            undo = (try? container.decodeIfPresent(UndoList.self, forKey: .undo)) ?? UndoList()
            sync = try? container.decodeIfPresent(SyncState.self, forKey: .sync)
            notices = (try? container.decodeIfPresent([Notice].self, forKey: .notices)) ?? []
        }
    }

    /// What was on disk when the store opened, read synchronously so the first frame has rows.
    public nonisolated let initial: Contents
    private let url: URL

    /// Opens the store in `directory`, creating it when needed. With no file yet, the Home
    /// is new and empty. A file that cannot be read throws and is left untouched.
    public init(directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        url = directory.appending(path: "home.json")
        initial = if FileManager.default.fileExists(atPath: url.path) {
            try JSONDecoder().decode(Contents.self, from: Data(contentsOf: url))
        } else {
            Contents(home: Home(name: "Home"))
        }
    }

    /// Replaces the file atomically: afterwards it holds all of `contents` or, when this
    /// throws, all of what it held before.
    public func save(_ contents: Contents) throws {
        try JSONEncoder().encode(contents).write(to: url, options: .atomic)
    }
}
