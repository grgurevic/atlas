import SwiftUI

struct HideItemsOverlay: View {
    @Bindable var store: BrowserStore

    var body: some View {
        VStack {
            Spacer()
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

                if let el = store.inspectedElement {
                    Button {
                        store.hideInspectedElement()
                    } label: {
                        Label("Hide \(el.selector)", systemImage: "eye.slash.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 12)
                            .background(Capsule().fill(Color.black))
                    }
                    .buttonStyle(.plain)
                } else {
                    Text("Tap any part of the page to hide it.")
                        .font(.system(size: 14, weight: .medium))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .glassEffect(.regular, in: .capsule)
                }
            }
            .padding(.bottom, 18)
        }
    }
}
