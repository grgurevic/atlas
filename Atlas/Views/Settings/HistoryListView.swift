import SwiftUI

struct HistoryListView: View {
    @Bindable var store: BrowserStore

    @State private var query = ""
    @State private var confirmClear = false

    private var matches: [HistoryEntry] {
        store.history.filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) || $0.urlString.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        List {
            if store.history.isEmpty {
                ContentUnavailableView("No History", systemImage: "clock", description: Text("Pages you visit appear here. Private tabs stay out of History."))
            } else {
                ForEach(matches) { entry in
                    Button {
                        store.openURLOrQuery(entry.urlString, inNewTab: true)
                        store.isShowingSettings = false
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.title)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(entry.host)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .swipeActions {
                        Button("Delete", role: .destructive) {
                            store.history.removeAll { $0.id == entry.id }
                            store.saveState()
                        }
                    }
                }
            }
        }
        .sheetBackdrop(store.debug)
        .scrollEdgeEffectStyle(.soft, for: .all)
        .navigationTitle("History")
        .searchable(text: $query)
        .confirmationDialog("Clear all browsing history?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear History", role: .destructive) {
                store.history.removeAll()
                store.saveState()
            }
        }
        .toolbar {
            if !store.history.isEmpty {
                ToolbarItem(placement: .destructiveAction) {
                    Button("Clear History", systemImage: "trash", role: .destructive) {
                        confirmClear = true
                    }
                    .labelStyle(.iconOnly)
                }
            }
        }
    }
}
