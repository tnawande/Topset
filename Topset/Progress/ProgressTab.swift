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
                VStack(alignment: .leading, spacing: Space.section) {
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
                .frame(maxWidth: .infinity)
                .padding([.horizontal, .bottom], Space.edge)
            }
            .overlay { if data.isEmpty { EmptyState("No numbers yet", "Finish a workout to see your estimated 1RMs and weekly sets. PRs start with the second one.") } }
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
        VStack(alignment: .leading, spacing: Space.section) {
            if !data.records.isEmpty {
                VStack(alignment: .leading, spacing: Space.tight) {
                    SectionTitle("Latest PRs")
                    ForEach(data.records.prefix(3)) { record in
                        NavigationLink(value: record.key) { row(record) }.buttonStyle(.plain)
                    }
                }
            }
            VStack(alignment: .leading, spacing: Space.tight) {
                SectionTitle("Your lifts", trailing: data.lifts.contains { $0.summary.measure == .estimatedMax } ? "Est. 1RM" : nil)
                ForEach(data.lifts) { lift in
                    NavigationLink(value: lift.key) { row(lift) }.buttonStyle(.plain)
                }
                if data.records.isEmpty {
                    Text("A PR has to beat an earlier session, so your first ones can come next time.")
                        .font(.subheadline).foregroundStyle(Color.dim).padding(.top, Space.small)
                }
            }
        }
    }

    private func row(_ record: ProgressStore.NewRecord) -> some View {
        AdaptiveStack(spacing: Space.medium) {
            VStack(alignment: .leading, spacing: 2) {
                Text(record.name).font(.strong).foregroundStyle(Color.ink)
                Text(record.text).font(.subheadline).foregroundStyle(Color.plate)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(Days.ago(record.date, now: now)).font(.label).foregroundStyle(Color.dim)
        }
        .multilineTextAlignment(.leading)
        .ruledRow()
    }

    private func row(_ lift: ProgressStore.Lift) -> some View {
        AdaptiveStack(spacing: Space.medium) {
            VStack(alignment: .leading, spacing: 2) {
                Text(lift.name).font(.strong).foregroundStyle(Color.ink)
                if let latest = lift.latest {
                    Text("\(Format.set(weight: latest.best.weight, amount: latest.best.amount, kind: lift.kind)), "
                        + Days.ago(latest.date, now: now).lowercased())
                        .font(.subheadline).foregroundStyle(Color.dim)
                }
                if let plateau = lift.plateau {
                    HStack(spacing: Space.tight) {
                        Image(systemName: "equal.circle.fill")
                        Text("Stuck for \(plateau.flatSessions) sessions")
                    }
                    .font(.label).foregroundStyle(Color.plate)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: Space.medium) {
                if lift.summary.dots.count > 1 { Sparkline(summary: lift.summary) }
                if let last = lift.summary.dots.last {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(Format.number(last.value.rounded())).numeral(.medium).foregroundStyle(Color.ink)
                        Text(lift.summary.shortUnit).font(.label).foregroundStyle(Color.dim)
                    }
                    .fixedSize()
                    .frame(minWidth: 62, alignment: .trailing)
                }
            }
        }
        .multilineTextAlignment(.leading)
        .ruledRow(minHeight: 68)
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
