import SwiftUI

/// The exercise on the Lock Screen countdown: up to two lines, and slightly smaller if that's what it takes to show all of it.
struct RestName: View {
    let name: String
    var isCompact = false

    var body: some View {
        Text(name).font(isCompact ? .subheadline.weight(.semibold).leading(.tight) : .strong).foregroundStyle(Color.ink)
            .lineLimit(2).minimumScaleFactor(0.6)
            .fixedSize(horizontal: false, vertical: true)
    }
}
