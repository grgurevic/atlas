import SwiftUI

enum ReaderTheme: String, CaseIterable, Identifiable {
    case paper = "Paper"
    case sepia = "Sepia"
    case night = "Night"
    var id: String { rawValue }

    var bg: Color {
        switch self {
        case .paper: return Color(.systemBackground)
        case .sepia: return Color(hex: "#F6EFE2")
        case .night: return Color(hex: "#141518")
        }
    }
    var fg: Color {
        switch self {
        case .paper: return .primary
        case .sepia: return Color(hex: "#382F25")
        case .night: return Color(hex: "#E6E6EA")
        }
    }
}
