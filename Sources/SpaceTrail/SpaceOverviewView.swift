import Charts
import SpaceTrailCore
import SwiftUI

struct SpaceOverviewView: View {
    @Bindable var model: DashboardModel
    @State private var expandedGrowthFolder: EntryKey?
    @State private var growthPreview: URL?

    var body: some View {
        if model.overview != nil || model.volumeSpace != nil {
            GeometryReader { geometry in
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        if let space = model.volumeSpace { capacity(space) }
                        if model.overview != nil {
                            storageHistory
                            recentGrowth(model.storageOverview?.recentGrowth)
                            let layout = geometry.size.width >= 835
                                ? AnyLayout(HStackLayout(alignment: .top, spacing: 26))
                                : AnyLayout(VStackLayout(alignment: .leading, spacing: 22))
                            layout {
                                ranking("Largest Files", entries: model.storageOverview?.largeFiles, folders: false)
                                ranking("Folders to Explore", entries: model.storageOverview?.largeFolders, folders: true)
                            }
                        } else {
                            indexPlaceholder.frame(minHeight: 260)
                        }
                    }
                    .padding(.horizontal, StorageStyle.inset)
                    .padding(.bottom, 24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        } else {
            indexPlaceholder
        }
    }

    private var indexPlaceholder: some View {
        IndexPlaceholder(state: model.state, hasError: model.connectionError != nil || model.brokerProblem != nil)
    }

    private var storageHistory: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Storage History").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Picker("Range for Storage History and Recent File Growth", selection: $model.storageDays) {
                    Text("24 Hours").tag(1)
                    Text("7 Days").tag(7)
                    Text("30 Days").tag(30)
                    Text("90 Days").tag(90)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .controlSize(.small)
            }
            if let history = model.storageHistory {
                StorageHistoryView(history: history, days: model.storageDays).equatable()
            } else {
                ProgressView().controlSize(.small)
                    .accessibilityLabel("Loading Storage History")
            }
        }
    }

    private func capacity(_ sample: VolumeSpace) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(model.volumeName)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text(StorageStyle.size(sample.capacity) + " total")
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            GeometryReader { geometry in
                let fraction = sample.capacity > 0 ? Double(sample.used) / Double(sample.capacity) : 0
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule().fill(StorageStyle.accent)
                        .frame(width: geometry.size.width * min(max(fraction, 0), 1))
                }
            }
            .frame(height: 10)
            .accessibilityHidden(true)
            HStack {
                legend("\(StorageStyle.size(sample.used)) used", tint: StorageStyle.accent)
                Spacer()
                legend("\(StorageStyle.size(sample.available)) free", tint: Color.secondary.opacity(0.35))
            }
            .font(.callout.monospacedDigit())
        }
        .padding(.vertical, 13)
        .padding(.horizontal, 14)
        .background(.quaternary.opacity(0.28), in: RoundedRectangle(cornerRadius: 10))
    }

    private func legend(_ title: String, tint: Color) -> some View {
        Label {
            Text(title)
        } icon: {
            Circle().fill(tint).frame(width: 7, height: 7).accessibilityHidden(true)
        }
    }

    private func recentGrowth(_ growth: RecentGrowth?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Recent Growth").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Picker("Group Recent Growth By", selection: $model.groupsRecentGrowthByFolder) {
                    Text("Files").tag(false)
                    Text("Folders").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .controlSize(.small)
            }
            if model.loadedGrowthDays != model.storageDays || growth == nil {
                ProgressView().controlSize(.small)
                    .accessibilityLabel("Loading Recent Growth")
            } else if let growth, let since = growth.since {
                Text(model.groupsRecentGrowthByFolder
                     ? "Growth from files in each folder. Subfolders are listed separately."
                     : "By net increase in allocated size. Files may share disk space.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if since > Date.now.addingTimeInterval(-Double(model.storageDays) * 86_400) {
                    Text("Tracking since \(since.formatted(StorageStyle.dateAndTime)).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                growthList(growth)
            } else {
                Text("File growth will appear here as automatic updates record changes.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .quickLookPreview($growthPreview)
    }

    @ViewBuilder
    private func growthList(_ growth: RecentGrowth) -> some View {
        let folders = growth.folders.filter { !model.hidesRemovedEntry($0.entry) }
        let files = growth.files.filter { !model.hidesRemovedEntry($0.entry) }
        if model.groupsRecentGrowthByFolder ? folders.isEmpty : files.isEmpty {
            Text("No growth recorded in this period.")
                .font(.callout)
                .foregroundStyle(.secondary)
        } else {
            VStack(spacing: 0) {
                if model.groupsRecentGrowthByFolder {
                    ForEach(folders) { change in
                        Divider()
                        growthFolder(change)
                    }
                } else {
                    ForEach(files) { change in
                        Divider()
                        growthFile(change, showsPath: true)
                    }
                }
            }
        }
    }

    private func growthFolder(_ change: FolderGrowth) -> some View {
        let expanded = expandedGrowthFolder == change.id
        let files = change.contributors.filter { !model.hidesRemovedEntry($0.entry) }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                growthRow(change.entry, bytes: change.bytes, detail: change.fileCount == 1
                          ? "1 file grew" : "\(StorageStyle.count(change.fileCount)) files grew")
                if !files.isEmpty {
                    Button(expanded ? "Hide Files" : "Show Files") {
                        expandedGrowthFolder = expanded ? nil : change.id
                    }
                    .controlSize(.small)
                    .fixedSize()
                    .accessibilityLabel("\(expanded ? "Hide" : "Show") growing files in \(change.entry.name)")
                }
            }
            if expanded && !files.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    if Int64(files.count) < change.fileCount {
                        Text("Top \(StorageStyle.count(files.count)) of \(StorageStyle.count(change.fileCount)) growing files")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 5)
                    }
                    ForEach(files) { file in
                        Divider()
                        growthFile(file, showsPath: false)
                    }
                }
                .padding(.leading, 25)
                .padding(.trailing, 4)
            }
        }
    }

    private func growthFile(_ change: FileGrowth, showsPath: Bool) -> some View {
        growthRow(change.entry, bytes: change.bytes, detail: change.observed.formatted(StorageStyle.dateAndTime),
                  showsPath: showsPath)
            .contextMenu {
                if let url = model.previewURL(for: change.entry) {
                    Button("Preview") { growthPreview = url }
                }
                if change.entry.parent != nil {
                    Button("Open Containing Folder") { model.openContainingFolder(of: change.entry) }
                }
            }
    }

    private func growthRow(_ entry: StorageEntry, bytes: Int64, detail: String, showsPath: Bool = true) -> some View {
        let size = StorageStyle.size(bytes)
        let action = entry.isFolder ? "Open in Folders" : "Show in Finder"
        return Button {
            model.activate(entry)
        } label: {
            HStack(spacing: 9) {
                Image(systemName: entry.isFolder ? "folder" : "doc")
                    .foregroundStyle(.secondary)
                    .frame(width: 16)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.id.path == entry.id.tree.root ? model.volumeName : entry.name)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                    if showsPath, let parent = entry.parent {
                        Text(StorageStyle.location(parent))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .truncationMode(.middle)
                            .lineLimit(1)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("+\(size)")
                        .font(.callout.weight(.semibold).monospacedDigit())
                        .accessibilityLabel("\(size) added")
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .fixedSize()
                Image(systemName: entry.isFolder ? "chevron.right" : "arrow.up.right")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(action)
        .accessibilityHint(action)
    }

    private func ranking(_ title: String, entries: [StorageEntry]?, folders: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                .padding(.bottom, 8)
            Text(folders ? "One folder per branch" : "By disk usage")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.bottom, 8)
            let visible = entries?.filter { !model.hidesRemovedEntry($0) }
            if visible == nil {
                ProgressView().controlSize(.small)
                    .accessibilityLabel("Loading \(title)")
            } else if visible?.isEmpty == true {
                Text("No indexed items.").font(.callout).foregroundStyle(.secondary)
            }
            ForEach(visible ?? []) { entry in
                Divider()
                Button {
                    if folders { model.openFolder(entry.id) }
                    else { model.reveal([entry]) }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: folders ? "folder" : "doc")
                            .foregroundStyle(.secondary)
                            .frame(width: 16)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.name).font(.callout.weight(.medium)).lineLimit(1)
                            if let parent = entry.parent {
                                Text(StorageStyle.location(parent))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .truncationMode(.middle)
                                    .lineLimit(1)
                            }
                        }
                        Spacer()
                        DiskUsageLabel(usage: model.diskUsage(for: entry)).font(.callout)
                        Image(systemName: folders ? "chevron.right" : "arrow.up.right")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(folders ? "Browse Folder" : "Show in Finder")
                .accessibilityHint(folders ? "Opens the folder" : "Shows the file in Finder")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct StorageHistoryView: View, Equatable {
    let history: [StorageSample]
    let days: Int
    @State private var dateSelection: Date?

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.days == rhs.days && lhs.history == rhs.history }

    var body: some View {
        let hour = floor(Date.now.timeIntervalSince1970 / 3_600) * 3_600
        let cutoff = Date(timeIntervalSince1970: hour - Double(days) * 86_400)
        let samples = history.filter { $0.date >= cutoff }
        let active = dateSelection.flatMap { date in
            samples.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
        }
        return VStack(alignment: .leading, spacing: 10) {
            if samples.count < 2 {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Storage History Is Building").font(.subheadline.weight(.medium))
                    Text("The chart appears once SpaceTrail has data from two different hours.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
                .padding(.horizontal, 14)
                .background(.quaternary.opacity(0.27), in: RoundedRectangle(cornerRadius: 8))
            } else {
                Text(active.map {
                    let date = $0.date.formatted(.dateTime.day().month().hour().minute().locale(StorageStyle.locale))
                    return "\(date) · \(StorageStyle.size($0.used)) used"
                } ?? measuredChange(samples))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                Chart {
                    ForEach(samples) { sample in
                        LineMark(x: .value("Date", sample.date), y: .value("Used Space", sample.used))
                            .lineStyle(StrokeStyle(lineWidth: 2))
                            .foregroundStyle(StorageStyle.accent)
                            .accessibilityLabel(sample.date.formatted(StorageStyle.dateAndTime))
                            .accessibilityValue(StorageStyle.size(sample.used))
                    }
                    if let active {
                        RuleMark(x: .value("Selected Date", active.date)).foregroundStyle(.secondary.opacity(0.35))
                        PointMark(x: .value("Selected Date", active.date), y: .value("Used Space", active.used))
                            .foregroundStyle(StorageStyle.accent)
                            .symbolSize(32)
                    }
                }
                .chartYScale(domain: chartDomain(samples))
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let bytes = value.as(Int64.self) { Text(StorageStyle.size(bytes)) }
                            else if let bytes = value.as(Double.self) { Text(StorageStyle.size(Int64(bytes))) }
                        }
                    }
                }
                .chartXSelection(value: $dateSelection)
                .frame(height: 165)
                .accessibilityLabel("Disk Usage Chart")
            }
        }
        .onChange(of: days) { _, _ in dateSelection = nil }
    }

    private func measuredChange(_ samples: [StorageSample]) -> String {
        guard let first = samples.first, let last = samples.last, first.capacity == last.capacity else {
            return "Measured disk usage"
        }
        let date = first.date.formatted(StorageStyle.dateAndTime)
        let change = last.used - first.used
        if change == 0 { return "No net change since \(date)" }
        let direction = change > 0 ? "more" : "less"
        return "\(StorageStyle.size(abs(change))) \(direction) used since \(date)"
    }

    private func chartDomain(_ samples: [StorageSample]) -> ClosedRange<Int64> {
        let minimum = samples.map(\.used).min() ?? 0
        let maximum = samples.map(\.used).max() ?? 0
        let margin = max((maximum - minimum) / 6, 100_000_000)
        return max(0, minimum - margin)...(maximum + margin)
    }
}
