import Foundation

@main
struct SummaryChecks {
    static func main() async throws {
        let article = (1...14).map { "Sentence \($0) describes a distinct observation in the source document." }.joined(separator: " ")
        for length in SummaryPreferences.Length.allCases {
            var preferences = SummaryPreferences()
            preferences.length = length
            preferences.useModel = false
            let data = try JSONEncoder().encode(preferences)
            let decoded = try JSONDecoder().decode(SummaryPreferences.self, from: data)
            precondition(decoded == preferences)
            for attempt in 0...2 {
                let result = await PageSummarizer.summarize(
                    title: "Test", domain: "example.org", rawText: article, headings: [],
                    preferences: preferences, retryCount: attempt
                )
                precondition(!result.usedAppleIntelligence)
                precondition(result.sections.count == length.sectionCount)
                precondition(result.lead.hasPrefix("Sentence \(attempt + 1) "))
                let output = ([result.lead] + result.sections.map(\.body)).joined(separator: " ")
                let sentences = output.components(separatedBy: ". ")
                precondition(Set(sentences.map { $0.trimmingCharacters(in: .punctuationCharacters) }).count == sentences.count)
            }
            print("Passed \(length.rawValue) and two retries")
        }
    }
}
