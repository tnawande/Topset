import SwiftUI

/// Every number on the Progress tab, in plain words with one example each.
struct NumbersExplained: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                part("Estimated 1RM", "The most you could probably lift once, worked out from a normal set.",
                     example: "weight × (1 + reps ÷ 30)\n185 × (1 + 6 ÷ 30) = 222 lb",
                     "It's called the Epley formula. It makes sets with different weights and reps comparable. "
                         + "A single rep is already a 1RM, so it stays as it is. The estimate is best up to about 10 reps and runs high above 12.")
                part("Best set", "The set with the highest estimated 1RM that day, which isn't always the heaviest.",
                     example: "200 × 3 → 220 lb\n185 × 6 → 222 lb, the best set",
                     "Each dot on a chart is one session's best set. The line only joins sessions you did. It never predicts anything.")
                part("PRs", "A set that beats every earlier session: a heavier weight, or a higher estimated 1RM.",
                     "Your first session has no PRs, because there was nothing to beat. For holds, a longer time at the same weight counts.")
                part("Stuck", "An exercise is flagged after 3 sessions in a row at the same weight with no gain.",
                     "A gain is more reps in your best set, or more reps in total. Changing the weight starts the count again, because that is progress too.")
                part("Weekly sets", "Each set counts 1 for a main muscle and ½ for a muscle that helps.",
                     example: "3 sets of incline bench\nChest 3, front delts 1.5, triceps 1.5",
                     "Front, side and rear delts are counted apart. Weeks start on your phone's first day of the week.")
                part("Bodyweight lifts", "Your body is part of the load.",
                     example: "Pull-up: bodyweight + added weight\nAssisted: bodyweight − assistance",
                     "Topset uses the bodyweight saved with that workout. Without one there's no estimated 1RM, so reps are charted instead.")
                part("What's left out", "Warm-ups never count. Drop sets count toward weekly sets, but not toward strength, because they're lighter on purpose.",
                     "Only finished workouts are used. Nothing here is stored, so if you fix or delete a set, every number is worked out again.")
            }
            .padding(Space.edge)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.ground)
        .navigationTitle("How it's calculated")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func part(_ title: String, _ lead: String, example: String? = nil, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: Space.small) {
            SectionTitle(title)
            Text(lead).foregroundStyle(Color.ink)
            if let example {
                Text(example).font(.callout.weight(.semibold).monospacedDigit()).foregroundStyle(Color.ink).lineSpacing(4)
                    .padding(Space.medium).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.surface, in: .rect(cornerRadius: Radius.control))
            }
            Text(detail).font(.subheadline).foregroundStyle(Color.dim)
        }
    }
}
