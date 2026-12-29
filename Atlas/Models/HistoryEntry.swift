import SwiftUI

struct HistoryEntry: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var urlString: String
    var title: String
    var visitedAt: Date

    var host: String {
        URL(string: urlString)?.host?.replacingOccurrences(of: "^www\\.", with: "", options: .regularExpression) ?? urlString
    }
}
