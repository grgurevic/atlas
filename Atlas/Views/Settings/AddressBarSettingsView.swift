import SwiftUI

struct AddressBarSettingsView: View {
    @AppStorage("addressBar.googleSuggestions") private var googleSuggestions = false
    @State private var shortcuts = SearchShortcut.saved
    @State private var editing: SearchShortcut?

    var body: some View {
        Form {
            Section {
                SettingsSwitch("Google Search Suggestions", isOn: $googleSuggestions)
            } footer: {
                Text("Send search text to Google as you type, even if you use another search engine. Always off in private browsing.")
            }
            Section {
                ForEach(shortcuts) { shortcut in
                    Button { editing = shortcut } label: {
                        LabeledContent(shortcut.name, value: shortcut.alias)
                    }
                }
                .onDelete { shortcuts.remove(atOffsets: $0) }
                Button("Add Shortcut", systemImage: "plus") { editing = SearchShortcut() }
            } header: {
                Text("Search Shortcuts")
            } footer: {
                Text("Type a shortcut followed by a space and your search. Swipe left to delete a shortcut.")
            }
        }
        .navigationTitle("Address Bar")
        .onChange(of: shortcuts) { _, value in
            if let data = try? JSONEncoder().encode(value) {
                UserDefaults.standard.set(data, forKey: SearchShortcut.key)
            }
        }
        .sheet(item: $editing) { shortcut in
            ShortcutEditor(shortcuts: $shortcuts, draft: shortcut)
        }
    }
}

private struct ShortcutEditor: View {
    @Binding var shortcuts: [SearchShortcut]
    @State var draft: SearchShortcut
    @Environment(\.dismiss) private var dismiss

    private var validation: String? {
        if draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Enter a name." }
        if !draft.alias.hasPrefix("!") || draft.alias.count < 2 ||
            !draft.alias.dropFirst().allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) {
            return "Start with ! followed by letters, numbers, hyphens or underscores."
        }
        if shortcuts.contains(where: { $0.id != draft.id && $0.alias == draft.alias.lowercased() }) {
            return "That shortcut is already in use."
        }
        return draft.url(for: "Atlas") == nil ? "Enter an HTTPS URL with one %s for the search text." : nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $draft.name)
                    TextField("Shortcut, e.g. !w", text: $draft.alias)
                    TextField("https://en.wikipedia.org/wiki/%s", text: $draft.template, axis: .vertical)
                        .keyboardType(.URL)
                } footer: {
                    Text(validation ?? "Atlas replaces %s with your search text.")
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            }
            .navigationTitle("Search Shortcut")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        draft.alias = draft.alias.lowercased()
                        if let index = shortcuts.firstIndex(where: { $0.id == draft.id }) {
                            shortcuts[index] = draft
                        } else {
                            shortcuts.append(draft)
                        }
                        dismiss()
                    }
                    .disabled(validation != nil)
                }
            }
        }
    }
}
