import SwiftUI

/// Full-screen Summary & AI Chat view expanded from the Dynamic Island,
/// featuring live token-by-token follow-up streaming and an address-bar-style
/// bottom Liquid Glass composer.
struct IslandSummaryChatView: View {
    let island: IslandSummary
    let onRetry: () -> Void
    let onAsk: (String) -> Void
    let onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var chatInput = ""
    @State private var thinkingShimmerPhase: CGFloat = -0.6
    @FocusState private var isInputFocused: Bool

    private var hasTypedText: Bool {
        !chatInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var showsThinkingIndicator: Bool {
        guard island.isAnswering else { return false }
        if let last = island.messages.last, last.role == .assistant, !last.text.isEmpty {
            return false
        }
        return true
    }

    private var latestStreamingTextLength: Int {
        island.messages.last?.text.count ?? 0
    }

    private var spring: Animation {
        reduceMotion ? .easeOut(duration: 0.16) : .spring(duration: 0.36, bounce: 0.08)
    }

    var body: some View {
        ZStack {
            Color(.systemBackground)
                .ignoresSafeArea(.all)

            NavigationStack {
                ScrollViewReader { reader in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            if let result = island.result {
                                summaryContent(result)
                            } else {
                                thinkingShimmerLabel
                                    .padding(.top, 16)
                            }

                            if !island.messages.isEmpty || island.isAnswering {
                                ForEach(island.messages) { message in
                                    if message.role == .user {
                                        HStack {
                                            Spacer(minLength: 44)
                                            Text(message.text)
                                                .font(.body)
                                                .foregroundStyle(.black)
                                                .padding(.horizontal, 14)
                                                .padding(.vertical, 10)
                                                .background(
                                                    AtlasColors.confirmation,
                                                    in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                                                )
                                        }
                                        .id(message.id)
                                    } else if !message.text.isEmpty {
                                        Text(message.text)
                                            .font(.body)
                                            .lineSpacing(3)
                                            .foregroundStyle(.primary)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .contentTransition(.opacity)
                                            .id(message.id)
                                    }
                                }

                                if showsThinkingIndicator {
                                    thinkingShimmerLabel
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .id("chat-thinking")
                                }
                            }

                            Color.clear
                                .frame(height: 1)
                                .id("chat-bottom")
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .padding(.top, 12)
                        .padding(.bottom, 20)
                        .contentShape(.rect)
                        .onTapGesture {
                            if isInputFocused {
                                isInputFocused = false
                            }
                        }
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onTapGesture {
                        if isInputFocused {
                            isInputFocused = false
                        }
                    }
                    .onChange(of: island.messages.count) { _, _ in
                        withAnimation(spring) {
                            reader.scrollTo("chat-bottom", anchor: .bottom)
                        }
                    }
                    .onChange(of: latestStreamingTextLength) { _, _ in
                        reader.scrollTo("chat-bottom", anchor: .bottom)
                    }
                    .onChange(of: island.isAnswering) { _, answering in
                        if answering {
                            withAnimation(spring) {
                                reader.scrollTo("chat-bottom", anchor: .bottom)
                            }
                        }
                    }
                }
                .background(Color(.systemBackground).ignoresSafeArea())
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    chatComposer
                }
                .navigationTitle("Summary")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Close", systemImage: "xmark") {
                            isInputFocused = false
                            onDismiss()
                        }
                        .tint(AtlasColors.glassForeground)
                    }

                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Retry Summary", systemImage: "arrow.clockwise") {
                            isInputFocused = false
                            onRetry()
                        }
                        .tint(AtlasColors.glassForeground)
                        .disabled(island.result == nil)
                    }
                }
            }
            .ignoresSafeArea(.container)
        }
    }

    @ViewBuilder
    private func summaryContent(_ result: PageSummaryResult) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if !result.title.isEmpty {
                Text(result.title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
            }

            Text(result.lead.isEmpty ? result.title : result.lead)
                .font(.body)
                .lineSpacing(3)
                .foregroundStyle(.primary)

            ForEach(result.sections) { section in
                VStack(alignment: .leading, spacing: 5) {
                    Text(section.heading)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(section.body)
                        .font(.body)
                        .lineSpacing(3)
                        .foregroundStyle(.primary.opacity(0.88))
                }
            }
        }
    }

    /// Floating Liquid Glass composer in `.safeAreaInset(edge: .bottom)` with the send button
    /// popping in quickly inside the trailing edge of the text field (like ChatGPT / Messages).
    private var chatComposer: some View {
        let showSend = hasTypedText && !island.isAnswering

        return HStack(alignment: .bottom, spacing: 8) {
            TextField("Ask anything", text: $chatInput, axis: .vertical)
                .font(.body)
                .lineLimit(1...5)
                .tint(AtlasColors.control)
                .focused($isInputFocused)
                .padding(.leading, 18)
                .padding(.trailing, showSend ? 4 : 18)
                .padding(.vertical, 12)
                .submitLabel(.send)
                .onSubmit(submitQuestion)

            if showSend {
                Button(action: submitQuestion) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 36, height: 36)
                        .background(AtlasColors.confirmation, in: Circle())
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .padding(.trailing, 6)
                .padding(.bottom, 6)
                .accessibilityLabel("Send")
                .transition(
                    reduceMotion
                        ? .opacity
                        : .scale(scale: 0.35).combined(with: .opacity)
                )
            }
        }
        .frame(minHeight: 48)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 24, style: .continuous))
        .animation(
            reduceMotion ? .easeOut(duration: 0.12) : .spring(duration: 0.22, bounce: 0.28),
            value: showSend
        )
        .padding(.horizontal, isInputFocused ? 12 : 24)
        .padding(.top, 8)
        .padding(.bottom, isInputFocused ? 12 : -4)
        .animation(
            reduceMotion ? .easeOut(duration: 0.16) : .snappy(duration: 0.26),
            value: isInputFocused
        )
    }

    @ViewBuilder
    private var thinkingShimmerLabel: some View {
        let label = Text("Thinking")
            .font(.body.weight(.medium))

        if reduceMotion {
            label.foregroundStyle(.secondary)
        } else {
            label
                .foregroundStyle(Color.primary.opacity(0.32))
                .overlay {
                    GeometryReader { geo in
                        let width = max(1, geo.size.width)
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: Color.primary.opacity(0.95), location: 0.5),
                                .init(color: .clear, location: 1.0),
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: width * 0.65)
                        .offset(x: thinkingShimmerPhase * width)
                    }
                    .mask(label)
                }
                .onAppear {
                    thinkingShimmerPhase = -0.65
                    withAnimation(.linear(duration: 1.35).repeatForever(autoreverses: false)) {
                        thinkingShimmerPhase = 1.25
                    }
                }
        }
    }

    private func submitQuestion() {
        let trimmed = chatInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !island.isAnswering else { return }
        chatInput = ""
        onAsk(trimmed)
    }
}
