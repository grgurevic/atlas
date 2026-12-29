import Foundation

struct SummaryPreferences: Codable, Hashable, Sendable {
    enum Length: String, Codable, CaseIterable {
        case brief = "Brief", standard = "Standard", detailed = "Detailed"

        var sectionCount: Int {
            switch self {
            case .brief: 1
            case .standard: 3
            case .detailed: 5
            }
        }
    }

    enum Tone: String, Codable, CaseIterable {
        case neutral = "Neutral", simple = "Plain Language", technical = "Technical"
    }

    var length: Length = .standard
    var tone: Tone = .neutral
    var useModel = true
    var useDeviceLanguage = false

    private static let key = "atlas.summaryPreferences"

    static func load() -> Self {
        guard let data = UserDefaults.standard.data(forKey: key),
              let value = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return value
    }

    func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key)
    }
}
