import Foundation
import SwiftData
import Testing
@testable import Topset

@MainActor struct LibraryTests {
    private func seeded() throws -> (ModelContainer, [ExerciseSummary]) {
        let container = try Persistence.container(inMemory: true)
        try Catalogue.seed(container.mainContext)
        let library = ExerciseLibrary()
        library.reload(container.mainContext)
        return (container, library.items)
    }

    private func names(_ query: String, _ items: [ExerciseSummary]) -> [String] {
        ExerciseSearch.run(.init(query: query), in: items).map(\.name)
    }

    @Test func catalogueIsCompleteAndValid() throws {
        let items = try Catalogue.load()
        #expect(items.count == 899)
        #expect(Set(items.map(\.id)).count == items.count)
        for item in items {
            #expect(ExerciseKind(rawValue: item.kind) != nil)
            #expect(!item.primary.isEmpty)
            #expect((item.primary + item.secondary).allSatisfy { Muscle(rawValue: $0) != nil })
            #expect(item.low <= item.high && item.increment >= 0)
            #expect(item.name.initials.count == 2)
            for image in item.images where PhotoLoader.hasPhotos {
                #expect(Bundle.main.url(forResource: image, withExtension: nil, subdirectory: "ExerciseImages") != nil)
            }
        }
    }

    @Test func shouldersAreSplitIntoHeads() throws {
        let items = Dictionary(uniqueKeysWithValues: try Catalogue.load().map { ($0.name, $0) })
        #expect(items["Side Lateral Raise"]?.primary == ["sideDelts"])
        #expect(items["Face Pull"]?.primary == ["rearDelts"])
        #expect(items["Standing Military Press"]?.primary == ["frontDelts"])
        #expect(items["Barbell Bench Press - Medium Grip"]?.secondary.contains("frontDelts") == true)
        #expect(items["Seated Cable Rows"]?.secondary.contains("rearDelts") == true)
    }

    @Test func seedingTwiceKeepsEdits() throws {
        let (container, items) = try seeded()
        let bench = try #require(container.mainContext.exercise("Barbell_Bench_Press_-_Medium_Grip"))
        bench.increment = 2.5
        try container.mainContext.save()
        try Catalogue.seed(container.mainContext)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<Exercise>()) == items.count)
        #expect(container.mainContext.exercise(bench.key)?.increment == 2.5)
    }

    @Test func searchHandlesSpacingAndShorthand() throws {
        let (_, items) = try seeded()
        #expect(names("pull up", items).first == "Pullups")
        #expect(names("rdl", items).first == "Romanian Deadlift")
        #expect(names("db bench", items).contains("Dumbbell Bench Press"))
        #expect(names("press bench", items).contains("Barbell Bench Press - Medium Grip"))
        #expect(names("zzzz", items).isEmpty)
    }

    @Test func stretchesRankBelowLifts() throws {
        let (_, items) = try seeded()
        let all = ExerciseSearch.run(.init(), in: items)
        let firstOther = try #require(all.firstIndex { !$0.isLift })
        #expect(all[firstOther...].allSatisfy { !$0.isLift })
    }

    @Test func filtersCombine() throws {
        let (_, items) = try seeded()
        let result = ExerciseSearch.run(.init(query: "", muscle: .rearDelts, equipment: "cable"), in: items)
        #expect(!result.isEmpty)
        #expect(result.allSatisfy { $0.primary.contains(.rearDelts) && $0.equipment == "cable" })
    }

    @Test func searchIsFastEnoughToRunPerKeystroke() throws {
        let (_, items) = try seeded()
        let time = ContinuousClock().measure { for _ in 0..<20 { _ = names("incline dumb", items) } }
        #expect(time < .seconds(1))
    }
}
