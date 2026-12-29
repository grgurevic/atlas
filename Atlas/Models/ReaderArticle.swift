import SwiftUI

struct ReaderArticle: Identifiable, Sendable {
    let id = UUID()
    let title: String
    let byline: String
    let domain: String
    let paragraphs: [String]
    let wordCount: Int
}
