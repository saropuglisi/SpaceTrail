# Deleted History Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans (or subagent-driven-development) task-by-task.

**Goal:** Keep the names of permanently deleted files and show them in disk search.

**Architecture:** The broker (only database writer) records rows in a new `deleted_files` table when an indexed item under a Trash folder disappears from the volume. The app reads it for search and asks the broker to clear it by notification.

**Tech Stack:** Swift, SwiftUI, SQLite, `Scripts/test-broker.py`.

**Spec:** `docs/superpowers/specs/2026-12-01-deleted-history-design.md`

## Global Constraints
- macOS only; no new dependencies; UI copy in English.
- Build with `Scripts/build-app.sh`; test with `python3 Scripts/test-broker.py`.
- The user handles commits and pushes.

## Review Focus
- Put Back / move out of Trash: no history row.
- Trash emptied while the broker is off: rows recorded on replay.
- Index migration or rebuild: history survives.
- Large trashed folder (`node_modules`): recorded in the existing bounded batches, interruption-safe.
- Limited Access: an unreadable Trash is never treated as deleted.

---

### Task 1: Record deletions in the broker

**Files:**
- Create: `Sources/SpaceTrailCore/DeletedHistory.swift`
- Modify: `Sources/SpaceTrailCore/Index.swift` (table creation, `prune`, `deleteDescendants`), `Sources/SpaceTrailCore/Scanner.swift` (`forget`, file branch), `Sources/SpaceTrailCore/IndexMigration.swift` (copy the table)
- Test: `Scripts/test-broker.py`

**Interfaces — Produces:**
- Table `deleted_files(tree INTEGER, path TEXT, inode INTEGER, name TEXT, name_key TEXT, kind INTEGER, size INTEGER, deleted_at REAL, PRIMARY KEY(tree, path, inode))`
- `DeletedHistory.record(_ entry: StorageEntry)`: inserts only if a path component is `.Trash` or `.Trashes` **and** `lstat("/.vol/<device>/<inode>")` fails with `ENOENT` (an existing inode means it was moved).
- `DeletedHistory.clear()`
- `size` is `entry.logical`; `name_key` uses `foldedName`.

- [ ] Add failing scenarios to `test-broker.py`, using a `.Trash` folder in the fixture root:
  - delete `.Trash/gone.txt` → one row with `name = 'gone.txt'`
  - delete `.Trash/folder/` containing `inner.txt` → rows for `folder` and `inner.txt`
  - rename `.Trash/back.txt` out of `.Trash` → no row
  - delete a file outside `.Trash` → no row
  - migration scenario: an existing row is still there afterwards
- [ ] Run; expect failure (`no such table: deleted_files`).
- [ ] Implement. Record before the entry rows are removed, in the same transaction. Do not hook `deleteEntry` itself (initial-scan cleanup uses it).
- [ ] Run; expect PASS.

### Task 2: Deletions made inside SpaceTrail, and clearing

**Files:**
- Modify: `Sources/SpaceTrailCore/FileDeletion.swift`, `Sources/SpaceTrailCore/Broker.swift`, `Sources/SpaceTrailCore/Models.swift`, `Sources/SpaceTrail/DashboardModel.swift`
- Test: `Scripts/test-broker.py`

**Interfaces:**
- `IndexedFileRemoval` gains optional `permanent: Bool?` and `size: Int64?` (old records still decode).
- `FileDeletion.recordRemovals(_:permanent:in:)`; only successful `.permanent` removals pass `true` (missing items do not).
- Broker records a `permanent` removal even outside Trash, and even if FSEvents already dropped the entry (primary key deduplicates).
- `SpaceTrailPaths.clearDeletedNotification = "io.spacetrail.clear-deleted"`; broker calls `clear()` and saves a new revision.

- [ ] Failing test: a removal record with `permanent: true` yields one row; without it, none.
- [ ] Implement, run, expect PASS.

### Task 3: Search section and Settings button

**Files:**
- Modify: `Sources/SpaceTrailCore/IndexReader.swift`, `Sources/SpaceTrail/DashboardModel.swift`, `Sources/SpaceTrail/FileBrowserView.swift`, `Sources/SpaceTrail/SettingsView.swift`
- Create: `Sources/SpaceTrail/DeletedResultsView.swift`

**Interfaces:**
- `public struct DeletedItem { path, name: String; isFolder: Bool; size: Int64; deletedAt: Date }`
- `IndexReader.deletedItems(matching:limit:) throws -> [DeletedItem]`: every search word must match `name_key`; newest first; limit 50; empty text or missing table returns `[]`.

- [ ] Show a "Deleted" section under global search results: name, containing folder, size, deletion date. No file actions. It appears even when there are no live results.
- [ ] Settings › Indexing: "Clear Deleted History…" with a confirmation dialog.
- [ ] `Scripts/build-app.sh` and `python3 Scripts/test-broker.py` both exit 0; review `git diff`.
- [ ] README: one paragraph describing the history and its limits.
