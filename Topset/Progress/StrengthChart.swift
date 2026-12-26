import Charts
import SwiftUI

/// One dot per session, joined in order. It never draws a trend: the line only connects sessions you did,
/// and with a single session there is no line at all.
struct StrengthChart: View {
    let summary: Strength.Summary
    @Binding var selected: UUID?
    @State private var touched: Date?

    private var dots: [Strength.Dot] { summary.dots }
    /// With this few sessions each one is labelled, and the side scale isn't needed.
    private var isSparse: Bool { dots.count <= 3 }

    var body: some View {
        let labelled = Strength.labelled(dots.map(\.point.date), gap: 0.28)
        Chart {
            ForEach(dots) { dot in
                if dots.count > 1 {
                    LineMark(x: .value("Date", dot.point.date), y: .value("Value", dot.value))
                        .lineStyle(.init(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .foregroundStyle(Color.plate)
                }
            }
            if let dot = dots.first(where: { $0.id == selected }) {
                RuleMark(x: .value("Date", dot.point.date)).lineStyle(.init(lineWidth: 1)).foregroundStyle(Color.dim)
            }
            ForEach(Array(dots.enumerated()), id: \.element.id) { index, dot in
                if dots.count <= 12 || index == dots.count - 1 || dot.id == selected {
                    PointMark(x: .value("Date", dot.point.date), y: .value("Value", dot.value))
                        .symbol { DotMark(isLarge: dot.id == selected || dots.count == 1) }
                        .annotation(position: .top, spacing: 5, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                            if isSparse ? labelled.contains(index) : index == dots.count - 1 {
                                Text(Format.number(dot.value.rounded())).numeral(.small).foregroundStyle(Color.ink)
                            }
                        }
                        .accessibilityLabel(Days.long(dot.point.date))
                        .accessibilityValue("\(Format.number(dot.value.rounded())), \(set(dot))")
                }
            }
        }
        .chartXScale(domain: dates)
        .chartYScale(domain: values)
        .chartXAxis(.hidden)
        .chartYAxis {
            if !isSparse {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine(stroke: .init(lineWidth: 1)).foregroundStyle(Color.hairline)
                    AxisValueLabel().font(.label.monospacedDigit()).foregroundStyle(Color.dim)
                }
            }
        }
        .chartPlotStyle { plot in
            plot.overlay(alignment: .bottom) { Rectangle().fill(Color.hairline).frame(height: 1) }
                .padding(.bottom, isSparse ? 44 : 26)
        }
        .chartOverlay { chart in
            GeometryReader { captions(chart, in: $0, for: labelled) }
        }
        .chartXSelection(value: $touched)
        .onChange(of: touched) {
            selected = touched.flatMap { touched in
                dots.min { abs($0.point.date.timeIntervalSince(touched)) < abs($1.point.date.timeIntervalSince(touched)) }?.id
            }
        }
        .sensoryFeedback(.selection, trigger: selected) { _, new in new != nil }
        .frame(height: dots.count == 1 ? 150 : 220)
        // Dates have to fit side by side under the dots. The list below the chart has the same numbers at full size.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    /// The date, and the set when there's room, centred under each dot. Axis labels would sit beside it, or on days without a session.
    @ViewBuilder private func captions(_ chart: ChartProxy, in space: GeometryProxy, for labelled: Set<Int>) -> some View {
        if let frame = chart.plotFrame.map({ space[$0] }) {
            ForEach(labelled.sorted(), id: \.self) { index in
                if let x = chart.position(forX: dots[index].point.date) {
                    VStack(spacing: 1) {
                        if isSparse { Text(set(dots[index])).font(.footnote.weight(.semibold)).foregroundStyle(Color.ink) }
                        Text(dots[index].point.date, format: isLong ? .dateTime.month(.abbreviated).year() : .dateTime.month(.abbreviated).day())
                            .font(.label).foregroundStyle(Color.dim)
                    }
                    .fixedSize()
                    .position(x: frame.minX + x, y: frame.maxY + (isSparse ? 24 : 15))
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func set(_ dot: Strength.Dot) -> String {
        Format.set(weight: dot.point.best.weight, amount: dot.point.best.amount, kind: summary.kind)
    }

    private var span: TimeInterval {
        guard let first = dots.first, let last = dots.last else { return 0 }
        return last.point.date.timeIntervalSince(first.point.date)
    }
    private var isLong: Bool { span > 300 * 86_400 }

    /// Room on both sides, so dots and labels don't touch the edges.
    private var dates: ClosedRange<Date> {
        guard let first = dots.first?.point.date, let last = dots.last?.point.date else { return .now ... .now.addingTimeInterval(1) }
        let room = max(span * (isSparse ? 0.2 : 0.08), 3_600)
        return first.addingTimeInterval(-room) ... last.addingTimeInterval(room)
    }

    /// Fits the data, but a small change never fills the whole height and looks like a big one.
    private var values: ClosedRange<Double> {
        let all = dots.map(\.value)
        guard let low = all.min(), let high = all.max() else { return 0...1 }
        let height = max(high - low, high * 0.1, 1), middle = (low + high) / 2
        return max(0, middle - height * 0.75) ... middle + height * 0.95
    }
}

private struct DotMark: View {
    let isLarge: Bool
    var body: some View {
        Circle().fill(Color.plate)
            .frame(width: isLarge ? 13 : 9, height: isLarge ? 13 : 9)
            .padding(2).background(Color.surface, in: .circle)
    }
}

/// The shape of the line only, for a list row. The number beside it has the value.
struct Sparkline: View {
    let summary: Strength.Summary
    var body: some View {
        let dots = Array(summary.dots.suffix(12))
        let low = dots.map(\.value).min() ?? 0, high = dots.map(\.value).max() ?? 1
        let height = max(high - low, high * 0.1, 1), middle = (low + high) / 2
        Chart(dots) { dot in
            LineMark(x: .value("Date", dot.point.date), y: .value("Value", dot.value))
                .lineStyle(.init(lineWidth: 2, lineCap: .round, lineJoin: .round)).foregroundStyle(Color.dim)
            if dot.id == dots.last?.id {
                PointMark(x: .value("Date", dot.point.date), y: .value("Value", dot.value)).symbolSize(44).foregroundStyle(Color.plate)
            }
        }
        .chartXAxis(.hidden).chartYAxis(.hidden)
        .chartXScale(range: .plotDimension(padding: 5))
        .chartYScale(domain: middle - height * 0.6 ... middle + height * 0.6)
        .frame(width: 58, height: 30)
        .accessibilityHidden(true)
    }
}
