import AVFoundation
import Foundation
import SwiftData
import Testing
import UserNotifications
@testable import Topset

@MainActor private final class FakeAlerts: RestAlerting {
    /// What iOS would be holding. At most one, like the real thing.
    var pending: (state: RestState, seconds: TimeInterval)?
    var warnings = 0
    func aboutToEnd(_ state: RestState, in seconds: TimeInterval) { warnings += 1 }
    func schedule(_ state: RestState, in seconds: TimeInterval) { pending = (state, seconds) }
    func cancel() { pending = nil }
}

@MainActor private final class FakeDisplay: RestDisplaying {
    var shown: RestState?
    func show(_ state: RestState) { shown = state }
    func clear() { shown = nil }
    func settle() async {}
}

@MainActor private final class Buzzer { var count = 0, isInFront = true }

@MainActor private final class Clock { var now = Date(timeIntervalSinceReferenceDate: 800_000_000.125) }

@MainActor struct RestTimerTests {
    private let defaults: UserDefaults
    private let alerts = FakeAlerts(), display = FakeDisplay(), clock = Clock(), buzzer = Buzzer()
    private let timer: RestTimer
    private let set = UUID()

    init() throws {
        let name = "rest-\(UUID().uuidString)"
        defaults = try #require(UserDefaults(suiteName: name))
        timer = Self.make(defaults, alerts, display, clock, buzzer)
    }

    private static func make(_ defaults: UserDefaults, _ alerts: FakeAlerts, _ display: FakeDisplay, _ clock: Clock, _ buzzer: Buzzer) -> RestTimer {
        RestTimer(defaults: defaults, alerts: alerts, display: display, isInFront: { buzzer.isInFront },
                  buzz: { buzzer.count += 1 }, now: { clock.now })
    }
    /// A new timer on the same storage, as after the app was closed and opened again.
    private func reopened() -> RestTimer { Self.make(defaults, alerts, display, clock, buzzer) }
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
        #expect(again.isOver && again.state != nil && buzzer.count == 0)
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
        let live = RestTimer(defaults: defaults, alerts: alerts, display: display, buzz: { buzzer.count += 1 })
        live.start(after: set, seconds: 1, exercise: "", detail: "")
        try await Task.sleep(for: .seconds(1.4))
        #expect(live.isOver && buzzer.count == 1 && display.shown != nil)
        // You were looking at it, so iOS has no second buzz left to give.
        #expect(alerts.pending == nil)
    }

    @Test func withThePhoneLockedTheAlertsAreLeftToIOS() async throws {
        buzzer.isInFront = false
        let live = RestTimer(defaults: defaults, alerts: alerts, display: display, isInFront: { buzzer.isInFront }, buzz: { buzzer.count += 1 })
        live.start(after: set, seconds: 1, exercise: "", detail: "")
        try await Task.sleep(for: .seconds(1.4))
        #expect(live.isOver && buzzer.count == 0 && alerts.pending != nil)
        // Opening the app calls off the second buzz.
        live.refresh()
        #expect(alerts.pending == nil)
    }

    /// iOS vibrates only for alerts with a sound, so the sound has to exist and has to be silent.
    @Test func alertsVibrateWithoutASound() throws {
        let state = RestState(setID: UUID(), exercise: "Bench", detail: "Set 2 of 3", startedAt: .now, endsAt: .now + 90)
        let requests = RestNotifications.requests(for: state, in: 90)
        let times = requests.compactMap { ($0.trigger as? UNTimeIntervalNotificationTrigger)?.timeInterval }
        #expect(times == [90, 92, 98, 100])
        #expect(Set(requests.map(\.identifier)).count == 4)
        #expect(requests.allSatisfy { $0.content.sound == UNNotificationSound(named: UNNotificationSoundName(RestNotifications.silence)) })

        let file = try AVAudioFile(forReading: #require(Bundle.main.url(forResource: RestNotifications.silence, withExtension: nil)))
        #expect(Double(file.length) / file.fileFormat.sampleRate < 30)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
        try file.read(into: buffer)
        let samples = try #require(buffer.floatChannelData)
        #expect(buffer.frameLength > 0 && (0..<Int(buffer.frameLength)).allSatisfy { samples[0][$0] == 0 })
    }

    @Test func theHapticPatternIsValid() throws { #expect(try RestHaptic.pattern().duration > 1) }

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

    @Test func aTestRestLeavesNothingBehind() {
        timer.startTest()
        #expect(timer.isTesting && left == 10 && alerts.pending?.seconds == 10)
        clock.now += 11
        let again = reopened()
        again.refresh()
        #expect(again.state == nil && !again.isOver && display.shown == nil)
    }

    @Test func wakingUpAfterTheEndMakesNoLateBuzz() async throws {
        start(1)
        clock.now += 30
        try await Task.sleep(for: .milliseconds(200))
        #expect(alerts.warnings == 0 && timer.isOver && buzzer.count == 0)
    }

    @Test func theRunningRestFollowsAChangedAlarmSetting() {
        start(90)
        clock.now += 30
        alerts.pending = nil
        timer.alertsChanged()
        #expect(alerts.pending?.seconds == 60)
        // Nothing to hand over once it has ended.
        clock.now += 61
        alerts.pending = nil
        timer.alertsChanged()
        #expect(alerts.pending == nil)
    }

    @Test func openingTheAppStopsWhatIsRinging() {
        start(60)
        clock.now += 61
        reopened().refresh()
        #expect(alerts.pending == nil)
    }

    @Test func restChoicesIncludeTheCurrentTime() {
        #expect(EntryCard.restChoices(including: 90).filter { $0 == 90 }.count == 1)
        #expect(EntryCard.restChoices(including: 135).contains(135))
        #expect(Format.clock(90) == "1:30" && Format.clock(5) == "0:05" && Format.clock(600) == "10:00")
    }
}

@MainActor private final class FakeAlarm: RestAlarming {
    var isReady = true, works = true
    var ringsFor: RestState?
    func set(_ state: RestState) async -> Bool {
        await Task.yield()
        ringsFor = works ? state : nil
        return works
    }
    func clear() { ringsFor = nil }
}

/// The optional alarm, which gets through a Focus.
@MainActor struct RestAlarmTests {
    private let notification = FakeAlerts(), alarm = FakeAlarm()
    private let state = RestState(setID: UUID(), exercise: "Bench", detail: "", startedAt: .now, endsAt: .now + 90)
    private func alerts(inFront: Bool = false) -> RestAlerts { RestAlerts(notification: notification, alarm: alarm, isInFront: { inFront }) }

    @Test func offMeansOnlyTheNotification() async {
        alarm.isReady = false
        let alerts = alerts()
        alerts.schedule(state, in: 90)
        await alerts.settle()
        #expect(notification.pending?.seconds == 90 && alarm.ringsFor == nil)
    }

    @Test func onMeansOnlyTheAlarm() async {
        let alerts = alerts()
        alerts.schedule(state, in: 90)
        await alerts.settle()
        #expect(alarm.ringsFor == state && notification.pending == nil)
    }

    @Test func theNotificationStepsInWhenIOSRefusesTheAlarm() async throws {
        alarm.works = false
        let alerts = alerts()
        alerts.schedule(state, in: 90)
        await alerts.settle()
        #expect(alarm.ringsFor == nil)
        #expect(abs(try #require(notification.pending).seconds - 90) < 5)
    }

    @Test func skippingStraightAwayLeavesNothingToRing() async {
        let alerts = alerts()
        alerts.schedule(state, in: 90)
        alerts.cancel()
        await alerts.settle()
        #expect(alarm.ringsFor == nil && notification.pending == nil)
    }

    @Test func withTheAppOnScreenTheAlarmStaysQuiet() async {
        let front = alerts(inFront: true)
        front.schedule(state, in: 90)
        front.aboutToEnd(state, in: 1)
        await front.settle()
        #expect(alarm.ringsFor == nil && notification.pending?.seconds == 1)
    }

    @Test func turningTheAlarmOffMidRestGoesBackToTheNotification() async {
        let alerts = alerts()
        alerts.schedule(state, in: 90)
        await alerts.settle()
        alarm.isReady = false
        alerts.schedule(state, in: 60)
        await alerts.settle()
        #expect(alarm.ringsFor == nil && notification.pending?.seconds == 60)
    }

    @Test func withThePhoneLockedTheAlarmStays() async {
        let locked = alerts(inFront: false)
        locked.schedule(state, in: 90)
        locked.aboutToEnd(state, in: 1)
        await locked.settle()
        #expect(alarm.ringsFor == state && notification.pending == nil)
    }

    @Test func problemsAreFoundInOrder() {
        #expect(AlertProblem.find(in: .init()) == nil)
        #expect(AlertProblem.find(in: .init(status: .notDetermined)) == nil)
        #expect(AlertProblem.find(in: .init(status: .denied, sound: .disabled)) == .off)
        #expect(AlertProblem.find(in: .init(lockScreen: .disabled, sound: .disabled)) == .notOnLockScreen)
        #expect(AlertProblem.find(in: .init(sound: .disabled)) == .noSound)
        #expect(AlertProblem.find(in: .init(summary: .enabled)) == .inSummary)
        // An allowed alarm needs none of that. One that isn't allowed is worth saying.
        #expect(AlertProblem.find(in: .init(status: .denied, wantsAlarm: true, alarmAllowed: true)) == nil)
        #expect(AlertProblem.find(in: .init(wantsAlarm: true)) == .alarmsOff)
        #expect(AlertProblem.find(in: .init(status: .denied, wantsAlarm: true)) == .off)
    }
}
