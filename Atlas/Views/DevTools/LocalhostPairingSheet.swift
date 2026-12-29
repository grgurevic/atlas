import SwiftUI

struct LocalhostPairingSheet: View {
    @Bindable var store: BrowserStore
    @Environment(\.dismiss) private var dismiss
    @State private var hostInput: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("e.g. 192.168.1.42:5173 or localhost:5173", text: $hostInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                } header: {
                    Text("Mac Dev Server Address")
                } footer: {
                    Text("Join the same Wi-Fi as your Mac. Open your dev server here for live hot reload and Tap-to-Copy Prompt.")
                }

                Section {
                    Button("Open in Current Tab") {
                        let target = hostInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !target.isEmpty else { return }
                        store.localhostPairedHost = target
                        store.saveState()
                        store.openURLOrQuery(target.hasPrefix("http") ? target : "http://\(target)")
                        dismiss()
                        store.isShowingDevTools = false
                    }
                    .disabled(hostInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .sheetBackdrop(store.debug)
            .scrollEdgeEffectStyle(.soft, for: .all)
            .navigationTitle("Mac Localhost")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .tint(AtlasColors.control)
                }
            }
            .onAppear {
                hostInput = store.localhostPairedHost
            }
        }
    }
}
