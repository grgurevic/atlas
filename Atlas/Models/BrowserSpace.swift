import SwiftUI

struct BrowserSpace: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var name: String
    var shortLabel: String
    var colorHex: String
    var separateSignIns: Bool

    var color: Color {
        Color(hex: colorHex)
    }

    static let personalID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
    static let workID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
    static let travelID = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!

    static let defaults: [BrowserSpace] = [
        BrowserSpace(id: personalID, name: "Personal", shortLabel: "P", colorHex: "#6B7CF5", separateSignIns: false),
        BrowserSpace(id: workID, name: "Work", shortLabel: "W", colorHex: "#E57A1F", separateSignIns: true),
        BrowserSpace(id: travelID, name: "Travel", shortLabel: "T", colorHex: "#2AA952", separateSignIns: false),
    ]
}
