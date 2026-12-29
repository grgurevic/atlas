import SwiftUI

struct DevToolsSheet: View {
    @Bindable var store: BrowserStore
    @State private var customCSS: String = ""
    @State private var showCustomCSSEditor = false
    @State private var showLocalhostConfig = false

    private var currentHost: String {
        store.activeTab?.displayHost ?? "page"
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        store.startPicker(.copyPrompt)
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Copy prompt")
                                    .foregroundStyle(.primary)
                                Text("Tap an element to copy a coding-agent prompt")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "text.bubble")
                        }
                    }

                    Button {
                        store.startPicker(.hideItems)
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Hide items")
                                    .foregroundStyle(.primary)
                                Text("Tap any part of the page to hide it permanently")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "eye.slash")
                        }
                    }

                    Button {
                        customCSS = store.customCSSByDomain[currentHost] ?? ""
                        showCustomCSSEditor = true
                    } label: {
                        Label("Custom CSS", systemImage: "paintbrush")
                            .foregroundStyle(.primary)
                    }

                    Button {
                        showLocalhostConfig = true
                    } label: {
                        Label {
                            HStack {
                                Text("Mac Localhost")
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text(store.localhostPairedHost.isEmpty ? "Not paired" : store.localhostPairedHost)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "laptopcomputer.and.iphone")
                        }
                    }
                } header: {
                    Text(currentHost)
                        .textCase(nil)
                }

                if let hidden = store.hiddenSelectorsByDomain[currentHost], !hidden.isEmpty {
                    Section("Hidden on \(currentHost)") {
                        ForEach(hidden, id: \.self) { selector in
                            Text(selector)
                                .font(.system(.caption, design: .monospaced))
                        }
                        Button("Restore All Hidden Items", role: .destructive) {
                            store.hiddenSelectorsByDomain.removeValue(forKey: currentHost)
                            store.reload()
                            store.saveState()
                        }
                    }
                }
            }
            .tint(AtlasColors.control)
            .sheetBackdrop(store.debug)
            .scrollEdgeEffectStyle(.soft, for: .all)
            .navigationTitle("Developer Tools")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { store.isShowingDevTools = false }
                        .labelStyle(.iconOnly)
                        .tint(AtlasColors.control)
                }
            }
            .sheet(isPresented: $showCustomCSSEditor) {
                NavigationStack {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Injected into \(currentHost)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal)
                        TextEditor(text: $customCSS)
                            .font(.system(.body, design: .monospaced))
                            .padding(8)
                            .background(Color(.secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .padding(.horizontal)
                    }
                    .padding(.vertical)
                    .sheetBackdrop(store.debug)
                    .navigationTitle("Custom CSS")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { showCustomCSSEditor = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Apply") {
                                store.customCSSByDomain[currentHost] = customCSS
                                if let tab = store.activeTab,
                                   let wv = WebViewManager.shared.existingWebView(for: tab.id) {
                                    store.applyHiddenSelectorsIfNeeded(for: tab, webView: wv)
                                }
                                showCustomCSSEditor = false
                                store.isShowingDevTools = false
                                store.showToast("Custom CSS applied")
                            }
                        }
                    }
                }
            }
            .sheet(isPresented: $showLocalhostConfig) {
                LocalhostPairingSheet(store: store)
            }
        }
        .presentationDetents([.medium, .large])
    }
}
