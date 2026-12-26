import SwiftUI

extension View {
    func card() -> some View {
        padding(Space.edge)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.surface, in: .rect(cornerRadius: Radius.card))
    }

    /// A row in a list drawn straight on the background, with a line under it.
    func ruledRow(minHeight: CGFloat = 56) -> some View {
        padding(.vertical, Space.small)
            .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
            .overlay(alignment: .bottom) { Rectangle().fill(Color.hairline).frame(height: 1) }
    }

    /// The system's lists and forms, in the app's colours. Rows need `listRowBackground(Color.surface)` themselves.
    func onGround() -> some View {
        scrollContentBackground(.hidden).background(Color.ground)
    }
}

struct SectionTitle: View {
    let text: String
    var trailing: String?
    init(_ text: String, trailing: String? = nil) { (self.text, self.trailing) = (text, trailing) }

    var body: some View {
        AdaptiveStack(spacing: Space.tight, alignment: .firstTextBaseline) {
            Text(text).font(.heading).foregroundStyle(Color.ink).frame(maxWidth: .infinity, alignment: .leading)
            if let trailing { Text(trailing).font(.label).foregroundStyle(Color.dim) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Side by side, or stacked once the text is too large for that.
struct AdaptiveStack<Content: View>: View {
    var spacing = Space.small
    var alignment = VerticalAlignment.center
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
            : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
        layout { content }
    }
}

struct RowChevron: View {
    var body: some View {
        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.dim).accessibilityHidden(true)
    }
}

/// "185 × 6" with the × held back, so the two numbers stand out.
struct SetFigure: View {
    let weight: String?
    let amount: String
    var size = Numeral.medium

    init(weight: Double, amount: Int, kind: ExerciseKind, size: Numeral = .medium) {
        self.weight = kind == .timed && weight == 0 ? nil : Format.shortWeight(weight, kind: kind)
        self.amount = Format.amount(amount, kind: kind)
        self.size = size
    }
    /// For a set that's still partly blank.
    init(weight: String?, amount: String, size: Numeral) { (self.weight, self.amount, self.size) = (weight, amount, size) }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: size == .large ? 6 : Space.tight) {
            if let weight {
                Text(weight).numeral(size)
                Text("×").font(.strong).foregroundStyle(Color.dim)
            }
            Text(amount).numeral(size)
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([weight, amount].compactMap(\.self).joined(separator: " × "))
    }
}

/// The set's number, or W, D or F, in a circle.
struct SetMarker: View {
    let text: String
    var isNext = false
    var body: some View {
        Text(text).numeral(.small).minimumScaleFactor(0.5)
            .foregroundStyle(isNext ? Color.plate : Color.dim)
            .frame(width: 34, height: 34)
            .background(Color.raised, in: .circle)
    }
}

/// Three plates on a bar, like the app icon. The empty screens show it unloaded.
struct EmptyBar: View {
    var body: some View {
        HStack(spacing: 6) {
            ForEach([34, 50, 68], id: \.self) { height in
                RoundedRectangle(cornerRadius: Radius.plate)
                    .fill(Color.ground)
                    .strokeBorder(Color.dim.opacity(0.6), style: .init(lineWidth: 2, dash: [5, 4]))
                    .frame(width: 18, height: height)
            }
        }
        .padding(.horizontal, 22)
        .background { Capsule().fill(Color.raised).frame(height: 7) }
        .accessibilityHidden(true)
    }
}

struct EmptyState<Actions: View>: View {
    let title: String
    let message: String
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(spacing: Space.small) {
            EmptyBar().padding(.bottom, Space.medium)
            Text(title).font(.heading).foregroundStyle(Color.ink)
            Text(message).foregroundStyle(Color.dim).fixedSize(horizontal: false, vertical: true)
            actions.padding(.top, Space.medium)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 300)
        .padding(Space.section)
    }
}

extension EmptyState where Actions == EmptyView {
    init(_ title: String, _ message: String) { self.init(title: title, message: message) { EmptyView() } }
}

private struct TitleOnScroll: ViewModifier {
    let title: String
    @State private var isShown = false
    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 60 } action: { _, isPast in
                withAnimation(.app) { isShown = isPast }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title).font(.strong).foregroundStyle(Color.ink).lineLimit(1).opacity(isShown ? 1 : 0).accessibilityHidden(!isShown)
                }
            }
    }
}

extension View {
    /// Moves the page's own heading into the bar once it has scrolled away.
    func titleOnScroll(_ title: String) -> some View { modifier(TitleOnScroll(title: title)) }
}

/// One small plate seen edge-on: yellow once it's on the bar.
struct Plate: View {
    let isLoaded: Bool
    var height: CGFloat = 26
    var body: some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(isLoaded ? Color.plate : Color.raised)
            .strokeBorder(isLoaded ? .clear : Color.dim.opacity(0.5), lineWidth: 1)
            .frame(width: 7, height: height)
    }
}

/// A line to glance at before the set: your note, or what to load.
struct CueRow: View {
    let icon: String
    let text: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.small) {
            Image(systemName: icon).font(.footnote.weight(.semibold)).foregroundStyle(Color.plate).frame(minWidth: 18)
            Text(text).font(.callout.weight(.medium)).monospacedDigit().foregroundStyle(Color.ink)
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
        .contentShape(.rect)
    }
}

struct StuckLabel: View {
    let text: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "equal.circle.fill").foregroundStyle(Color.plate)
            Text(text).foregroundStyle(Color.ink)
        }
        .font(.callout.weight(.semibold))
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// For the few things that need a decision.
    func outlined() -> some View {
        padding(Space.medium)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay { RoundedRectangle(cornerRadius: Radius.control).strokeBorder(Color.plate.opacity(0.6), lineWidth: 1) }
    }
}

extension View {
    /// The inside of a half-height sheet, clear of its grabber.
    func sheetPadding() -> some View {
        padding(20).padding(.top, Space.medium).frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

extension View {
    /// For buttons that stay at the bottom while a page scrolls behind them: the page fades out instead of being cut off.
    func fadesOut(into color: Color) -> some View {
        background {
            color.ignoresSafeArea().overlay(alignment: .top) {
                LinearGradient(colors: [color.opacity(0), color], startPoint: .top, endPoint: .bottom)
                    .frame(height: 24).offset(y: -24).allowsHitTesting(false)
            }
        }
    }
}
