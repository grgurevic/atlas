import SwiftUI

struct BookmarkItem: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var urlString: String
    var title: String
    var folder: String
    var createdAt: Date

    var host: String {
        URL(string: urlString)?.host?.replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression) ?? urlString
    }
}
