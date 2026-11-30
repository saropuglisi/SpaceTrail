import AppKit
import SpaceTrailCore
import SwiftUI

struct DeletionSelection: Identifiable {
    let id = UUID()
    let entries: [StorageEntry]
}

struct DeletionSpace: Identifiable, Equatable, Sendable {
    let id = UUID()
    let change: VolumeSpace.AfterDeletion

    var message: String {
        switch change {
        case .measured(0): return "0 bytes gained so far"
        case .measured(let bytes): return "\(StorageStyle.size(bytes)) more free on disk"
        case .exceedsFileAllocation: return "Disk activity affected the free-space reading"
        case .unavailable: return "Free-space measurement unavailable"
        }
    }

    var showsIncrease: Bool {
        if case .measured(let bytes) = change { return bytes > 0 }
        return false
    }
}

struct DeletionSpaceNotice: View {
    let space: DeletionSpace

    var body: some View {
        Label {
            Text(space.message).font(.callout.weight(.semibold)).monospacedDigit()
        } icon: {
            Image(systemName: space.showsIncrease ? "checkmark.circle.fill" : "internaldrive")
                .foregroundStyle(StorageStyle.accent)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.secondary.opacity(0.2)))
        .accessibilityElement(children: .combine)
    }
}

struct ConfirmDeletionView: View {
    let entries: [StorageEntry]
    let previewSource: (StorageEntry) -> URL?
    let confirm: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var preview: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(entries.count == 1 ? "Permanently delete this file?" :
                    "Permanently delete \(StorageStyle.count(entries.count)) files?")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 4) {
                if entries.count > 1 {
                    let total = entries.reduce(Int64(0)) { sum, entry in
                        sum + min(entry.allocated, Int64.max - sum)
                    }
                    Text("\(StorageStyle.size(total)) allocated across selected files")
                        .fontWeight(.medium).monospacedDigit()
                }
                Text("Shared data and snapshots can keep space in use after deletion.")
                    .foregroundStyle(.secondary)
            }
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(entries) { entry in
                        if entry.id != entries.first?.id { Divider() }
                        fileRow(entry)
                    }
                }
                .padding(.horizontal, 10)
            }
            .frame(height: min(224, CGFloat(entries.count) * 45))
            .background(.quaternary.opacity(0.28), in: RoundedRectangle(cornerRadius: 7))
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Files to Delete")
            HStack(spacing: 8) {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.defaultAction)
                Button("Delete Permanently", role: .destructive, action: confirm)
            }
        }
        .padding(20)
        .frame(width: 478)
        .quickLookPreview($preview)
        .onExitCommand {
            if preview != nil { preview = nil }
            else { dismiss() }
        }
    }

    private func fileRow(_ entry: StorageEntry) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.name).fontWeight(.medium).lineLimit(1)
                Text(StorageStyle.location(entry.parent ?? entry.id.path))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            .help(entry.displayPath)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Text("\(StorageStyle.size(entry.allocated)) on disk")
                .font(.caption).monospacedDigit()
                .fixedSize()
                .help(DiskUsage.allocated(entry.allocated).explanation)
            if let url = previewSource(entry) {
                Button { preview = url } label: {
                    Label("Preview \(entry.name)", systemImage: "eye").labelStyle(.iconOnly)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.borderless)
                .help("Open in Quick Look")
            }
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .contain)
    }
}

struct DeletionFailuresView: View {
    let report: DeletionReport
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(report.method.failureTitle).font(.headline).accessibilityAddTraits(.isHeader)
            List(report.failures) { failure in
                VStack(alignment: .leading, spacing: 3) {
                    Text(failure.entry.name).fontWeight(.medium)
                    Text(StorageStyle.location(failure.entry.parent ?? failure.entry.id.path))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    Text(failure.reason).font(.callout).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
            }
            .listStyle(.inset)
            .frame(height: min(280, CGFloat(report.failures.count) * 75 + 16))
            Button("Close") { dismiss() }
                .keyboardShortcut(.defaultAction)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(20)
        .frame(width: 478)
        .onExitCommand { dismiss() }
    }
}

struct DeletionStatusView: View {
    let model: DashboardModel
    @State private var showsFailures = false

    var body: some View {
        HStack(spacing: 8) {
            if let method = model.removalInProgress {
                ProgressView().controlSize(.small).accessibilityHidden(true)
                Text(method.progress)
            } else if let report = model.deletionReport {
                VStack(alignment: .leading, spacing: 3) {
                    Label(report.summary, systemImage: report.failures.isEmpty ? "checkmark.circle" : "exclamationmark.circle")
                    if report.hasItemsInTrash {
                        Text("Items still take up space in the Trash.")
                            .font(.caption)
                    }
                    if let reason = report.singleFailureReason {
                        Text(reason).font(.caption)
                    }
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                if report.hasItemsInTrash {
                    Button(report.trashDestinations.isEmpty ? "Open Trash" : "Show in Trash") {
                        if report.trashDestinations.isEmpty { NSWorkspace.shared.open(FileDeletion.trashDirectory) }
                        else { NSWorkspace.shared.activateFileViewerSelecting(report.trashDestinations) }
                    }
                    .fixedSize()
                }
                if !report.failures.isEmpty {
                    Button("Show Errors") { showsFailures = true }
                }
                Button { model.deletionReport = nil } label: {
                    Label("Dismiss Result", systemImage: "xmark").labelStyle(.iconOnly)
                }
            }
        }
        .foregroundStyle(.secondary)
        .font(.callout)
        .controlSize(.small)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(isPresented: $showsFailures) {
            if let report = model.deletionReport { DeletionFailuresView(report: report) }
        }
    }
}
