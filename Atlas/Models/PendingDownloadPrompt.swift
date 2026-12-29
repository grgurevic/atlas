import Foundation

/// Ensures an async WebKit policy `decisionHandler` is invoked exactly once,
/// falling back to `.cancel` if the prompt is dismissed or deallocated unexpectedly.
final class OneShotDecision<Policy: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var handler: (@MainActor @Sendable (Policy) -> Void)?
    private let fallback: Policy

    init(fallback: Policy, handler: @escaping @MainActor @Sendable (Policy) -> Void) {
        self.fallback = fallback
        self.handler = handler
    }

    @MainActor
    func resolve(_ policy: Policy) {
        let taken = takeHandler()
        taken?(policy)
    }

    private func takeHandler() -> (@MainActor @Sendable (Policy) -> Void)? {
        lock.lock()
        defer { lock.unlock() }
        let current = handler
        handler = nil
        return current
    }

    deinit {
        if let remaining = takeHandler() {
            let fallback = self.fallback
            Task { @MainActor in
                remaining(fallback)
            }
        }
    }
}

@MainActor
struct PendingDownloadPrompt: Identifiable {
    let id = UUID()
    let filename: String
    let host: String
    let expectedBytes: Int64
    let mimeType: String?
    private let onConfirm: @MainActor () -> Void
    private let onCancel: @MainActor () -> Void

    init(
        filename: String,
        host: String,
        expectedBytes: Int64,
        mimeType: String?,
        onConfirm: @escaping @MainActor () -> Void,
        onCancel: @escaping @MainActor () -> Void
    ) {
        self.filename = filename
        self.host = host
        self.expectedBytes = expectedBytes
        self.mimeType = mimeType
        self.onConfirm = onConfirm
        self.onCancel = onCancel
    }

    var message: String {
        if expectedBytes > 0 {
            let size = ByteCountFormatter.string(fromByteCount: expectedBytes, countStyle: .file)
            return host.isEmpty ? size : "\(host) · \(size)"
        }
        return host.isEmpty ? "Save this file to Atlas Downloads." : host
    }

    func confirm() {
        onConfirm()
    }

    func cancel() {
        onCancel()
    }
}
