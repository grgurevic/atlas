import SwiftUI

struct DownloadName: View {
    let name: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction
    @State private var textWidth: CGFloat = 0
    @State private var start = Date.now

    var body: some View {
        Text(name)
            .lineLimit(1)
            .hidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay {
                GeometryReader { area in
                    let overflow = max(0, textWidth - area.size.width)
                    if reduceMotion {
                        Text(name).lineLimit(1).truncationMode(.middle)
                    } else {
                        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: overflow <= 0)) { timeline in
                            Text(name)
                                .fixedSize()
                                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { textWidth = $0 }
                                .offset(x: displacement(at: timeline.date, overflow: overflow))
                        }
                    }
                }
                .clipped()
            }
            .onChange(of: name) { start = .now }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(name)
    }

    private func displacement(at date: Date, overflow: CGFloat) -> CGFloat {
        guard overflow > 0 else { return 0 }
        let pause = 1.4
        let travel = overflow / 30
        let cycle = 2 * (pause + travel)
        let phase = max(0, date.timeIntervalSince(start)).truncatingRemainder(dividingBy: cycle)
        let elapsed = min(travel, max(0, min(phase - pause, cycle - phase)))
        return (direction == .rightToLeft ? 1 : -1) * elapsed * 30
    }
}
