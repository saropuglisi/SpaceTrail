import Darwin
import Foundation

public struct DeletedItem: Sendable, Hashable, Identifiable {
    public let path: String
    public let name: String
    public let isFolder: Bool
    public let size: Int64
    public let deletedAt: Date
    public let inode: Int64

    public var id: String { "\(inode):\(path)" }
}

/// Names of items that left the disk for good. Only the broker writes this table.
struct DeletedHistory {
    let db: SQLiteConnection

    func createTables() throws {
        try db.execute("""
            CREATE TABLE IF NOT EXISTS deleted_files (
                tree INTEGER NOT NULL, path TEXT NOT NULL, inode INTEGER NOT NULL,
                name TEXT NOT NULL, name_key TEXT NOT NULL, kind INTEGER NOT NULL,
                size INTEGER NOT NULL, deleted_at REAL NOT NULL,
                PRIMARY KEY(tree, path, inode)
            );
            CREATE INDEX IF NOT EXISTS deleted_recent ON deleted_files(deleted_at);
            """)
    }

    /// Remember an indexed item that disappeared, if it was in a Trash and no longer exists anywhere
    /// on its volume. A restored or moved item keeps its inode and is skipped.
    func recordIfEmptied(key: EntryKey, name: String, kind: Int64, size: Int64, inode: Int64) throws {
        guard key.tree == .data, key.path.split(separator: "/").dropLast().contains(where: {
            $0 == ".Trash" || $0 == ".Trashes"
        }) else { return }
        var volume = stat()
        guard lstat(key.tree.root, &volume) == 0 else { return }
        var item = stat()
        let identity = "/.vol/\(volume.st_dev)/\(UInt64(bitPattern: inode))"
        // Any answer other than "no such file" leaves the item's fate unknown.
        guard lstat(identity, &item) != 0, errno == ENOENT else { return }
        try record(key: key, name: name, kind: kind, size: size, inode: inode)
    }

    func record(key: EntryKey, name: String, kind: Int64, size: Int64, inode: Int64) throws {
        try db.run("INSERT OR IGNORE INTO deleted_files VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
                   key.values + [.int(inode), .text(name), .text(foldedName(name)), .int(kind),
                                 .int(size), .real(Date().timeIntervalSince1970)])
    }

    func clear() throws {
        try db.run("DELETE FROM deleted_files")
    }
}
