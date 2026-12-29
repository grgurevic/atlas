import SwiftUI

struct CopyPromptOverlay: View {
    @Bindable var store: BrowserStore
    @State private var note: String = ""
    @State private var extraElements: [InspectedElement] = []

    var body: some View {
        VStack {
            Spacer()

            if let element = store.inspectedElement {
                VStack(alignment: .leading, spacing: 12) {
                    // DOM Breadcrumb Row (body main div a.b)
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(element.breadcrumb.enumerated(), id: \.offset) { idx, part in
                                let isLast = idx == element.breadcrumb.count - 1
                                Text(part)
                                    .font(.system(size: 13, weight: isLast ? .semibold : .regular, design: .monospaced))
                                    .foregroundStyle(isLast ? .primary : .secondary)
                                    .padding(.horizontal, isLast ? 8 : 2)
                                    .padding(.vertical, 3)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(isLast ? Color.primary.opacity(0.08) : Color.clear)
                                    )
                            }
                            Spacer()
                            Text("\(element.width)×\(element.height)")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.tertiary)
                        }
                    }

                    .scrollIndicators(.hidden)
                    .scrollEdgeEffectStyle(.soft, for: .all)

                    // Optional Note Field
                    TextField("What's wrong? (optional)", text: $note)
                        .font(.system(size: 15))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.primary.opacity(0.06))
                        )

                    // Bottom Action Row: [x] [+] [Share] [Copy prompt]
                    HStack(spacing: 12) {
                        Button {
                            extraElements.removeAll()
                            note = ""
                            store.stopPicker()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 15, weight: .semibold))
                                .frame(width: 44, height: 44)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)

                        Button {
                            extraElements.append(element)
                            store.inspectedElement = nil
                            store.showToast("Added element (\(extraElements.count))")
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 16, weight: .semibold))
                                .frame(width: 44, height: 44)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        Button {
                            let text = buildCombinedPrompt(primary: element)
                            UIPasteboard.general.string = text
                            extraElements.removeAll()
                            note = ""
                            store.stopPicker()
                            store.showToast("Prompt copied")
                        } label: {
                            Text("Copy prompt")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 10)
                                .background(Capsule().fill(Color.black))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(Color(.systemBackground).opacity(0.94))
                )
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .shadow(color: .black.opacity(0.18), radius: 20, y: 10)
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                // Prompt instruction pill (prompt.mp4 00:01)
                HStack(spacing: 10) {
                    Button {
                        store.stopPicker()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(width: 44, height: 44)
                            .glassEffect(.regular.interactive(), in: .circle)
                    }
                    .buttonStyle(.plain)

                    Text("Tap what looks wrong, or hold and slide for precision.")
                        .font(.system(size: 14, weight: .medium))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        .glassEffect(.regular, in: .capsule)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 18)
            }
        }
    }

    private func buildCombinedPrompt(primary: InspectedElement) -> String {
        let all = extraElements + [primary]
        if all.count == 1 {
            return primary.formattedPrompt(note: note)
        }
        return all.enumerated().map { idx, el in
            "[\(idx + 1)] " + el.formattedPrompt(note: idx == all.count - 1 ? note : "")
        }.joined(separator: "\n\n---\n\n")
    }
}
