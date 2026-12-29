import SwiftUI

struct SummarySettings: View {
    @Bindable var store: BrowserStore

    var body: some View {
        @Bindable var debug = store.debug
        Form {
            Section {
                SettingsSwitch("Use Apple Intelligence", isOn: $store.summaryPreferences.useModel)
                Picker("Length", selection: $store.summaryPreferences.length) {
                    ForEach(SummaryPreferences.Length.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
            } footer: {
                Text("Summaries stay on this device. When Apple Intelligence is off or unavailable, Atlas selects original passages from the page.")
            }
            if store.summaryPreferences.useModel {
                Section {
                    Picker("Tone", selection: $store.summaryPreferences.tone) {
                        ForEach(SummaryPreferences.Tone.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Language", selection: $store.summaryPreferences.useDeviceLanguage) {
                        Text("Page Language").tag(false)
                        Text("Device Language").tag(true)
                    }
                } footer: {
                    Text("Tone and language apply only to AI-generated summaries.")
                }
            }
            if DeviceCapabilities.hasDynamicIsland {
                Picker("Show Summary", selection: $debug.islandSummary) {
                    Text("Dynamic Island").tag(true)
                    Text("Full Screen").tag(false)
                }
            }
            Button("Restore Defaults") {
                store.summaryPreferences = SummaryPreferences()
                debug.islandSummary = true
            }
        }
        .navigationTitle("AI Summaries")
    }
}
