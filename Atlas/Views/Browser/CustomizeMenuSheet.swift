import SwiftUI

enum SiteMenuAction: String, CaseIterable, Identifiable, Codable, Hashable {
    case findOnPage = "findOnPage"
    case pageZoom = "pageZoom"
    case contentBlockers = "contentBlockers"
    case hideItems = "hideItems"
    case readerMode = "readerMode"
    case pinTab = "pinTab"
    case copyLink = "copyLink"
    case developerTools = "developerTools"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .findOnPage: return "Find on Page"
        case .pageZoom: return "Page Zoom"
        case .contentBlockers: return "Content Blockers"
        case .hideItems: return "Hide Distracting Items"
        case .readerMode: return "Reader Mode"
        case .pinTab: return "Pin Tab"
        case .copyLink: return "Copy Link"
        case .developerTools: return "Developer Tools"
        }
    }

    var systemImage: String {
        switch self {
        case .findOnPage: return "doc.text.magnifyingglass"
        case .pageZoom: return "plus.magnifyingglass"
        case .contentBlockers: return "shield.slash"
        case .hideItems: return "eye.slash"
        case .readerMode: return "doc.plaintext"
        case .pinTab: return "pin"
        case .copyLink: return "doc.on.doc"
        case .developerTools: return "wrench.and.screwdriver"
        }
    }

    static let defaultFavorites: [SiteMenuAction] = [
        .findOnPage, .pageZoom
    ]
}

struct CustomizeMenuSheet: View {
    @Bindable var store: BrowserStore
    @Environment(\.dismiss) private var dismiss

    private var availableActions: [SiteMenuAction] {
        SiteMenuAction.allCases.filter { !store.favoriteMenuActions.contains($0) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Favorites") {
                    ForEach(store.favoriteMenuActions) { action in
                        actionRow(action, included: true)
                    }
                    .onMove { from, to in
                        store.favoriteMenuActions.move(fromOffsets: from, toOffset: to)
                    }
                }
                Section("More Actions") {
                    ForEach(availableActions) { action in
                        actionRow(action, included: false)
                    }
                }
            }
            .navigationTitle("Customize Menu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { dismiss() }
                }
            }
        }
        .tint(AtlasColors.control)
    }

    private func actionRow(_ action: SiteMenuAction, included: Bool) -> some View {
        Button {
            withAnimation(.snappy) {
                if included {
                    store.favoriteMenuActions.removeAll { $0 == action }
                } else if !store.favoriteMenuActions.contains(action) {
                    store.favoriteMenuActions.append(action)
                }
            }
        } label: {
            HStack {
                Label(action.title, systemImage: action.systemImage)
                Spacer()
                Image(systemName: included ? "minus.circle" : "plus.circle")
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel((included ? "Remove " : "Add ") + action.title)
    }
}
