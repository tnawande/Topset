import Foundation
import SwiftData
import Testing
@testable import Topset

@MainActor private final class FakeAlerts: RestAlerting {
    /// What iOS would be holding. At most one, like the real thing.
    var pending: (state: RestState, seconds: TimeInterval)?
    func schedule(_ state: RestState, in seconds: TimeInterval) { pending = (state, seconds) }
    func cancel() { pending = nil }
}

@MainActor private final class FakeDisplay: RestDisplaying {
    var shown: RestState?
    func show(_ state: RestState) { shown = state }
    func clear() { shown = nil }
    func settle() async {}
}

@MainActor private final class Clock { var now = Date(timeIntervalSinceReferenceDate: 800_000_000.125) }

@MainActor struct RestTimerTests {
    private let defaults: UserDefaults
    private let alerts = FakeAlerts(), display = FakeDisplay(), clock = Clock()
    private let timer: RestTimer
    private let set = UUID()

    init() throws {
        let name = "rest-\(UUID().uuidString)"
        defaults = try #require(UserDefaults(suiteName: name))
        timer = Self.make(defaults, alerts, display, clock)
    }

    private static func make(_ defaults: UserDefaults, _ alerts: FakeAlerts, _ display: FakeDisplay, _ clock: Clock) -> RestTimer {
        RestTimer(defaults: defaults, alerts: alerts, display: display, now: { clock.now })
    }
    /// A new timer on the same storage, as after the app was closed and opened again.
    private func reopened() -> RestTimer { Self.make(defaults, alerts, display, clock) }
    private func start(_ seconds: Int = 120) { timer.start(after: set, seconds: seconds, exercise: "Bench", detail: "Set 2 of 3, 135 × 8") }
    private var left: Int? { timer.state?.remaining(at: clock.now) }

    @Test func startingSetsTheAlertAndTheLockScreen() {
        start(180)
        #expect(left == 180)
        #expect(alerts.pending?.seconds == 180)
        #expect(display.shown == timer.state)
        #expect(!timer.isOver)
    }

    @Test func plusAndMinusMoveTheAlertToo() {
        start()
        clock.now += 30
        timer.adjust(by: 15)
        #expect(left == 105 && alerts.pending?.seconds == 105)
        timer.adjust(by: -15)
        timer.adjust(by: -15)
        #expect(left == 75 && alerts.pending?.seconds == 75)
        #expect(display.shown == timer.state)
    }

    @Test func takingAwayMoreThanIsLeftEndsItQuietly() {
        start(20)
        clock.now += 10
        timer.adjust(by: -15)
        #expect(timer.state == nil && alerts.pending == nil && display.shown == nil)
    }

    @Test func skipClearsEverythingForGood() {
        start()
        timer.skip()
        #expect(timer.state == nil && alerts.pending == nil && display.shown == nil)
        #expect(reopened().state == nil)
    }

    @Test func theNextSetReplacesTheRest() {
        start(60)
        clock.now += 50
        let second = UUID()
        timer.start(after: second, seconds: 90, exercise: "Row", detail: "")
        #expect(left == 90 && alerts.pending?.seconds == 90 && timer.state?.setID == second)
    }

    @Test func reopeningPartWayShowsTheRightTimeLeft() {
        start(120)
        timer.adjust(by: 15)
        clock.now += 47
        let again = reopened()
        #expect(again.state?.remaining(at: clock.now) == 88)
        #expect(!again.isOver)
        // The alert iOS holds is still the right one, and the buttons still work.
        #expect(alerts.pending?.state.endsAt == again.state?.endsAt)
        again.adjust(by: 15)
        #expect(again.state?.remaining(at: clock.now) == 103)
    }

    @Test func reopeningAfterTheEndSaysDoneWithoutBuzzing() {
        start(60)
        clock.now += 90
        let again = reopened()
        #expect(again.isOver && again.state != nil && again.finishedCount == 0)
        // Launched in the background, it leaves the Lock Screen alone. Only opening the app clears it.
        #expect(display.shown != nil)
        again.refresh()
        #expect(again.isOver && display.shown == nil)
        again.adjust(by: 15)
        #expect(again.isOver)
    }

    @Test func anOldRestIsForgotten() {
        start(60)
        clock.now += 60 + RestTimer.lingering + 1
        let again = reopened()
        again.refresh()
        #expect(again.state == nil && display.shown == nil)
    }

    @Test func undoingTheSetCancelsOnlyItsOwnRest() {
        start()
        timer.cancel(startedBy: UUID())
        #expect(timer.state != nil)
        timer.cancel(startedBy: set)
        #expect(timer.state == nil && alerts.pending == nil)
    }

    @Test func editingTheNextSetUpdatesTheAlertButNotTheTime() {
        start(120)
        clock.now += 20
        let end = timer.state?.endsAt
        timer.updateNext(exercise: "Bench", detail: "Set 2 of 3, 140 × 6")
        #expect(alerts.pending?.state.detail == "Set 2 of 3, 140 × 6" && alerts.pending?.seconds == 100)
        #expect(timer.state?.endsAt == end)
    }

    @Test func secondsRoundTheWayAClockShouldRead() throws {
        start(90)
        let state = try #require(timer.state)
        for passed in 0...90 { #expect(state.remaining(at: state.startedAt.addingTimeInterval(Double(passed))) == 90 - passed) }
        #expect(state.fractionLeft(at: state.startedAt) == 1 && state.fractionLeft(at: state.endsAt) == 0)
    }

    @Test func itBuzzesOnceWhenTheRestRunsOutInTheApp() async throws {
        let live = RestTimer(defaults: defaults, alerts: alerts, display: display)
        live.start(after: set, seconds: 1, exercise: "", detail: "")
        try await Task.sleep(for: .seconds(1.4))
        #expect(live.isOver && live.finishedCount == 1 && display.shown != nil)
    }

    /// The user's own rest time survives relaunches and is part of the backup.
    @Test func aChangedRestTimeIsKept() throws {
        let container = try Persistence.container(inMemory: true), context = container.mainContext
        try Catalogue.seed(context)
        let squat = try #require(context.exercise("Barbell_Squat"))
        #expect(squat.restSeconds == 180)
        squat.restSeconds = 240
        try context.save()
        try Catalogue.seed(context)
        #expect(context.exercise("Barbell_Squat")?.restSeconds == 240)
        let backup = try BackupStore(context: context).snapshot(bodyweight: 0)
        #expect(backup.exercises.first { $0.key == "Barbell_Squat" }?.restSeconds == 240)
    }

    @Test func restChoicesIncludeTheCurrentTime() {
        #expect(EntryCard.restChoices(including: 90).filter { $0 == 90 }.count == 1)
        #expect(EntryCard.restChoices(including: 135).contains(135))
        #expect(Format.clock(90) == "1:30" && Format.clock(5) == "0:05" && Format.clock(600) == "10:00")
    }
}
