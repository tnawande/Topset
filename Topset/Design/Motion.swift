import SwiftUI
import UIKit

extension Animation {
    /// The app's one animation: over before you've reached for the next button. Nothing moves when Reduce Motion is on.
    @MainActor static var app: Animation? { UIAccessibility.isReduceMotionEnabled ? nil : .snappy(duration: 0.25) }
}

extension View {
    /// A distinct buzz when a question about deleting or replacing something appears.
    func warns(when isAsking: Bool) -> some View {
        sensoryFeedback(.warning, trigger: isAsking) { _, asking in asking }
    }
}
