import SwiftUI

struct MoreMenuSheet: View {
    @Bindable var store: BrowserStore
    let openSearch: () -> Void

    var body: some View {
        NavigationStack {
            List {
                // Quick Nav Row
                Section {
                    HStack(spacing: 0) {
                        navButton("Back", icon: "chevron.left", disabled: !store.backAvailable) {
                            store.goBack()
                            store.isShowingMoreMenu = false
                        }
                        navButton("Forward", icon: "chevron.right", disabled: !store.canGoForward) {
                            store.goForward()
                            store.isShowingMoreMenu = false
                        }
                        navButton("Reload", icon: "arrow.clockwise", disabled: false) {
                            store.reload()
                            store.isShowingMoreMenu = false
                        }
                        navButton("Bookmark", icon: "bookmark", disabled: false) {
                            store.addBookmarkForActiveTab()
                            store.isShowingMoreMenu = false
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 8, bottom: 6, trailing: 8))
                }

                Section("Page") {
                    Button {
                        store.isShowingMoreMenu = false
                        store.triggerSummarize()
                    } label: {
                        Label("Summarize Page", systemImage: "sparkles")
                            .foregroundStyle(.primary)
                    }

                    Button {
                        store.isShowingMoreMenu = false
                        store.openReaderMode()
                    } label: {
                        Label("Reader Mode", systemImage: "doc.plaintext")
                            .foregroundStyle(.primary)
                    }

                    Button {
                        store.startPicker(.hideItems)
                    } label: {
                        Label("Hide items", systemImage: "eye.slash")
                            .foregroundStyle(.primary)
                    }

                    Button {
                        store.isShowingMoreMenu = false
                        store.isShowingDevTools = true
                    } label: {
                        Label("Developer Tools & Copy Prompt", systemImage: "wrench.and.screwdriver")
                            .foregroundStyle(.primary)
                    }
                }

                Section("Site Settings") {
                    if let tab = store.activeTab {
                        Button(
                            store.currentWebsite.blocking ? "Pause Ad & Tracker Blocking" : "Enable Ad & Tracker Blocking",
                            systemImage: store.currentWebsite.blocking ? "shield.slash" : "shield.lefthalf.filled",
                            action: store.toggleBlockingForActiveTab
                        )

                        Button {
                            UIPasteboard.general.string = tab.urlString
                            store.isShowingMoreMenu = false
                            store.showToast("URL copied")
                        } label: {
                            Label("Copy Link", systemImage: "doc.on.doc")
                                .foregroundStyle(.primary)
                        }
                    }
                }

                Section {
                    Button {
                        store.isShowingMoreMenu = false
                        store.isShowingDownloads = true
                    } label: {
                        Label("Downloads", systemImage: "arrow.down.circle")
                            .foregroundStyle(.primary)
                    }

                    Button {
                        store.isShowingMoreMenu = false
                        store.isShowingSettings = true
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                            .foregroundStyle(.primary)
                    }
                }
            }
            .tint(AtlasColors.control)
            .scrollContentBackground(store.debug.ditherSheets ? .hidden : .automatic)
            .scrollEdgeEffectStyle(.soft, for: .all)
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Button(action: openSearch) {
                        Text(store.activeTab?.displayHost ?? "Search or type a URL")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .padding(.horizontal, 16)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .accessibilityLabel("Search or type a URL")
                    .accessibilityValue(store.activeTab?.displayHost ?? "")
                }
                .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", systemImage: "xmark") { store.isShowingMoreMenu = false }
                        .labelStyle(.iconOnly)
                        .tint(AtlasColors.control)
                }
            }
        }
        .presentationBackground {
            ZStack {
                Color(.systemGroupedBackground)
                if store.debug.ditherSheets {
                    DitherBackdropView(tint: Color.primary.opacity(0.52), intensity: 0.9,
                                       startYFraction: 0.22, cellSize: 5, dotsOnly: true)
                }
            }
            .ignoresSafeArea()
        }
        .presentationDetents([.medium, .large])
    }

    private func navButton(_ label: String, icon: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        let style: Color = disabled ? Color.secondary.opacity(0.45) : .primary
        return Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(style)
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(style)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}
