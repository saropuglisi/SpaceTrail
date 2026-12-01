import Foundation

/// How far a full recheck has got. Approximate: the disk keeps changing while it runs.
public enum RecheckEstimate {
    public static func fraction(done: Int64, total: Int64) -> Double? {
        total > 0 ? min(Double(max(0, done)) / Double(total), 0.99) : nil
    }

    /// Uses the speed measured since `startDone`, after enough time for it to mean something.
    public static func remaining(done: Int64, total: Int64, startDone: Int64, elapsed: Double) -> Double? {
        guard elapsed >= 60, done > startDone, done < total else { return nil }
        return Double(total - done) * elapsed / Double(done - startDone)
    }

    public static func remainingText(_ seconds: Double) -> String {
        let minutes = seconds / 60
        if minutes < 5 { return "A few minutes left" }
        if minutes < 55 { return "About \(Int((minutes / 5).rounded()) * 5) minutes left" }
        let hours = max(1, Int((minutes / 60).rounded()))
        return hours == 1 ? "About 1 hour left" : "About \(hours) hours left"
    }
}

/// Saved with the index so a restart continues from the same percentage.
extension IndexWriter {
    func startRecheck() throws {
        let total = try db.integer("SELECT count(*) FROM entries WHERE tree = \(VolumeTree.data.rawValue)")
        try set("recheckTotal", String(total))
        try set("recheckDone", "0")
    }

    func recheckProgress() throws -> (done: Int64, total: Int64)? {
        guard let total = try metadata("recheckTotal").flatMap(Int64.init), total > 0 else { return nil }
        return (try metadata("recheckDone").flatMap(Int64.init) ?? 0, total)
    }

    func advanceRecheck(by count: Int64) throws {
        guard count > 0, let progress = try recheckProgress() else { return }
        try set("recheckDone", String(progress.done + count))
    }

    func finishRecheck() throws {
        try db.run("DELETE FROM meta WHERE key IN ('recheckTotal', 'recheckDone')")
    }
}
