import Foundation

/// Works out plates for a bar or a plate-loaded machine. Pure functions, weights in lb.
///
/// Sets are stored as totals. Plates are only ever worked out from a total and the starting weight an exercise has now,
/// so changing that starting weight can't change a set that was already logged.
enum PlateMath {
    /// Every size the app knows. Each is a multiple of `unit`.
    static let allSizes: [Double] = [45, 35, 25, 10, 5, 2.5, 1.25]
    static let usualSizes: [Double] = [45, 35, 25, 10, 5, 2.5]
    private static let unit = 1.25

    /// What the bar or machine weighs with nothing on it.
    struct Bar: Equatable, Sendable {
        var weight: Double
        var noun = "bar"
    }

    struct Load: Equatable, Sendable {
        /// On one side, heaviest first.
        var plates: [Double]
        var total: Double
    }

    static func total(bar: Double, plates: [Double]) -> Double { bar + 2 * plates.reduce(0, +) }

    /// The plates to put on each side. When the exact total can't be made, the closest one that can, rounding down on a tie.
    /// Nil when the total is lighter than the bar.
    static func load(for total: Double, bar: Double, sizes: [Double]) -> Load? {
        guard total >= bar else { return nil }
        let units = sizes.filter(allSizes.contains).map { Int($0 / unit) }.sorted(by: >)
        let exact = (total - bar) / 2 / unit
        // Which amounts can be made at all, up to one small plate more than needed.
        let limit = Int(exact.rounded(.up)) + (units.last ?? 0)
        var possible = Array(repeating: false, count: limit + 1)
        possible[0] = true
        for amount in stride(from: 1, through: limit, by: 1) {
            possible[amount] = units.contains { $0 <= amount && possible[amount - $0] }
        }
        var left = possible.indices.filter { possible[$0] }.min { abs(Double($0) - exact) < abs(Double($1) - exact) } ?? 0
        // Heaviest first, the way a bar gets loaded, but never into a corner the small plates can't finish.
        var plates: [Double] = []
        while left > 0, let next = units.first(where: { $0 <= left && possible[left - $0] }) {
            plates.append(Double(next) * unit)
            left -= next
        }
        return Load(plates: plates, total: Self.total(bar: bar, plates: plates))
    }

    /// "35 bar + 45 + 5 per side = 135 lb"
    static func text(_ bar: Bar, plates: [Double]) -> String {
        guard !plates.isEmpty else { return bar.weight > 0 ? "Just the \(Format.number(bar.weight)) lb \(bar.noun)" : "No plates" }
        let start = bar.weight > 0 ? "\(Format.number(bar.weight)) \(bar.noun) + " : ""
        return start + plates.map(Format.number).joined(separator: " + ")
            + " per side = \(Format.number(total(bar: bar.weight, plates: plates))) lb"
    }

    /// How to load `total`, in one line. Pass `plates` when they are already on the bar.
    static func guide(for total: Double, bar: Bar, sizes: [Double], plates: [Double]? = nil) -> String {
        if let plates { return text(bar, plates: plates) }
        guard let load = load(for: total, bar: bar.weight, sizes: sizes) else {
            return "\(Format.number(total)) lb is lighter than the \(Format.number(bar.weight)) lb \(bar.noun)."
        }
        return load.total == total ? text(bar, plates: load.plates) : "Closest with your plates: \(text(bar, plates: load.plates))"
    }

    // MARK: Setting

    static let settingKey = "plateSizes"
    static let settingDefault = encode(usualSizes)
    static func encode(_ sizes: [Double]) -> String { sizes.map { String($0) }.joined(separator: ",") }
    static func decode(_ text: String) -> [Double] {
        let chosen = text.split(separator: ",").compactMap { Double($0) }
        return allSizes.filter(chosen.contains)
    }
}
