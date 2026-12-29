import Foundation
import UniformTypeIdentifiers

enum DownloadStatus: String, Codable, Sendable, Equatable {
    case inProgress
    case completed
    case failed
    case cancelled
}

struct DownloadItem: Identifiable, Codable, Sendable, Equatable {
    let id: UUID
    var filename: String
    var relativePath: String
    var sourceURLString: String
    var mimeType: String?
    var status: DownloadStatus
    var bytesReceived: Int64
    var expectedBytes: Int64
    var createdAt: Date
    var completedAt: Date?
    var errorMessage: String?
    var isPrivate: Bool

    var fileURL: URL {
        Self.downloadsDirectory.appendingPathComponent(relativePath)
    }

    var fileExists: Bool {
        !relativePath.isEmpty && FileManager.default.fileExists(atPath: fileURL.path)
    }

    var progress: Double? {
        guard expectedBytes > 0 else { return nil }
        return min(1.0, max(0.0, Double(bytesReceived) / Double(expectedBytes)))
    }

    var displayHost: String {
        URL(string: sourceURLString)?.host ?? sourceURLString
    }

    var fileExtensionLabel: String {
        let ext = (filename as NSString).pathExtension.uppercased()
        if !ext.isEmpty { return ext }
        if let mimeType, let utType = UTType(mimeType: mimeType), let ext = utType.preferredFilenameExtension {
            return ext.uppercased()
        }
        return "FILE"
    }

    var formattedProgress: String {
        switch status {
        case .inProgress:
            if expectedBytes > 0 {
                let done = ByteCountFormatter.string(fromByteCount: bytesReceived, countStyle: .file)
                let total = ByteCountFormatter.string(fromByteCount: expectedBytes, countStyle: .file)
                return "\(done) of \(total)"
            } else if bytesReceived > 0 {
                return ByteCountFormatter.string(fromByteCount: bytesReceived, countStyle: .file)
            } else {
                return "Starting…"
            }
        case .completed:
            let sizeBytes = actualFileSize ?? (expectedBytes > 0 ? expectedBytes : bytesReceived)
            if sizeBytes > 0 {
                return ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
            }
            return "Downloaded"
        case .failed:
            return errorMessage ?? "Download failed"
        case .cancelled:
            return "Cancelled"
        }
    }

    var iconSymbol: String {
        let ext = (filename as NSString).pathExtension.lowercased()
        let type = UTType(filenameExtension: ext) ?? mimeType.flatMap { UTType(mimeType: $0) }

        if let type {
            if type.conforms(to: .pdf) { return "doc.richtext" }
            if type.conforms(to: .image) { return "photo" }
            if type.conforms(to: .movie) || type.conforms(to: .video) { return "film" }
            if type.conforms(to: .audio) { return "waveform" }
            if type.conforms(to: .archive) || type.conforms(to: .zip) || type.conforms(to: .gzip) { return "doc.zipper" }
            if type.conforms(to: .sourceCode) || type.conforms(to: .json) || type.conforms(to: .xml) { return "chevron.left.forwardslash.chevron.right" }
            if type.conforms(to: .spreadsheet) { return "tablecells" }
            if type.conforms(to: .presentation) { return "play.rectangle" }
            if type.conforms(to: .plainText) || type.conforms(to: .rtf) { return "doc.text" }
        }

        switch ext {
        case "dmg", "pkg", "ipa", "apk": return "shippingbox"
        case "epub", "mobi": return "book"
        case "ttf", "otf", "woff", "woff2": return "textformat"
        default: return "doc"
        }
    }

    private var actualFileSize: Int64? {
        guard fileExists,
              let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
              let size = attrs[.size] as? NSNumber else { return nil }
        return size.int64Value
    }

    static var downloadsDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docs.appendingPathComponent("Downloads", isDirectory: true)
    }
}
