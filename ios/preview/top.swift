import AppIntents
import AppKit
import SwiftUI

enum CallCard {
    struct ContentState { var title: String; var body: String; var hangUp: String; var question: Bool }
}
struct HangUpIntent: AppIntent {
    static let title: LocalizedStringResource = "Hang up"
    func perform() async throws -> some IntentResult { .result() }
}
