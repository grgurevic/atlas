import SwiftUI

struct InspectedElement: Identifiable, Sendable, Equatable {
    let id = UUID()
    let selector: String
    let breadcrumb: [String]
    let tagName: String
    let textPreview: String
    let x: Int
    let y: Int
    let width: Int
    let height: Int
    let viewportWidth: Int
    let pageURL: String

    func formattedPrompt(note: String) -> String {
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let labelPart = textPreview.isEmpty ? "" : " \"\(textPreview)\""
        var lines: [String] = [
            "Fix this in the site's source. I marked it in Atlas on my iPhone at \(pageURL).",
            ""
        ]
        if !trimmedNote.isEmpty {
            lines.append("My note: \(trimmedNote)")
        }
        lines.append("Element: \(selector)\(labelPart)")
        lines.append("Box: \(width) x \(height) CSS px at (\(x), \(y)) from the top left of the viewport.")
        lines.append("Fixed when: the problem I described no longer occurs at \(viewportWidth) px wide.")
        return lines.joined(separator: "\n")
    }
}
