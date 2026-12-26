import CoreHaptics
import UIKit

/// The end of a rest while Topset is open: three long, full-strength buzzes and no sound.
@MainActor
final class RestHaptic {
    static let shared = RestHaptic()
    private var engine: CHHapticEngine?

    func play() {
        do {
            guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { throw CHHapticError(.notSupported) }
            let engine = try CHHapticEngine()
            engine.playsHapticsOnly = true
            engine.isAutoShutdownEnabled = true
            try engine.start()
            try engine.makePlayer(with: Self.pattern()).start(atTime: CHHapticTimeImmediate)
            self.engine = engine
        } catch {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    nonisolated static func pattern() throws -> CHHapticPattern {
        let strong = [CHHapticEventParameter(parameterID: .hapticIntensity, value: 1),
                      CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.4)]
        return try CHHapticPattern(events: (0..<3).map {
            CHHapticEvent(eventType: .hapticContinuous, parameters: strong, relativeTime: Double($0) * 0.6, duration: 0.4)
        }, parameters: [])
    }
}
