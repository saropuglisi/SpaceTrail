import SpaceTrailCore
import SwiftUI

/// Names of items that no longer exist, so there are no file actions here.
struct DeletedResultsView: View {
    let items: [DeletedItem]

    var body: some View {
        List {
            Section("Deleted") {
                ForEach(items) { item in
                    HStack(spacing: 10) {
                        Image(systemName: item.isFolder ? "folder" : "doc")
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.name).lineLimit(1).truncationMode(.middle)
                            Text(StorageStyle.location((item.path as NSString).deletingLastPathComponent))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer(minLength: 12)
                        // A folder's contents are removed first, so its saved size is not meaningful.
                        if !item.isFolder {
                            Text(StorageStyle.size(item.size)).monospacedDigit()
                        }
                        Text(item.deletedAt, format: StorageStyle.dateAndTime)
                            .foregroundStyle(.secondary)
                    }
                    .help(item.path)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .listStyle(.inset)
    }
}
