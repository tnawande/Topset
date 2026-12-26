import SwiftData
import SwiftUI

struct ProgressTab: View {
    private enum Section: String, CaseIterable { case strength = "Strength", muscles = "Weekly sets" }
    @Environment(\.modelContext) private var context
    @State private var section = Section.strength
    @State private var data = ProgressStore.Snapshot()
    @State private var explaining = false
    @State private var exporting = false
    private let clock = DayClock.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if !data.isEmpty {
                        Picker("Show", selection: $section) {
                            ForEach(Section.allCases, id: \.self) { Text($0.rawValue) }
                        }
                        .pickerStyle(.segmented)
                        switch section {
                        case .strength: StrengthList(data: data, now: clock.now)
                        case .muscles: MuscleSetsView(weeks: data.weeks, now: clock.now)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .overlay {
                if data.isEmpty {
                    ContentUnavailableView("No progress yet", systemImage: "chart.line.uptrend.xyaxis",
                                           description: Text("Finish a workout and your numbers show up here."))
                }
            }
            .background(Color.ground)
            .navigationTitle("Progress")
            .toolbar {
                Button("How it's calculated", systemImage: "info.circle") { explaining = true }
                Button("Export as CSV", systemImage: "square.and.arrow.up") { exporting = true }.disabled(data.isEmpty)
            }
            .navigationDestination(for: String.self) { LiftProgressView(key: $0) }
            .exportsCSV(when: $exporting)
        }
        .sheet(isPresented: $explaining) {
            NavigationStack {
                NumbersExplained().toolbar { Button("Done") { explaining = false } }
            }
        }
        .refreshesWithData { data = ProgressStore(context: context).snapshot() }
        .onChange(of: clock.now) { data = ProgressStore(context: context).snapshot() }
    }
}

private struct StrengthList: View {
    let data: ProgressStore.Snapshot
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            if !data.records.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Latest PRs").font(.title2).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
                    ForEach(data.records.prefix(3)) { record in
                        NavigationLink(value: record.key) { row(record) }.buttonStyle(.plain)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Your lifts").font(.title2).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
                    Spacer()
                    if data.lifts.contains(where: { $0.summary.measure == .estimatedMax }) {
                        Text("Est. 1RM").font(.label).foregroundStyle(Color.dim)
                    }
                }
                ForEach(data.lifts) { lift in
                    NavigationLink(value: lift.key) { row(lift) }.buttonStyle(.plain)
                }
                if data.records.isEmpty {
                    Text("A PR has to beat an earlier session, so your first ones can come next time.")
                        .font(.subheadline).foregroundStyle(Color.dim).padding(.top, 10)
                }
            }
        }
    }

    private func row(_ record: ProgressStore.NewRecord) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(record.name).font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.ink).lineLimit(1)
                Text(record.text).font(.subheadline).foregroundStyle(Color.plateText)
            }
            Spacer(minLength: 0)
            Text(Days.ago(record.date, now: now)).font(.label).foregroundStyle(Color.dim)
        }
        .listRow(minHeight: 56)
    }

    private func row(_ lift: ProgressStore.Lift) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(lift.name).font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.ink).lineLimit(2)
                if let latest = lift.latest {
                    Text("\(Format.set(weight: latest.best.weight, amount: latest.best.amount, kind: lift.kind)), "
                        + Days.ago(latest.date, now: now).lowercased())
                        .font(.subheadline).foregroundStyle(Color.dim)
                }
                if let plateau = lift.plateau {
                    Label("Stuck for \(plateau.flatSessions) sessions", systemImage: "equal.circle.fill")
                        .font(.label).foregroundStyle(Color.plateText)
                }
            }
            Spacer(minLength: 0)
            if lift.summary.dots.count > 1 { Sparkline(summary: lift.summary) }
            if let last = lift.summary.dots.last {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(Format.number(last.value.rounded())).font(.numeral(28)).foregroundStyle(Color.ink)
                    Text(lift.summary.shortUnit).font(.label).foregroundStyle(Color.dim)
                }
                .frame(minWidth: 62, alignment: .trailing)
            }
        }
        .listRow(minHeight: 68)
    }
}

private extension View {
    func listRow(minHeight: CGFloat) -> some View {
        padding(.vertical, 8)
            .frame(minHeight: minHeight)
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
            .overlay(alignment: .bottom) { Rectangle().fill(Color.hairline).frame(height: 0.5) }
    }
}

extension Strength.Summary {
    var shortUnit: String {
        switch measure {
        case .estimatedMax: "lb"
        case .reps: "reps"
        case .seconds: "s"
        case nil: ""
        }
    }
    /// What the big number means, e.g. "lb per hand, estimated 1RM".
    var unit: String {
        switch measure {
        case .estimatedMax: kind == .dumbbell ? "lb per hand, estimated 1RM" : "lb estimated 1RM"
        case .reps: "reps, best set"
        case .seconds: "seconds, best set"
        case nil: ""
        }
    }
}
