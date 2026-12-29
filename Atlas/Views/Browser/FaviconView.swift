import SwiftUI

struct FaviconView: View {
    let url: URL?
    var size: CGFloat = 18

    var body: some View {
        Group {
            if let url {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    default:
                        fallbackIcon
                    }
                }
            } else {
                fallbackIcon
            }
        }
        .frame(width: size, height: size)
    }

    private var fallbackIcon: some View {
        Image(systemName: "globe")
            .font(.system(size: size * 0.72, weight: .regular))
            .foregroundStyle(.secondary)
    }
}
