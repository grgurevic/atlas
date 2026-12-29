import SwiftUI

struct PageSummaryResult: Identifiable, Sendable {

    let id = UUID()
    let title: String
    let domain: String
    let wordCount: Int
    let lead: String
    let sections: [SummarySection]
    let usedAppleIntelligence: Bool
}
