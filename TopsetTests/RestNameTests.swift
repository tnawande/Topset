import SwiftUI
import Testing
@testable import Topset

/// The Lock Screen shows `RestName`, so these measure the real thing.
@MainActor struct RestNameTests {
    /// What the countdown leaves on the narrowest iPhone that runs iOS 18, which is 375 points wide.
    private let width: CGFloat = 225

    private struct Fit: Equatable { var lines = 0, isCut = false }

    private final class Probe { var fit = Fit() }

    private func fit(_ name: String, isCompact: Bool = false, textSize: DynamicTypeSize = .large) -> Fit {
        let probe = Probe()
        let view = RestName(name: name, isCompact: isCompact).frame(width: width).dynamicTypeSize(textSize).onPreferenceChange(Text.LayoutKey.self) { layouts in
            MainActor.assumeIsolated {
                guard let layout = layouts.first?.layout else { return }
                probe.fit = Fit(lines: layout.count, isCut: layout.isTruncated)
            }
        }
        let renderer = ImageRenderer(content: view)
        renderer.render { _, _ in }
        return probe.fit
    }

    /// The Lock Screen stops growing its text at about `xxxLarge`.
    @Test(arguments: [false, true], [DynamicTypeSize.large, .xxxLarge])
    func everyNameInTheLibraryFits(isCompact: Bool, textSize: DynamicTypeSize) throws {
        for item in try Catalogue.load() {
            let fit = fit(item.name, isCompact: isCompact, textSize: textSize)
            #expect((1...2).contains(fit.lines) && !fit.isCut, "\(item.name) is cut off")
        }
    }

    @Test func aNameThatIsTooLongIsNoticed() {
        #expect(fit(String(repeating: "Barbell Bench Press ", count: 8)).isCut)
    }
}
