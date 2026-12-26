import SwiftUI
import UserNotifications

/// What would keep the end of a rest from reaching you, worst first.
/// iOS doesn't tell apps like this one whether a Focus is on, so that can only be explained, not detected.
enum AlertProblem: Equatable, Sendable {
    case off, notOnLockScreen, noSound, inSummary, alarmsOff

    var message: String {
        switch self {
        case .off: "Notifications are off, so nothing tells you when a rest ends."
        case .notOnLockScreen: "Rest alerts won't show on your Lock Screen."
        case .noSound: "Rest alerts are silent. Turn on Sounds."
        case .inSummary: "iOS holds rest alerts for your scheduled summary, so they come late."
        case .alarmsOff: "Alarms are off for Topset, so rests end with a normal alert."
        }
    }

    struct Settings: Equatable, Sendable {
        var status = UNAuthorizationStatus.authorized
        var alert = UNNotificationSetting.enabled
        var lockScreen = UNNotificationSetting.enabled
        var sound = UNNotificationSetting.enabled
        var summary = UNNotificationSetting.disabled
        var wantsAlarm = false
        var alarmAllowed = false
    }

    static func find(in settings: Settings) -> AlertProblem? {
        // The alarm doesn't depend on any notification setting.
        if settings.wantsAlarm && settings.alarmAllowed { return nil }
        switch settings.status {
        case .denied: return .off
        case .notDetermined: return nil // Asked when the first workout starts.
        default: break
        }
        if settings.lockScreen == .disabled { return .notOnLockScreen }
        if settings.sound == .disabled { return .noSound }
        if settings.summary == .enabled { return .inSummary }
        return settings.wantsAlarm ? .alarmsOff : settings.alert == .disabled ? .notOnLockScreen : nil
    }

    @MainActor static func current() async -> AlertProblem? {
        let now = await UNUserNotificationCenter.current().notificationSettings()
        return find(in: Settings(status: now.authorizationStatus, alert: now.alertSetting, lockScreen: now.lockScreenSetting,
                                 sound: now.soundSetting, summary: now.scheduledDeliverySetting,
                                 wantsAlarm: RestAlarm.isSupported && RestAlarm.isWanted, alarmAllowed: RestAlarm.isAllowed))
    }
}

/// Says what's wrong with rest alerts and opens the right page to fix it. Takes no room when all is well.
struct AlertWarning: View {
    /// Space below, only while there is something to say.
    var gap: CGFloat = 0
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @AppStorage(RestAlarm.setting) private var wantsAlarm = false
    @State private var problem: AlertProblem?

    var body: some View {
        // A container that always exists, so the check also runs while nothing is shown.
        VStack(spacing: 0) {
            if let problem {
                Button {
                    let page = problem == .alarmsOff ? UIApplication.openSettingsURLString : UIApplication.openNotificationSettingsURLString
                    if let url = URL(string: page) { openURL(url) }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "bell.slash.fill").font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.plateText)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(problem.message).font(.system(size: 15, weight: .medium)).foregroundStyle(Color.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("Open Settings").font(.label).foregroundStyle(Color.plateText)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .background(Color.surface, in: .rect(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.plate.opacity(0.6), lineWidth: 1))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.bottom, gap)
            }
        }
        // Again after coming back from Settings.
        .task(id: "\(phase)\(wantsAlarm)") { problem = await AlertProblem.current() }
    }
}

/// Settings for how a rest ends.
struct RestSection: View {
    @AppStorage(RestAlarm.setting) private var wantsAlarm = false
    @Environment(\.openURL) private var openURL
    @State private var refused = false
    private let rest = RestTimer.shared

    var body: some View {
        Section {
            if RestAlarm.isSupported {
                Toggle("Ring like an alarm", isOn: $wantsAlarm).tint(Color.plate)
            }
            Button(rest.isTesting ? "Lock your phone now" : "Test the alert in 10 seconds", systemImage: "bell") {
                Task {
                    await RestNotifications.requestPermission()
                    rest.startTest()
                }
            }
            .disabled(rest.state != nil)
        } header: { Text("Rest timer") } footer: {
            VStack(alignment: .leading, spacing: 0) {
                AlertWarning(gap: 12)
                Text(RestAlarm.isSupported
                    ? "A Focus or silent mode can mute the normal alert. The alarm rings through both until you stop it. While Topset is on screen you only get the short sound."
                    : "A Focus can mute this alert. To let it through, open Settings, Focus, and add Topset to the allowed apps.")
            }
        }
        .onChange(of: wantsAlarm) {
            guard wantsAlarm else { return rest.alertsChanged() }
            Task {
                if await RestAlarm.requestPermission() { return rest.alertsChanged() }
                (wantsAlarm, refused) = (false, true)
            }
        }
        .alert("Alarms are off for Topset", isPresented: $refused) {
            Button("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
            Button("Not now", role: .cancel) {}
        } message: { Text("Allow Alarms in Settings, then turn this on again.") }
    }
}
