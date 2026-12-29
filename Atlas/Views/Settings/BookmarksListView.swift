import SwiftUI

struct BookmarksListView: View {
    @Bindable var store: BrowserStore

    private var appearance = BookmarkAppearance()
    @State private var query = ""
    @State private var editing: BookmarkItem?
    @State private var folder: String?

    private var folders: [String] {
        Set(store.bookmarks.map(\.folder)).sorted()
    }

    private var matches: [BookmarkItem] {
        appearance.sorted(store.bookmarks).filter { item in
            (folder == nil || folder == item.folder) &&
            (query.isEmpty || item.title.localizedCaseInsensitiveContains(query) ||
             item.urlString.localizedCaseInsensitiveContains(query))
        }
    }

    private func bookmark(_ item: BookmarkItem, tiles: Bool) -> some View {
        Button {
            store.openURLOrQuery(item.urlString, inNewTab: true)
            store.isShowingSettings = false
        } label: {
            BookmarkLabel(item: item, tiles: tiles)
                .padding(tiles ? 10 : 0)
                .frame(maxWidth: .infinity, minHeight: tiles ? appearance.size.width + 18 : 44)
                .background(tiles ? Color(.secondarySystemGroupedBackground) : .clear, in: .rect(cornerRadius: 18))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Edit", systemImage: "pencil") { editing = item }
            Button("Copy Link", systemImage: "doc.on.doc") { UIPasteboard.general.string = item.urlString }
            Button("Delete", systemImage: "trash", role: .destructive) { store.removeBookmark(item) }
        }
    }

    var body: some View {
        let items = matches
        Group {
            if store.bookmarks.isEmpty {
                ContentUnavailableView("No Bookmarks", systemImage: "bookmark", description: Text("Choose Bookmark in the page menu to save a website."))
            } else if items.isEmpty {
                ContentUnavailableView.search(text: query)
            } else if appearance.layout == .tiles {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: appearance.size.width), spacing: 12)], spacing: 12) {
                        ForEach(items) { item in bookmark(item, tiles: true) }
                    }
                    .padding()
                }
                .background(Color(.systemGroupedBackground))
            } else {
                List(items) { item in
                    bookmark(item, tiles: false)
                        .swipeActions {
                            Button("Delete", role: .destructive) { store.removeBookmark(item) }
                            Button("Edit") { editing = item }
                        }
                }
            }
        }
        .scrollEdgeEffectStyle(.soft, for: .all)
        .navigationTitle("Bookmarks")
        .searchable(text: $query)
        .onChange(of: folders) { _, names in
            if let folder, !names.contains(folder) { self.folder = nil }
        }
        .toolbar {
            Menu("View Options", systemImage: "ellipsis") {
                Picker("Layout", selection: appearance.$layout) {
                    ForEach(BookmarkLayout.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Picker("Size", selection: appearance.$size) {
                    ForEach(BookmarkSize.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.menu)
                Picker("Folder", selection: $folder) {
                    Text("All Bookmarks").tag(String?.none)
                    ForEach(folders, id: \.self) { Text($0).tag(Optional($0)) }
                }
            }
        }
        .sheet(item: $editing) { bookmark in
            BookmarkEditor(draft: bookmark, folders: folders) { updated in
                guard let index = store.bookmarks.firstIndex(where: { $0.id == updated.id }) else { return }
                store.bookmarks[index] = updated
                store.saveState()
            }
        }
    }
}

private struct BookmarkEditor: View {
    @State var draft: BookmarkItem
    let folders: [String]
    let save: (BookmarkItem) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $draft.title)
                TextField("Address", text: $draft.urlString)
                    .keyboardType(.URL)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                HStack {
                    TextField("Folder", text: $draft.folder)
                    Menu("Choose Folder", systemImage: "folder") {
                        ForEach(folders, id: \.self) { name in
                            Button(name) { draft.folder = name }
                        }
                    }
                    .labelStyle(.iconOnly)
                }
            }
            .navigationTitle("Edit Bookmark")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let url = AddressBarInput.navigationURL(for: draft.urlString) else { return }
                        draft.urlString = url.absoluteString
                        save(draft)
                        dismiss()
                    }
                    .disabled(draft.title.isEmpty || draft.folder.isEmpty ||
                              AddressBarInput.navigationURL(for: draft.urlString) == nil)
                }
            }
        }
    }
}
