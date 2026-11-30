import Foundation
import SpaceTrailCore

struct VolumeSpace: Equatable, Sendable {
    enum AfterDeletion: Equatable, Sendable {
        case measured(Int64)
        case exceedsFileAllocation
        case unavailable
    }

    let capacity: Int64
    let available: Int64

    var used: Int64 { max(0, capacity - available) }

    static func read() -> VolumeSpace? {
        let volume = URL(fileURLWithPath: VolumeTree.data.root, isDirectory: true)
        guard let values = try? volume.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey]),
              let capacity = values.volumeTotalCapacity, capacity > 0,
              let available = values.volumeAvailableCapacity, available >= 0 else { return nil }
        return VolumeSpace(capacity: Int64(capacity), available: Int64(available))
    }

    func changeAfterDeletion(since previous: VolumeSpace, maximum: Int64) -> AfterDeletion {
        guard capacity == previous.capacity else { return .unavailable }
        let change = max(0, available - previous.available)
        return change <= maximum ? .measured(change) : .exceedsFileAllocation
    }
}
