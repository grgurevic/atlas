import SwiftUI

struct ReaderModeView: View {
    let article: ReaderArticle
    let onDismiss: () -> Void



    @State private var theme: ReaderTheme = .paper
    @State private var fontChoice: ReaderFont = .serif
    @State private var fontSize: CGFloat = 19
    @State private var showTypographyControls = false

    var body: some View {
        ZStack(alignment: .bottom) {
            theme.bg.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(article.domain.uppercased())
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(theme.fg.opacity(0.55))

                    Text(article.title)
                        .font(.system(size: fontSize + 10, weight: .bold, design: fontChoice.design))
                        .foregroundStyle(theme.fg)

                    if !article.byline.isEmpty {
                        Text(article.byline)
                            .font(.system(size: 14, design: fontChoice.design))
                            .foregroundStyle(theme.fg.opacity(0.65))
                    }

                    Divider().overlay(theme.fg.opacity(0.15))

                    ForEach(article.paragraphs.enumerated(), id: \.offset) { _, paragraph in
                        Text(paragraph)
                            .font(.system(size: fontSize, weight: .regular, design: fontChoice.design))
                            .lineSpacing(fontSize * 0.36)
                            .foregroundStyle(theme.fg.opacity(0.92))
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 24)
                .padding(.bottom)
            }
            .scrollEdgeEffectStyle(.soft, for: .all)
        }
        .safeAreaBar(edge: .bottom) {
            VStack(spacing: 12) {
                if showTypographyControls {
                    VStack(spacing: 12) {
                        HStack(spacing: 10) {
                            ForEach(ReaderTheme.allCases) { t in
                                Button {
                                    theme = t
                                } label: {
                                    Text(t.rawValue)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(t.fg)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .background(RoundedRectangle(cornerRadius: 10).fill(t.bg))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10)
                                                .strokeBorder(theme == t ? AtlasColors.control : Color.primary.opacity(0.15), lineWidth: theme == t ? 2 : 1)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        HStack {
                            Picker("Font", selection: $fontChoice) {
                                ForEach(ReaderFont.allCases) { f in
                                    Text(f.rawValue).tag(f)
                                }
                            }
                            .pickerStyle(.segmented)

                            Spacer(minLength: 12)

                            Button { fontSize = max(14, fontSize - 1) } label: {
                                Text("A-").font(.system(size: 14, weight: .semibold)).padding(.horizontal, 10).padding(.vertical, 6)
                            }
                            Button { fontSize = min(28, fontSize + 1) } label: {
                                Text("A+").font(.system(size: 15, weight: .semibold)).padding(.horizontal, 10).padding(.vertical, 6)
                            }
                        }
                    }
                    .padding(14)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .padding(.horizontal, 18)
                }

                GlassEffectContainer(spacing: 12) {
                    HStack(spacing: 12) {
                        Button {
                            withAnimation(.spring(duration: 0.34, bounce: 0.14)) {
                                showTypographyControls.toggle()
                            }
                        } label: {
                            Image(systemName: "textformat.size")
                                .font(.system(size: 16, weight: .semibold))
                                .frame(width: 50, height: 50)
                                .contentShape(.circle)
                                .glassEffect(.regular.interactive(), in: .circle)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Text Appearance")

                        Button(action: onDismiss) {
                            Image(systemName: "xmark")
                                .font(.system(size: 16, weight: .semibold))
                                .frame(width: 50, height: 50)
                                .contentShape(.circle)
                                .glassEffect(.regular.interactive(), in: .circle)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Close Reader")
                    }
                }
                .padding(.vertical, 6)
            }
        }
    }
}
