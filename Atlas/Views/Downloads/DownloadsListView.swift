import QuickLook
import SwiftUI

struct DownloadsListView: View {
    @Bindable var store: BrowserStore
    @State private var previewURL: URL?

    var body: some View {
        List {
            if store.downloads.items.isEmpty {
                ContentUnavailableView(
                    "No Downloads",
                    systemImage: "arrow.down.circle",
                    description: Text("Files you download appear here and in the Files app under On My iPhone → Atlas → Downloads.")
                )
            } else {
                let active = store.downloads.activeItems
                if !active.isEmpty {
                    Section("Downloading") {
                        ForEach(active) { item in
                            activeRow(item)
                        }
                    }
                }

                let finished = store.downloads.finishedItems
                if !finished.isEmpty {
                    Section(active.isEmpty ? "Recent" : "Completed") {
                        ForEach(finished) { item in
                            finishedRow(item)
                        }
                        .onDelete { offsets in
                            for index in offsets {
                                store.downloads.delete(id: finished[index].id, removeFile: true)
                            }
                        }
                    }
                }
            }
        }
        .sheetBackdrop(store.debug)
        .scrollEdgeEffectStyle(.soft, for: .all)
        .navigationTitle("Downloads")
        .quickLookPreview($previewURL)
        .toolbar {
            if !store.downloads.finishedItems.isEmpty {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button("Clear List", systemImage: "list.bullet.rectangle") {
                            store.downloads.clearFinished(deleteFiles: false)
                        }
                        Button("Delete All Downloaded Files", systemImage: "trash", role: .destructive) {
                            store.downloads.clearFinished(deleteFiles: true)
                        }
                    } label: {
                        Image(systemName: "trash")
                    }
                    .tint(AtlasColors.control)
                    .accessibilityLabel("Clear Downloads")
                }
            }
        }
    }

    private func activeRow(_ item: DownloadItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Image(systemName: item.iconSymbol)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(AtlasColors.control)
                    .frame(width: 26)

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.filename)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Text("\(item.formattedProgress) · \(item.displayHost)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Button("Cancel", systemImage: "xmark.circle.fill") {
                    store.downloads.cancel(id: item.id)
                }
                .labelStyle(.iconOnly)
                .font(.system(size: 20))
                .foregroundStyle(.secondary)
                .buttonStyle(IconHitStyle())
            }

            DownloadProgressBar(
                progress: item.progress,
                dithered: store.debug.ditherDownloadBar,
                tint: AtlasColors.control,
                trackColor: Color.primary.opacity(0.14),
                height: 6.5
            )
        }
        .padding(.vertical, 4)
    }

    private func finishedRow(_ item: DownloadItem) -> some View {
        let canOpen = item.status == .completed && item.fileExists
        return HStack(spacing: 12) {
            Button {
                if canOpen {
                    previewURL = item.fileURL
                } else if item.status == .failed || item.status == .cancelled {
                    store.retryDownload(item.id)
                } else {
                    store.showToast("File was moved or deleted")
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: item.iconSymbol)
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(canOpen ? Color.primary : Color.secondary)
                        .frame(width: 26)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.filename)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(canOpen ? .primary : .secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        Text(subtitle(for: item, canOpen: canOpen))
                            .font(.caption)
                            .foregroundStyle(item.status == .failed ? AtlasColors.destructive : Color.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            if canOpen {
                ShareLink(item: item.fileURL) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Share \(item.filename)")
            } else if item.status == .failed || item.status == .cancelled {
                Button("Retry", systemImage: "arrow.clockwise") {
                    store.retryDownload(item.id)
                }
                .labelStyle(.iconOnly)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(AtlasColors.control)
                .frame(width: 44, height: 44)
                .buttonStyle(IconHitStyle())
            }
        }
        .contextMenu {
            if canOpen {
                Button("Preview", systemImage: "eye") {
                    previewURL = item.fileURL
                }
            }
            if !item.sourceURLString.isEmpty {
                Button("Copy Source Link", systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = item.sourceURLString
                    store.showToast("Link copied")
                }
            }
            if item.status == .failed || item.status == .cancelled || !item.fileExists {
                Button("Download Again", systemImage: "arrow.clockwise") {
                    store.retryDownload(item.id)
                }
            }
            Divider()
            Button("Delete", systemImage: "trash", role: .destructive) {
                store.downloads.delete(id: item.id, removeFile: true)
            }
        }
    }

    private func subtitle(for item: DownloadItem, canOpen: Bool) -> String {
        switch item.status {
        case .completed:
            if !canOpen {
                return "File removed · \(item.displayHost)"
            }
            return "\(item.fileExtensionLabel) · \(item.formattedProgress) · \(item.displayHost)"
        case .failed:
            return item.errorMessage ?? "Download failed"
        case .cancelled:
            return "Cancelled · \(item.displayHost)"
        case .inProgress:
            return item.formattedProgress
        }
    }
}
