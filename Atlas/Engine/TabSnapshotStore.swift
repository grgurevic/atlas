import UIKit

/// Safari/Chrome-style disk cache for tab preview thumbnails in `Library/Caches/TabSnapshots`.
/// Private tabs are never written to disk.
final class TabSnapshotStore: Sendable {
    static let shared = TabSnapshotStore()

    private let directory: URL
    private let queue = DispatchQueue(label: "Atlas.tabSnapshots", qos: .utility)

    private init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        self.directory = caches.appendingPathComponent("TabSnapshots", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    private func fileURL(for tabID: UUID) -> URL {
        directory.appendingPathComponent("\(tabID.uuidString).jpg")
    }

    func save(_ image: UIImage, for tabID: UUID) {
        let url = fileURL(for: tabID)
        queue.async {
            guard let data = image.jpegData(compressionQuality: 0.72) else { return }
            try? data.write(to: url, options: .atomic)
        }
    }

    func remove(for tabID: UUID) {
        let url = fileURL(for: tabID)
        queue.async {
            try? FileManager.default.removeItem(at: url)
        }
    }

    func loadAll(for tabIDs: [UUID]) async -> [UUID: UIImage] {
        let urls = tabIDs.map { ($0, fileURL(for: $0)) }
        return await withCheckedContinuation { continuation in
            queue.async {
                var loaded: [UUID: UIImage] = [:]
                for (id, url) in urls {
                    if let data = try? Data(contentsOf: url), let image = UIImage(data: data) {
                        loaded[id] = image
                    }
                }
                continuation.resume(returning: loaded)
            }
        }
    }

    func pruneOrphans(keeping validIDs: Set<UUID>) {
        let dir = directory
        queue.async {
            guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
                return
            }
            let keepNames = Set(validIDs.map { "\($0.uuidString).jpg" })
            for file in files where !keepNames.contains(file.lastPathComponent) {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }
}
