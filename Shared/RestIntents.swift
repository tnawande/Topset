import AppIntents

enum RestCommand: Sendable { case adjust(Int), skip }

/// Connects the Lock Screen buttons to the timer. iOS runs these intents inside the app, which sets `handler` at launch.
@MainActor enum RestControls {
    static var handler: ((RestCommand) async -> Void)?
    static func run(_ command: RestCommand) async { await handler?(command) }
}

struct AdjustRestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Change rest time"
    static let isDiscoverable = false
    @Parameter(title: "Seconds") var seconds: Int

    init() {}
    init(seconds: Int) { self.seconds = seconds }

    func perform() async throws -> some IntentResult {
        await RestControls.run(.adjust(seconds))
        return .result()
    }
}

struct SkipRestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Skip rest"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await RestControls.run(.skip)
        return .result()
    }
}
