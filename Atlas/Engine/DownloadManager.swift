import Foundation
import UIKit
import WebKit

@Observable
@MainActor
final class DownloadManager: NSObject, WKDownloadDelegate {
    var items: [DownloadItem] = []
    var pendingPrompt: PendingDownloadPrompt?
    private var pillQueue: [UUID] = []

    @ObservationIgnored var onStateChange: (() -> Void)?
    @ObservationIgnored private var activeDownloads: [UUID: WKDownload] = [:]
    @ObservationIgnored private var idByDownload: [ObjectIdentifier: UUID] = [:]
    @ObservationIgnored private var progressObservations: [UUID: [NSKeyValueObservation]] = [:]
    @ObservationIgnored private var resumeDataByID: [UUID: Data] = [:]
    @ObservationIgnored private var tabIDByID: [UUID: UUID] = [:]
    @ObservationIgnored private var cancellationTasks: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var retryAttempts: [UUID: UUID] = [:]
    @ObservationIgnored private var progressAttempts: [UUID: UUID] = [:]
    @ObservationIgnored private var destinations: [UUID: URL] = [:]
    @ObservationIgnored private var fakeTasks: [UUID: Task<Void, Never>] = [:]

    var activeCount: Int {
        items.count { $0.status == .inProgress }
    }

    var activeItems: [DownloadItem] {
        items.filter { $0.status == .inProgress }
    }

    var finishedItems: [DownloadItem] {
        items.filter { $0.status != .inProgress }
    }

    var pillItem: DownloadItem? {
        guard let id = pillQueue.first else { return nil }
        return items.first { $0.id == id }
    }

    var pillQueueCount: Int { pillQueue.count }

    var additionalPillItems: [DownloadItem] {
        pillQueue.dropFirst().prefix(2).compactMap { id in items.first { $0.id == id } }
    }

    private func enqueuePill(_ id: UUID) {
        guard !pillQueue.contains(id) else { return }
        pillQueue.append(id)
    }

    func restore(_ persisted: [DownloadItem]) {
        // Any downloads that were still in progress when the app terminated become failed/interrupted.
        pillQueue.removeAll()
        items = persisted.map { item in
            var copy = item
            if copy.status == .inProgress {
                copy.status = .failed
                copy.errorMessage = "Interrupted"
            }
            return copy
        }
    }

    var persistableItems: [DownloadItem] {
        items.filter { !$0.isPrivate }
    }

    // MARK: - Confirmation Prompt

    func requestConfirmation(
        filename: String,
        url: URL?,
        expectedBytes: Int64,
        mimeType: String?,
        onConfirm: @escaping @MainActor () -> Void,
        onCancel: @escaping @MainActor () -> Void
    ) {
        if let existing = pendingPrompt {
            existing.cancel()
        }
        let cleanName = Self.sanitizeFilename(filename, fallbackURL: url)
        pendingPrompt = PendingDownloadPrompt(
            filename: cleanName,
            host: url?.host ?? "",
            expectedBytes: expectedBytes,
            mimeType: mimeType,
            onConfirm: onConfirm,
            onCancel: onCancel
        )
    }

    func confirmPendingPrompt() {
        guard let prompt = pendingPrompt else { return }
        pendingPrompt = nil
        prompt.confirm()
    }

    func cancelPendingPrompt() {
        guard let prompt = pendingPrompt else { return }
        pendingPrompt = nil
        prompt.cancel()
    }

    // MARK: - Attach & Start Downloads

    func attach(
        _ download: WKDownload,
        tabID: UUID,
        isPrivate: Bool,
        suggestedFilename: String? = nil,
        expectedBytes: Int64 = -1,
        mimeType: String? = nil,
        existingItemID: UUID? = nil
    ) {
        let id = existingItemID ?? UUID()
        let url = download.originalRequest?.url
        let initialName = Self.sanitizeFilename(suggestedFilename ?? url?.lastPathComponent ?? "", fallbackURL: url)

        if let idx = items.firstIndex(where: { $0.id == id }) {
            items[idx].status = .inProgress
            items[idx].errorMessage = nil
            items[idx].bytesReceived = 0
            if expectedBytes > 0 { items[idx].expectedBytes = expectedBytes }
            if let mimeType { items[idx].mimeType = mimeType }
        } else {
            let item = DownloadItem(
                id: id,
                filename: initialName,
                relativePath: "",
                sourceURLString: url?.absoluteString ?? "",
                mimeType: mimeType,
                status: .inProgress,
                bytesReceived: 0,
                expectedBytes: expectedBytes,
                createdAt: Date(),
                completedAt: nil,
                errorMessage: nil,
                isPrivate: isPrivate
            )
            items.insert(item, at: 0)
        }

        download.delegate = self
        activeDownloads[id] = download
        idByDownload[ObjectIdentifier(download)] = id
        tabIDByID[id] = tabID
        resumeDataByID.removeValue(forKey: id)
        observeProgress(for: download, id: id)

        if existingItemID == nil { enqueuePill(id) }
        onStateChange?()
    }

    func startDirectDownload(url: URL, in webView: WKWebView, tabID: UUID, isPrivate: Bool) {
        Task { [weak self, weak webView] in
            guard let self, let webView else { return }
            let download = await webView.startDownload(using: URLRequest(url: url))
            self.attach(download, tabID: tabID, isPrivate: isPrivate)
        }
    }

    func startFakeDownload(
        filename: String = "atlas-debug-1gb.zip",
        totalBytes: Int64 = 1_000_000_000,
        durationSeconds: Double = 25
    ) {
        let id = UUID()
        let item = DownloadItem(
            id: id,
            filename: filename,
            relativePath: "",
            sourceURLString: "https://debug.atlas.local/\(filename)",
            mimeType: "application/zip",
            status: .inProgress,
            bytesReceived: 0,
            expectedBytes: totalBytes,
            createdAt: Date(),
            completedAt: nil,
            errorMessage: nil,
            isPrivate: true
        )
        items.insert(item, at: 0)
        enqueuePill(id)
        onStateChange?()

        let interval: Double = 0.2
        let steps = max(1, Int((durationSeconds / interval).rounded()))
        let bytesPerStep = max(1, totalBytes / Int64(steps))

        let task = Task { @MainActor [weak self] in
            for step in 1...steps {
                try? await Task.sleep(for: .milliseconds(Int(interval * 1000)))
                guard let self, !Task.isCancelled else { return }
                guard let idx = self.items.firstIndex(where: { $0.id == id }),
                      self.items[idx].status == .inProgress else {
                    self.fakeTasks.removeValue(forKey: id)
                    return
                }
                let nextBytes = step == steps ? totalBytes : min(totalBytes, Int64(step) * bytesPerStep)
                self.items[idx].bytesReceived = nextBytes
            }

            guard let self, !Task.isCancelled else { return }
            self.fakeTasks.removeValue(forKey: id)
            if let idx = self.items.firstIndex(where: { $0.id == id }),
               self.items[idx].status == .inProgress {
                self.items[idx].bytesReceived = totalBytes
                self.items[idx].status = .completed
                self.items[idx].completedAt = Date()
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                self.onStateChange?()
            }
        }
        fakeTasks[id] = task
    }

    // MARK: - Actions

    func cancel(id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id && $0.status == .inProgress }) else { return }

        if let download = activeDownloads[id] {
            cleanupTracking(for: id, download: download)
            cancellationTasks[id] = Task { @MainActor [weak self] in
                let resumeData: Data? = await withCheckedContinuation { continuation in
                    download.cancel { continuation.resume(returning: $0) }
                }
                guard let self, !Task.isCancelled else { return }
                self.resumeDataByID[id] = resumeData
                self.cancellationTasks.removeValue(forKey: id)
            }
        }

        fakeTasks.removeValue(forKey: id)?.cancel()
        retryAttempts.removeValue(forKey: id)
        items[index].status = .cancelled
        items[index].errorMessage = nil
        pillQueue.removeAll { $0 == id }
        onStateChange?()
    }

    func retry(id: UUID, fallbackWebView: WKWebView?, fallbackTabID: UUID?) {
        guard let index = items.firstIndex(where: { $0.id == id }),
              items[index].status != .inProgress else { return }
        let item = items[index]

        let target: (WKWebView, UUID)
        if let tabID = tabIDByID[id], let original = WebViewManager.shared.existingWebView(for: tabID) {
            target = (original, tabID)
        } else if let fallbackWebView, let fallbackTabID,
                  fallbackWebView.configuration.websiteDataStore.isPersistent == !item.isPrivate {
            target = (fallbackWebView, fallbackTabID)
        } else {
            let message = item.isPrivate
                ? "Open a private tab to retry this download."
                : "Open a regular tab to retry this download."
            recordFailure(id: id, message: message)
            return
        }

        let attempt = UUID()
        let cancellation = cancellationTasks[id]
        retryAttempts[id] = attempt
        items[index].status = .inProgress
        items[index].errorMessage = nil
        items[index].bytesReceived = 0
        items[index].completedAt = nil
        enqueuePill(id)

        Task { [weak self] in
            await cancellation?.value
            guard let self, self.retryAttempts[id] == attempt else { return }

            let download: WKDownload
            if let resumeData = self.resumeDataByID.removeValue(forKey: id) {
                download = await target.0.resumeDownload(fromResumeData: resumeData)
            } else if let url = URL(string: item.sourceURLString), url.scheme != nil {
                download = await target.0.startDownload(using: URLRequest(url: url))
            } else {
                self.recordFailure(id: id, message: "The original download URL is unavailable.")
                return
            }

            guard self.retryAttempts[id] == attempt else {
                _ = await download.cancel()
                return
            }
            self.retryAttempts.removeValue(forKey: id)
            self.attach(
                download,
                tabID: target.1,
                isPrivate: item.isPrivate,
                suggestedFilename: item.filename,
                expectedBytes: item.expectedBytes,
                mimeType: item.mimeType,
                existingItemID: id
            )
        }
        onStateChange?()
    }

    private func recordFailure(id: UUID, message: String) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        retryAttempts.removeValue(forKey: id)
        items[index].status = .failed
        items[index].errorMessage = message
        items[index].completedAt = nil
        enqueuePill(id)
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        onStateChange?()
    }

    func delete(id: UUID, removeFile: Bool) {
        retryAttempts.removeValue(forKey: id)
        cancellationTasks.removeValue(forKey: id)?.cancel()
        if let fakeTask = fakeTasks.removeValue(forKey: id) {
            fakeTask.cancel()
        }
        if let active = activeDownloads[id] {
            cleanupTracking(for: id, download: active)
            active.cancel()
        }
        if let idx = items.firstIndex(where: { $0.id == id }) {
            let item = items.remove(at: idx)
            if removeFile && item.fileExists {
                try? FileManager.default.removeItem(at: item.fileURL)
            }
        }
        resumeDataByID.removeValue(forKey: id)
        tabIDByID.removeValue(forKey: id)
        pillQueue.removeAll { $0 == id }
        onStateChange?()
    }

    func clearFinished(deleteFiles: Bool) {
        let toRemove = items.filter { $0.status != .inProgress }
        for item in toRemove {
            if deleteFiles && item.fileExists {
                try? FileManager.default.removeItem(at: item.fileURL)
            }
            cancellationTasks.removeValue(forKey: item.id)?.cancel()
            resumeDataByID.removeValue(forKey: item.id)
            tabIDByID.removeValue(forKey: item.id)
        }
        items.removeAll { $0.status != .inProgress }
        let removedIDs = Set(toRemove.map(\.id))
        pillQueue.removeAll { removedIDs.contains($0) }
        onStateChange?()
    }

    func dismissPill(id: UUID? = nil) {
        guard let current = pillQueue.first, id == nil || id == current else { return }
        pillQueue.removeFirst()
    }

    // MARK: - WKDownloadDelegate

    func download(
        _ download: WKDownload,
        decideDestinationUsing response: URLResponse,
        suggestedFilename: String
    ) async -> URL? {
        guard let id = idByDownload[ObjectIdentifier(download)] else { return nil }

        let dir = DownloadItem.downloadsDirectory
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            cleanupTracking(for: id, download: download)
            recordFailure(id: id, message: "Couldn’t create the Downloads folder. \(error.localizedDescription)")
            return nil
        }

        let sanitized = Self.sanitizeFilename(suggestedFilename, fallbackURL: response.url)
        let destination = Self.uniqueDestinationURL(in: dir, filename: sanitized, reserved: Set(destinations.values))
        destinations[id] = destination

        if let idx = items.firstIndex(where: { $0.id == id }) {
            items[idx].filename = destination.lastPathComponent
            items[idx].relativePath = destination.lastPathComponent
            if let url = response.url?.absoluteString, !url.isEmpty {
                items[idx].sourceURLString = url
            }
            if let mime = response.mimeType, !mime.isEmpty {
                items[idx].mimeType = mime
            }
            if response.expectedContentLength > 0 {
                items[idx].expectedBytes = response.expectedContentLength
            }
        }
        onStateChange?()
        return destination
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let id = idByDownload[ObjectIdentifier(download)] else { return }
        cleanupTracking(for: id, download: download)
        resumeDataByID.removeValue(forKey: id)

        if let idx = items.firstIndex(where: { $0.id == id }) {
            items[idx].status = .completed
            items[idx].completedAt = Date()
            if items[idx].expectedBytes > 0 {
                items[idx].bytesReceived = items[idx].expectedBytes
            }
        }

        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onStateChange?()
    }

    func download(_ download: WKDownload, didFailWithError error: any Error, resumeData: Data?) {
        guard let id = idByDownload[ObjectIdentifier(download)] else { return }
        cleanupTracking(for: id, download: download)

        if let resumeData {
            resumeDataByID[id] = resumeData
        }

        let nsError = error as NSError
        let isCancelled = nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled
        if let idx = items.firstIndex(where: { $0.id == id }) {
            items[idx].status = isCancelled ? .cancelled : .failed
            items[idx].errorMessage = isCancelled ? nil : error.localizedDescription
        }

        if isCancelled {
            pillQueue.removeAll { $0 == id }
        } else {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
        onStateChange?()
    }

    // MARK: - Helpers

    private func observeProgress(for download: WKDownload, id: UUID) {
        let attempt = UUID()
        progressAttempts[id] = attempt
        let progress = download.progress
        let obs1 = progress.observe(\.completedUnitCount, options: [.new]) { [weak self] prog, _ in
            let completed = prog.completedUnitCount
            let total = prog.totalUnitCount
            Task { @MainActor [weak self] in
                self?.updateProgress(id: id, attempt: attempt, completed: completed, total: total)
            }
        }
        let obs2 = progress.observe(\.totalUnitCount, options: [.new]) { [weak self] prog, _ in
            let completed = prog.completedUnitCount
            let total = prog.totalUnitCount
            Task { @MainActor [weak self] in
                self?.updateProgress(id: id, attempt: attempt, completed: completed, total: total)
            }
        }
        progressObservations[id] = [obs1, obs2]
    }

    private func updateProgress(id: UUID, attempt: UUID, completed: Int64, total: Int64) {
        guard progressAttempts[id] == attempt,
              let idx = items.firstIndex(where: { $0.id == id }),
              items[idx].status == .inProgress else { return }
        items[idx].bytesReceived = max(0, completed)
        if total > 0 {
            items[idx].expectedBytes = total
        }
    }

    private func cleanupTracking(for id: UUID, download: WKDownload) {
        progressAttempts.removeValue(forKey: id)
        destinations.removeValue(forKey: id)
        progressObservations.removeValue(forKey: id)?.forEach { $0.invalidate() }
        activeDownloads.removeValue(forKey: id)
        idByDownload.removeValue(forKey: ObjectIdentifier(download))
    }

    static func sanitizeFilename(_ raw: String, fallbackURL: URL?) -> String {
        let candidate = raw.isEmpty ? (fallbackURL?.lastPathComponent ?? "") : raw
        let cleaned = candidate
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty || cleaned == "." || cleaned == ".." {
            return "Download"
        }
        return cleaned
    }

    static func uniqueDestinationURL(in directory: URL, filename: String, reserved: Set<URL> = []) -> URL {
        let fm = FileManager.default
        let initial = directory.appendingPathComponent(filename)
        if !reserved.contains(initial) && !fm.fileExists(atPath: initial.path) {
            return initial
        }

        let nsName = filename as NSString
        let ext = nsName.pathExtension
        let stem = ext.isEmpty ? filename : nsName.deletingPathExtension

        for n in 2...9999 {
            let candidateName = ext.isEmpty ? "\(stem) (\(n))" : "\(stem) (\(n)).\(ext)"
            let candidateURL = directory.appendingPathComponent(candidateName)
            if !reserved.contains(candidateURL) && !fm.fileExists(atPath: candidateURL.path) {
                return candidateURL
            }
        }
        return directory.appendingPathComponent("\(UUID().uuidString)-\(filename)")
    }
}
