import SwiftUI

enum TabOverviewLayout: String, CaseIterable, Sendable {
    case stack
    case grid
    case list

    func pinchedIn() -> TabOverviewLayout {
        switch self {
        case .stack: return .grid
        case .grid: return .list
        case .list: return .list
        }
    }

    func spreadOut() -> TabOverviewLayout {
        switch self {
        case .list: return .grid
        case .grid: return .stack
        case .stack: return .stack
        }
    }
}
