import SwiftUI

struct LinkPreviewRequest: Identifiable, Sendable {
    let id = UUID()
    let url: URL
    let title: String
}
