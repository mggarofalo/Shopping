import Foundation
import ShoppingCore

/// Owns the two files on this device: the Home and the undo list. All file I/O is here.
public actor HomeStore {
    public struct Contents: Equatable, Sendable {
        public var home: Home
        public var undo: UndoList

        public init(home: Home, undo: UndoList = UndoList()) {
            self.home = home
            self.undo = undo
        }
    }

    /// What was on disk when the store opened, read synchronously so the first frame has rows.
    public nonisolated let initial: Contents
    private let homeURL: URL
    private let undoURL: URL

    /// Opens the store in `directory`, creating it when needed. With no Home file yet, the
    /// Home is new and empty. A Home file that cannot be read throws and is left untouched.
    public init(directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        homeURL = directory.appending(path: "home.json")
        undoURL = directory.appending(path: "undo.json")
        let decoder = JSONDecoder()
        let home = if FileManager.default.fileExists(atPath: homeURL.path) {
            try decoder.decode(Home.self, from: Data(contentsOf: homeURL))
        } else {
            Home(name: "Home")
        }
        let undo = (try? Data(contentsOf: undoURL)).flatMap { try? decoder.decode(UndoList.self, from: $0) }
        initial = Contents(home: home, undo: undo ?? UndoList())
    }

    /// Replaces both files, each atomically.
    public func save(_ contents: Contents) throws {
        let encoder = JSONEncoder()
        try encoder.encode(contents.home).write(to: homeURL, options: .atomic)
        try encoder.encode(contents.undo).write(to: undoURL, options: .atomic)
    }
}
