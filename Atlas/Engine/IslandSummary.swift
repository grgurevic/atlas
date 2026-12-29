import SwiftUI

@MainActor @Observable
final class IslandSummary {
    private(set) var id: UUID?
    private(set) var tabID: UUID?
    private(set) var result: PageSummaryResult?
    private(set) var messages: [IslandChatMessage] = []
    private(set) var isAnswering = false
    var sourceText: String = ""
    var screenshot: UIImage?
    var initialScale: CGFloat = 1
    var isExpandedView = false

    func begin(tab: BrowserTab, image: UIImage?, scale: CGFloat) {
        id = UUID()
        tabID = tab.id
        result = nil
        messages = []
        isAnswering = false
        sourceText = ""
        isExpandedView = false
        initialScale = scale
        screenshot = image
    }

    func retry() {
        result = nil
        messages = []
        isAnswering = false
        screenshot = nil
    }

    func finish(_ summary: PageSummaryResult) {
        result = summary
    }

    func appendUserMessage(_ text: String) {
        messages.append(IslandChatMessage(role: .user, text: text))
        isAnswering = true
    }

    @discardableResult
    func beginStreamingAssistantMessage() -> UUID {
        let message = IslandChatMessage(role: .assistant, text: "")
        messages.append(message)
        return message.id
    }

    func updateStreamingAssistantMessage(id: UUID, text: String) {
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        messages[index].text = text
    }

    func finishStreamingAssistantMessage(id: UUID, finalText: String) {
        isAnswering = false
        let trimmed = finalText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let index = messages.firstIndex(where: { $0.id == id }) else {
            if !trimmed.isEmpty {
                messages.append(IslandChatMessage(role: .assistant, text: trimmed))
            }
            return
        }
        if trimmed.isEmpty {
            messages.remove(at: index)
        } else {
            messages[index].text = trimmed
        }
    }

    func clear() {
        id = nil
        tabID = nil
        result = nil
        messages = []
        isAnswering = false
        sourceText = ""
        isExpandedView = false
        screenshot = nil
    }
}
