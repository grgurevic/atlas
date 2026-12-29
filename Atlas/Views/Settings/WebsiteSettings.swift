import SwiftUI
import WebKit

struct WebsiteSettings: View {
    let store: BrowserStore
    @Environment(\.dismiss) private var dismiss
    @State private var records: [WKWebsiteDataRecord] = []
    @State private var dataStore: WKWebsiteDataStore?
    @State private var confirmClear = false

    private func preference(_ key: WritableKeyPath<WebsiteOptions, Bool>) -> Binding<Bool> {
        Binding(get: { store.currentWebsite[keyPath: key] }, set: { value in
            store.updateWebsite { $0[keyPath: key] = value }
        })
    }

    var body: some View {
        NavigationStack {
            List {
                Section(store.activeTab?.url?.host ?? "Website") {
                    SettingsSwitch("Desktop Website", isOn: preference(\.desktop))
                    SettingsSwitch("Use Reader When Available", isOn: preference(\.reader))
                    SettingsSwitch("Content Blockers", isOn: preference(\.blocking))
                        .disabled(!store.globalBlockingEnabled)
                    SettingsSwitch("Block Camera & Microphone", isOn: preference(\.blockCapture))
                    Stepper("Page Zoom · \(Int((store.currentWebsite.zoom * 100).rounded()))%",
                            onIncrement: { store.adjustPageZoom(delta: 0.1) },
                            onDecrement: { store.adjustPageZoom(delta: -0.1) })
                }
                Section {
                    if let tab = store.activeTab, !tab.isPrivate,
                       let hidden = store.hiddenSelectorsByDomain[tab.displayHost], !hidden.isEmpty {
                        Button("Show Hidden Items (\(hidden.count))") {
                            store.hiddenSelectorsByDomain[tab.displayHost] = nil
                            store.saveState()
                            store.reload()
                        }
                    }
                    Button("Reset Website Preferences") { store.updateWebsite { $0 = WebsiteOptions() } }
                    if !records.isEmpty {
                        Button("Clear Website Data", role: .destructive) { confirmClear = true }
                    }
                } footer: {
                    Text(store.isViewingPrivate ? "Private preferences last until you close all private tabs." : "Preferences apply to this host. Reader and camera settings apply to future requests.")
                }
            }
            .navigationTitle("Website Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .task(id: store.activeTab?.url?.host) {
                records = []
                guard let host = store.activeTab?.url?.host?.lowercased(),
                      let data = store.currentWebView?.configuration.websiteDataStore else { return }
                let all = await data.dataRecords(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes())
                guard !Task.isCancelled else { return }
                dataStore = data
                records = all.filter { host == $0.displayName || host.hasSuffix("." + $0.displayName) }
            }
            .confirmationDialog("Clear cookies and storage for \(records.map(\.displayName).joined(separator: ", ")) and its subdomains? You may be signed out.", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear Data", role: .destructive) {
                    guard let dataStore else { return }
                    Task {
                        await dataStore.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), for: records)
                        records = []
                        dismiss()
                    }
                }
            }
        }
    }
}
