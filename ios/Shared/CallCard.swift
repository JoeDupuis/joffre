import ActivityKit
import AppIntents

struct CallCard: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var title: String
        var body: String
        var hangUp: String
        var question: Bool
    }

    static func endAll() async {
        for card in Activity<CallCard>.activities { await card.end(nil, dismissalPolicy: .immediate) }
    }
}

@MainActor
enum CallLine {
    static var hangUp: (() async -> Void)?
}

struct HangUpIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Hang up"
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        if let hangUp = CallLine.hangUp { await hangUp() } else { await CallCard.endAll() }
        return .result()
    }
}
