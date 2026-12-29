import SwiftUI

struct SummarySection: Identifiable, Sendable {
    let id = UUID()
    let heading: String
    let body: String
    let anchorText: String
}
