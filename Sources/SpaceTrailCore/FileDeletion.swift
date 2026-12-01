import Darwin
import Foundation

struct IndexedFileRemoval: Codable {
    let key: EntryKey
    let inode: Int64
    let created: Date
    let modified: Date
    // Optional so records written by earlier versions still decode.
    let permanent: Bool?
    let size: Int64?

    init(_ entry: StorageEntry, permanent: Bool = false) {
        self.permanent = permanent
        size = entry.logical
        key = entry.id
        inode = entry.inode
        created = entry.created
        modified = entry.modified
    }

    func matches(_ entry: StorageEntry) -> Bool {
        FileDeletion.canRemove(entry) && key == entry.id && inode == entry.inode &&
            created == entry.created && modified == entry.modified
    }

    static let notification = Notification.Name("io.spacetrail.files-removed")

    static func directory(in support: URL) -> URL {
        support.appendingPathComponent("removed-files", isDirectory: true)
    }
}

public enum FileDeletion {
    public enum Failure: LocalizedError {
        case unavailable
        case locked
        case changed
        case missing
        case system(Int32)

        public var errorDescription: String? {
            switch self {
            case .unavailable: return "This item is in a protected location."
            case .locked: return "This item is locked. In Finder, open Get Info and clear Locked."
            case .changed: return "This item has changed. Select it again after the index updates."
            case .missing: return "This item has already been removed."
            case .system(let code) where code == EPERM || code == EACCES:
                return "macOS denied permission to remove this item. Check access to its folder in Finder or System Settings."
            case .system(let code): return String(cString: strerror(code))
            }
        }
    }

    private static let protectedPaths = [SpaceTrailPaths.support.path, Bundle.main.bundleURL.path]
        .map(SpaceTrailPaths.identityPath)
    private static let protectedHomeFolders: Set<String> = ["library", "applications", "system"]
    private static let standardHomeFolders: Set<String> = [
        "desktop", "documents", "downloads", "movies", "music", "pictures", "public", "sites"
    ]
    private static let packageExtensions: Set<String> = [
        "app", "appex", "bundle", "component", "framework", "kext", "mdimporter", "photoslibrary",
        "plugin", "prefpane", "qlgenerator", "systemextension", "vst", "vst3", "xpc"
    ]

    public static var trashDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash", isDirectory: true)
    }

    public static func isProtected(_ key: EntryKey) -> Bool {
        guard key.tree == .data, let home = SpaceTrailPaths.personalFolder,
              key.path.hasPrefix(home.path + "/") else { return true }
        let relative = key.path.dropFirst(home.path.count + 1)
        let parts = relative.split(separator: "/", omittingEmptySubsequences: false)
        guard let first = parts.first?.lowercased(), !protectedHomeFolders.contains(first) else { return true }
        if parts.enumerated().contains(where: { index, part in
            let hidden = part.hasPrefix(".") && (index != 0 || first != ".trash")
            return part.isEmpty || hidden || packageExtensions.contains((String(part) as NSString).pathExtension.lowercased())
        }) { return true }
        let path = SpaceTrailPaths.identityPath(key.path)
        return protectedPaths.contains(where: { isWithin(path, $0) })
    }

    public static func canRemove(_ entry: StorageEntry) -> Bool {
        entry.parent != nil && (entry.kind == .file || entry.kind == .symbolicLink)
            && !isProtected(entry.id)
    }

    public static func canMoveToTrash(_ entry: StorageEntry) -> Bool {
        guard let home = SpaceTrailPaths.personalFolder, entry.parent != nil,
              !isWithin(entry.id.path.lowercased(), childPath(home.path, ".Trash").lowercased()) else { return false }
        guard entry.isFolder else { return canRemove(entry) }
        guard !isProtected(entry.id),
              entry.parent != home.path || !standardHomeFolders.contains(entry.name.lowercased()) else { return false }
        let path = SpaceTrailPaths.identityPath(entry.id.path).lowercased()
        return !protectedPaths.contains(where: { isWithin($0.lowercased(), path) })
    }

    @discardableResult
    public static func moveToTrash(_ entry: StorageEntry) throws -> URL? {
        guard canMoveToTrash(entry) else { throw Failure.unavailable }
        return try withVerifiedItem(entry) { _, _, verified in
            // Foundation resolves the path again. Check the file at that path before moving it.
            let url = URL(fileURLWithPath: entry.id.path)
            var current = stat()
            guard lstat(entry.id.path, &current) == 0 else { throw failure(errno) }
            guard current.st_dev == verified.st_dev, matches(current, entry) else { throw Failure.changed }

            var destination: NSURL?
            try FileManager.default.trashItem(at: url, resultingItemURL: &destination)
            return destination as URL?
        }
    }

    public static func isCurrent(_ entry: StorageEntry, access: DiskAccess) -> Bool {
        // Automatic checks follow the scan policy to avoid permission prompts.
        guard access.includes(entry.id), canRemove(entry) || canMoveToTrash(entry) else { return false }
        return (try? withVerifiedItem(entry) { _, _, _ in true }) ?? false
    }

    /// Remove the verified item and return the maximum file allocation the unlink can release.
    @discardableResult
    public static func remove(_ entry: StorageEntry) throws -> Int64 {
        guard canRemove(entry) else { throw Failure.unavailable }
        return try withVerifiedItem(entry) { directory, name, info in
            guard unlinkat(directory, name, 0) == 0 else { throw failure(errno) }
            return info.st_nlink == 1 ? max(0, info.st_blocks) * 512 : 0
        }
    }

    /// Report files the foreground app verified as removed so the broker can update saved rows.
    public static func recordRemovals(_ entries: [StorageEntry], permanentlyRemoved: Set<EntryKey> = [],
                                      in support: URL) throws {
        let removed = entries.filter(canRemove).map {
            IndexedFileRemoval($0, permanent: permanentlyRemoved.contains($0.id))
        }
        guard !removed.isEmpty else { return }
        let directory = IndexedFileRemoval.directory(in: support)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let record = directory.appendingPathComponent(UUID().uuidString + ".json")
        try JSONEncoder().encode(removed).write(to: record, options: .atomic)
        DistributedNotificationCenter.default().postNotificationName(
            IndexedFileRemoval.notification, object: support.path, userInfo: nil, deliverImmediately: true
        )
    }

    private static func withVerifiedItem<T>(_ entry: StorageEntry,
                                            perform: (Int32, String, stat) throws -> T) throws -> T {
        let root = entry.id.tree.root
        guard entry.id.path != root else { throw Failure.unavailable }
        let parts = entry.id.path.dropFirst(root.count + 1).split(separator: "/", omittingEmptySubsequences: false)
        guard let leaf = parts.last, !parts.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }) else {
            throw Failure.changed
        }

        let flags = O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC
        var directory = open(root, flags)
        guard directory >= 0 else { throw failure(errno) }
        defer { close(directory) }
        var volume = stat()
        guard fstat(directory, &volume) == 0 else { throw failure(errno) }
        for part in parts.dropLast() {
            let next = openat(directory, String(part), flags)
            guard next >= 0 else { throw failure(errno) }
            close(directory)
            directory = next
        }

        let name = String(leaf)
        var info = stat()
        guard fstatat(directory, name, &info, AT_SYMLINK_NOFOLLOW) == 0 else { throw failure(errno) }
        guard info.st_dev == volume.st_dev, matches(info, entry) else { throw Failure.changed }
        let protectedFlags = UInt32(SF_RESTRICTED | SF_NOUNLINK | SF_IMMUTABLE)
        guard info.st_uid == geteuid(), info.st_flags & protectedFlags == 0 else { throw Failure.unavailable }
        guard info.st_flags & UInt32(UF_IMMUTABLE) == 0 else { throw Failure.locked }
        var parent = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        guard fcntl(directory, F_GETPATH, &parent) == 0 else { throw failure(errno) }
        guard let expectedParent = parentPath(entry.id.path),
              SpaceTrailPaths.identityPath(String(cString: parent)) == SpaceTrailPaths.identityPath(expectedParent)
        else { throw Failure.changed }
        return try perform(directory, name, info)
    }

    private static func matches(_ info: stat, _ entry: StorageEntry) -> Bool {
        let expectedType: mode_t
        switch entry.kind {
        case .file: expectedType = S_IFREG
        case .symbolicLink: expectedType = S_IFLNK
        case .directory: expectedType = S_IFDIR
        case .other: return false
        }
        return info.st_mode & S_IFMT == expectedType && Int64(bitPattern: info.st_ino) == entry.inode &&
            fileDate(info.st_birthtimespec) == entry.created && fileDate(info.st_mtimespec) == entry.modified &&
            (entry.isFolder || max(0, info.st_size) == entry.logical)
    }

    private static func failure(_ code: Int32) -> Failure {
        switch code {
        case ENOENT: return .missing
        case ELOOP, ENOTDIR: return .changed
        default: return .system(code)
        }
    }
}
