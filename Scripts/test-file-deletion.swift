import Darwin
import Foundation

@main
enum FileDeletionTests {
    static func main() throws {
        let manager = FileManager.default
        let fixture = manager.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("spacetrail-deletion-\(UUID())")
        let directory = fixture.appendingPathComponent("data")
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: fixture) }
        setenv("SPACETRAIL_ROOT", directory.path, 1)
        setenv("SPACETRAIL_SUPPORT", fixture.appendingPathComponent("index").path, 1)
        guard let fixtureRoot = SpaceTrailPaths.fixtureRoot, let home = SpaceTrailPaths.personalFolder else {
            preconditionFailure("Missing test path")
        }
        // Cloud placeholders that cannot be materialized are unreadable folders, not a fatal scan error.
        precondition(FilesystemFailure(path: "/cloud", code: EDEADLK).denied, "Dataless folders must be skipped")
        verifyQuitProtection()
        let root = URL(fileURLWithPath: home.path, isDirectory: true)
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        try verifyRecheckProgress(support: fixture.appendingPathComponent("recheck"), manager: manager)

        let data = URL(fileURLWithPath: fixtureRoot, isDirectory: true)
        for url in [data.appendingPathComponent("System/Library/service"),
                    data.appendingPathComponent("Library/LaunchAgents/service.plist"),
                    data.appendingPathComponent("Users/Shared/shared.txt"),
                    root.deletingLastPathComponent().appendingPathComponent(root.lastPathComponent + "-other/test.txt"),
                    root.appendingPathComponent("Library/Preferences/test.plist"),
                    root.appendingPathComponent("lIbRaRy/Preferences/test.txt"),
                    root.appendingPathComponent(".ssh/config"),
                    root.appendingPathComponent("Downloads/Test.APP/Contents/Resources/test.txt")] {
            try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("unchanged".utf8).write(to: url)
            try verifyProtected(snapshot(url, kind: .file))
            precondition(manager.fileExists(atPath: url.path))
        }

        let locked = root.appendingPathComponent("locked.txt")
        try Data("unchanged".utf8).write(to: locked)
        precondition(chflags(locked.path, UInt32(UF_IMMUTABLE)) == 0)
        defer { _ = chflags(locked.path, 0) }
        let lockedEntry = try snapshot(locked, kind: .file)
        do {
            try FileDeletion.remove(lockedEntry)
            preconditionFailure("A locked file must not be deleted")
        } catch FileDeletion.Failure.locked { }
        do {
            try FileDeletion.moveToTrash(lockedEntry)
            preconditionFailure("A locked file must not be moved to the Trash")
        } catch FileDeletion.Failure.locked { }
        precondition(manager.fileExists(atPath: locked.path))

        let documents = root.appendingPathComponent("Documents", isDirectory: true)
        try manager.createDirectory(at: documents, withIntermediateDirectories: true)
        try verifyDeniedRemoval(in: documents, manager: manager)
        try verifyHardLinkAllocation(in: documents, manager: manager)
        let original = documents.appendingPathComponent("SpaceTrail-test-\(UUID()).txt")
        try Data("test".utf8).write(to: original)
        let first = try snapshot(original, kind: .file)
        precondition(!DiskAccess.limited.includes(first.id))
        precondition(!FileDeletion.isCurrent(first, access: .limited))
        precondition(FileDeletion.canRemove(first) && FileDeletion.canMoveToTrash(first))
        try FileDeletion.remove(first)
        precondition(!manager.fileExists(atPath: original.path))
        do {
            try FileDeletion.remove(first)
            preconditionFailure("A missing file should be reported")
        } catch FileDeletion.Failure.missing { }

        try Data("indexed version".utf8).write(to: original)
        let stale = try snapshot(original, kind: .file)
        let saved = root.appendingPathComponent("saved.txt")
        try manager.moveItem(at: original, to: saved)
        let replacement = Data("new version".utf8)
        try replacement.write(to: original)
        try mustReject { try FileDeletion.remove(stale) }
        try mustReject { try FileDeletion.moveToTrash(stale) }
        let remaining = try Data(contentsOf: original)
        precondition(remaining == replacement)

        let parent = root.appendingPathComponent("SpaceTrail-test-\(UUID())")
        try manager.createDirectory(at: parent, withIntermediateDirectories: false)
        let nested = parent.appendingPathComponent("other.txt")
        try Data("keep".utf8).write(to: nested)
        let previousLocation = try snapshot(nested, kind: .file)
        let moved = fixture.appendingPathComponent("outside-root")
        try manager.moveItem(at: parent, to: moved)
        try manager.createSymbolicLink(at: parent, withDestinationURL: moved)
        try mustReject { try FileDeletion.remove(previousLocation) }
        try mustReject { try FileDeletion.moveToTrash(previousLocation) }
        precondition(manager.fileExists(atPath: moved.appendingPathComponent("other.txt").path))

        let link = try snapshot(parent, kind: .symbolicLink)
        if CommandLine.arguments.contains("--trash") {
            try verifyTrash(link)
            try verifyTrash(snapshot(original, kind: .file))
            try verifyTrashNameCollision(in: documents, manager: manager)
            print("Verified moving a test file and symlink to the Trash and restoring both.")
        }
        try FileDeletion.remove(link)
        precondition(!manager.fileExists(atPath: parent.path))
        precondition(manager.fileExists(atPath: moved.appendingPathComponent("other.txt").path))
        try checkFolderTrash(home: root, manager: manager)
        print("Verified protected paths, locked files, permission failures, deletion, replacement, and symbolic links.")
    }

    private static func verifyQuitProtection() {
        for request in [QuitRequest.app, .dock] {
            precondition(request.action(confirmed: false, hasMenuBarIcon: true) == .keepInMenuBar)
            precondition(request.action(confirmed: false, hasMenuBarIcon: false) == .confirm)
            precondition(request.action(confirmed: true, hasMenuBarIcon: true) == .quit)
        }
        // Shutdown, logout, macOS "Quit & Reopen" and updaters must never be held back.
        precondition(QuitRequest.system.action(confirmed: false, hasMenuBarIcon: true) == .quit)
        precondition(QuitRequest.system.action(confirmed: false, hasMenuBarIcon: false) == .quit)
    }

    private static func verifyRecheckProgress(support: URL, manager: FileManager) throws {
        try manager.createDirectory(at: support, withIntermediateDirectories: true)
        let sample = support.appendingPathComponent("sample.txt")
        try Data("sample".utf8).write(to: sample)
        let index = try IndexWriter(support: support)
        try index.db.transaction("BEGIN IMMEDIATE") { try index.insert(snapshot(sample, kind: .file)) }
        let none = try index.recheckProgress()
        precondition(none == nil)

        try index.scheduleRepair(EntryKey(tree: .data, path: VolumeTree.data.root))
        try index.advanceRecheck(by: 1)
        let saved = try IndexWriter(support: support).recheckProgress()
        precondition(saved?.done == 1 && saved?.total == 1, "Recheck progress must survive a restart")
        try index.finishRecheck()
        let finished = try index.recheckProgress()
        precondition(finished == nil)

        precondition(RecheckEstimate.fraction(done: 42, total: 100) == 0.42)
        precondition(RecheckEstimate.fraction(done: 500, total: 100) == 0.99)
        precondition(RecheckEstimate.remaining(done: 300, total: 900, startDone: 100, elapsed: 100) == 300)
        precondition(RecheckEstimate.remaining(done: 300, total: 900, startDone: 100, elapsed: 30) == nil)
        precondition(RecheckEstimate.remaining(done: 100, total: 900, startDone: 100, elapsed: 100) == nil)
        precondition(RecheckEstimate.remaining(done: 900, total: 900, startDone: 100, elapsed: 100) == nil)
        precondition(RecheckEstimate.remainingText(90) == "A few minutes left")
        precondition(RecheckEstimate.remainingText(22 * 60) == "About 20 minutes left")
        precondition(RecheckEstimate.remainingText(65 * 60) == "About 1 hour left")
        precondition(RecheckEstimate.remainingText(170 * 60) == "About 3 hours left")
    }

    private static func verifyHardLinkAllocation(in documents: URL, manager: FileManager) throws {
        let original = documents.appendingPathComponent("Original.dat")
        let alias = documents.appendingPathComponent("Hard link.dat")
        try Data(repeating: 42, count: 16_384).write(to: original)
        let indexed = try snapshot(original, kind: .file)
        try manager.linkItem(at: original, to: alias)

        let firstRelease = try FileDeletion.remove(indexed)
        precondition(firstRelease == 0 && manager.fileExists(atPath: alias.path))
        let info = try diskStat(alias.path)
        let lastRelease = try FileDeletion.remove(snapshot(alias, kind: .file))
        precondition(lastRelease == info.st_blocks * 512 && lastRelease > 0)
        precondition(!manager.fileExists(atPath: alias.path))
    }

    private static func verifyTrashNameCollision(in documents: URL, manager: FileManager) throws {
        let name = "SpaceTrail-test-\(UUID()).txt"
        let first = documents.appendingPathComponent(name)
        let second = documents.appendingPathComponent("Nested/\(name)")
        try manager.createDirectory(at: second.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("first".utf8).write(to: first)
        try Data("second".utf8).write(to: second)
        guard let firstDestination = try FileDeletion.moveToTrash(snapshot(first, kind: .file)) else {
            preconditionFailure("Missing Trash destination")
        }
        defer { try? manager.moveItem(at: firstDestination, to: first) }
        guard let secondDestination = try FileDeletion.moveToTrash(snapshot(second, kind: .file)) else {
            preconditionFailure("Missing renamed Trash destination")
        }
        defer { try? manager.moveItem(at: secondDestination, to: second) }
        precondition(firstDestination != secondDestination)
        let firstContents = try String(contentsOf: firstDestination, encoding: .utf8)
        let secondContents = try String(contentsOf: secondDestination, encoding: .utf8)
        precondition(firstContents == "first" && secondContents == "second")
    }

    private static func verifyDeniedRemoval(in documents: URL, manager: FileManager) throws {
        let folder = documents.appendingPathComponent("Read Only")
        try manager.createDirectory(at: folder, withIntermediateDirectories: false)
        let file = folder.appendingPathComponent("keep.txt")
        try Data("keep".utf8).write(to: file)
        let entry = try snapshot(file, kind: .file)
        precondition(chmod(folder.path, 0o500) == 0)
        defer { _ = chmod(folder.path, 0o700) }
        do {
            try FileDeletion.remove(entry)
            preconditionFailure("A file in a read-only folder must not be deleted")
        } catch FileDeletion.Failure.system(let code) where code == EACCES || code == EPERM { }
        precondition(manager.fileExists(atPath: file.path))
    }

    private static func checkFolderTrash(home: URL, manager: FileManager) throws {
        for path in ["Documents", "Library", "Archive/Test.app"] {
            let folder = home.appendingPathComponent(path)
            try manager.createDirectory(at: folder, withIntermediateDirectories: true)
            try verifyProtected(snapshot(folder, kind: .directory))
        }

        let folder = home.appendingPathComponent("Test-folder-\(UUID())")
        let child = folder.appendingPathComponent("Subfolder/test.txt")
        try manager.createDirectory(at: child.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = Data("folder contents".utf8)
        try data.write(to: child)
        let entry = try snapshot(folder, kind: .directory)
        precondition(FileDeletion.canMoveToTrash(entry))
        precondition(!FileDeletion.canRemove(entry))
        do {
            try FileDeletion.remove(entry)
            preconditionFailure("Permanent file deletion must reject directories")
        } catch FileDeletion.Failure.unavailable { }
        if CommandLine.arguments.contains("--trash") {
            try verifyTrash(entry)
            let restored = try Data(contentsOf: child)
            precondition(restored == data)
            print("Verified restoring a folder and its contents from the Trash.")
        }
        try manager.moveItem(at: folder, to: folder.appendingPathExtension("previous"))
        try manager.createDirectory(at: folder, withIntermediateDirectories: false)
        try mustReject { try FileDeletion.moveToTrash(entry) }
        precondition(manager.fileExists(atPath: folder.path))
    }

    private static func snapshot(_ url: URL, kind: EntryKind) throws -> StorageEntry {
        let info = try diskStat(url.path)
        return StorageEntry(id: EntryKey(tree: .data, path: url.path), parent: parentPath(url.path),
                            name: url.lastPathComponent, kind: kind,
                            logical: kind == .directory ? 12_345 : info.st_size, allocated: 0, files: 1,
                            modified: fileDate(info.st_mtimespec), created: fileDate(info.st_birthtimespec),
                            inode: Int64(bitPattern: info.st_ino), mode: Int64(info.st_mode), links: Int64(info.st_nlink))
    }

    private static func mustReject(_ perform: () throws -> Void) throws {
        do {
            try perform()
            preconditionFailure("A replacement item should remain on disk")
        } catch FileDeletion.Failure.changed { }
    }

    private static func verifyProtected(_ entry: StorageEntry) throws {
        precondition(!FileDeletion.canRemove(entry))
        precondition(!FileDeletion.canMoveToTrash(entry))
        do {
            try FileDeletion.remove(entry)
            preconditionFailure("A protected item must not be deleted")
        } catch FileDeletion.Failure.unavailable { }
        do {
            try FileDeletion.moveToTrash(entry)
            preconditionFailure("A protected item must not be moved to the Trash")
        } catch FileDeletion.Failure.unavailable { }
    }

    private static func verifyTrash(_ entry: StorageEntry) throws {
        let source = URL(fileURLWithPath: entry.id.path)
        guard let destination = try FileDeletion.moveToTrash(entry) else {
            preconditionFailure("The Trash operation should report its destination")
        }
        let sourceRemoved = (try? diskStat(entry.id.path)) == nil
        let destinationInfo = try? diskStat(destination.path)
        try FileManager.default.moveItem(at: destination, to: source)
        precondition(sourceRemoved)
        precondition(destinationInfo.map { Int64(bitPattern: $0.st_ino) } == entry.inode)
        precondition(FileDeletion.isCurrent(entry, access: .complete))
    }
}
