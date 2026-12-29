import SwiftUI

struct SettingsSheet: View {
    @Bindable var store: BrowserStore
    @State private var calibrating = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        AppearanceSettings(debug: store.debug)
                    } label: { Label("Appearance", systemImage: "circle.lefthalf.filled") }
                    NavigationLink {
                        BookmarkSettings(store: store)
                    } label: { Label("Bookmarks", systemImage: "bookmark") }
                    NavigationLink {
                        AddressBarSettingsView()
                    } label: { Label("Address Bar", systemImage: "text.magnifyingglass") }
                    NavigationLink {
                        SummarySettings(store: store)
                    } label: { Label("AI Summaries", systemImage: "sparkles") }
                    Picker(selection: $store.searchEngine) {
                        ForEach(SearchEngine.allCases) { engine in Text(engine.rawValue).tag(engine) }
                    } label: { Label("Search Engine", systemImage: "magnifyingglass") }
                    .pickerStyle(.navigationLink)
                    .onChange(of: store.searchEngine) { store.saveState() }
                    Picker(selection: $store.inactiveTabDays) {
                        Text("Never").tag(0)
                        Text("After One Week").tag(7)
                        Text("After One Month").tag(30)
                    } label: { Label("Close Inactive Tabs", systemImage: "timer") }
                    .pickerStyle(.navigationLink)
                }
                Section {
                    NavigationLink {
                        PrivacySettings(store: store)
                    } label: { Label("Privacy & Security", systemImage: "hand.raised") }
                    NavigationLink {
                        AutoFillSettings()
                    } label: { Label("AutoFill", systemImage: "key") }
                }
                Section("Library") {
                    NavigationLink {
                        BookmarksListView(store: store)
                    } label: { Label("Saved Bookmarks", systemImage: "book") }
                    NavigationLink {
                        HistoryListView(store: store)
                    } label: { Label("History", systemImage: "clock") }
                    NavigationLink {
                        DownloadsListView(store: store)
                    } label: { Label("Downloads", systemImage: "arrow.down.circle") }
                }
                #if DEBUG
                Section {
                    NavigationLink {
                        Form {
                            @Bindable var debug = store.debug
                            NavigationLink {
                                OnboardingDebugView(store: store)
                            } label: { Label("Onboarding", systemImage: "slider.horizontal.3") }
                            SettingsSwitch("Delay AI Response (5s)", isOn: $debug.delaySummaryResponse)
                            Button("Calibrate Dynamic Island") { calibrating = true }
                            Button("Fake Download (1 GB)") {
                                store.isShowingSettings = false
                                Task {
                                    try? await Task.sleep(for: .seconds(1))
                                    store.downloads.startFakeDownload()
                                }
                            }
                        }
                        .navigationTitle("Developer")
                    } label: { Label("Developer", systemImage: "hammer") }
                }
                #endif
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { store.isShowingSettings = false }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderedProminent)
                        .tint(AtlasColors.confirmation)
                }
            }
            .fullScreenCover(isPresented: $calibrating) { IslandCalibrationView(debug: store.debug) }
        }
        .tint(AtlasColors.control)
    }
}

private struct AppearanceSettings: View {
    @Bindable var debug: DebugSettings

    var body: some View {
        Form {
            Section {
                Picker("Tab Style", selection: $debug.glassTabCards) {
                    Text("Liquid Glass").tag(true)
                    Text("Classic").tag(false)
                }
                Picker("Download Bar", selection: $debug.ditherDownloadBar) {
                    Text("Dither").tag(true)
                    Text("Classic").tag(false)
                }
            }
            Section {
                SettingsSwitch("Progressive Blur", isOn: $debug.topProgressiveBlur)
                SettingsSwitch("Dither Background", isOn: $debug.ditherSheets)
            }
        }
        .navigationTitle("Appearance")
    }
}

private struct PrivacySettings: View {
    @Bindable var store: BrowserStore

    var body: some View {
        Form {
            Section("Content Blocking") {
                SettingsSwitch("Block Ads, Trackers & Cookie Pop-ups", isOn: $store.globalBlockingEnabled)
                    .onChange(of: store.globalBlockingEnabled) { store.refreshBlocking() }
            }
            Section("Private Browsing") {
                SettingsSwitch("Require Face ID", isOn: $store.lockPrivateTabs)
                    .onChange(of: store.lockPrivateTabs) { _, locked in
                        if locked { store.isPrivateUnlocked = false }
                    }
                if store.lockPrivateTabs {
                    Picker("Lock Private Tabs", selection: $store.faceIDTimeoutSeconds) {
                        Text("Immediately").tag(0)
                        Text("After 1 Minute").tag(60)
                        Text("After 5 Minutes").tag(300)
                        Text("After 15 Minutes").tag(900)
                        Text("After 1 Hour").tag(3600)
                    }
                    .onChange(of: store.faceIDTimeoutSeconds) { store.persistFaceIDTimeout() }
                }
            }
        }
        .navigationTitle("Privacy & Security")
    }
}
