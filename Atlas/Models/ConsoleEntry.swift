import SwiftUI

struct ConsoleEntry: Identifiable, Sendable {
    let id = UUID()
    let level: ConsoleLevel
    let message: String
    let timestamp: Date
}
