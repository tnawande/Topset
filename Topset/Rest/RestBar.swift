import SwiftUI
import UIKit

/// The countdown above the log button. The log button stays where it is and works throughout.
struct RestBar: View {
    let timer: RestTimer
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var alertsOff = false

    var body: some View {
        if let state = timer.state {
            VStack(spacing: 8) {
                if timer.isOver { done(state) } else { running(state) }
                if alertsOff {
                    Button("Alerts are off. Turn them on in Settings.") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    }
                    .font(.label).foregroundStyle(Color.plateText).frame(minHeight: 32)
                }
            }
            .padding(.bottom, 8)
            .task(id: phase) { alertsOff = await RestNotifications.areOff() }
        }
    }

    private func running(_ state: RestState) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                TimelineView(.periodic(from: state.startedAt, by: 1)) { context in
                    let left = state.remaining(at: context.date)
                    Text(Format.clock(left)).font(.numeral(36)).foregroundStyle(Color.ink)
                        .contentTransition(.numericText(countsDown: true))
                        .accessibilityLabel("Rest, \(left) seconds left")
                }
                Spacer(minLength: 0)
                Button("−15s") { timer.adjust(by: -15) }.accessibilityLabel("15 seconds less")
                Button("+15s") { timer.adjust(by: 15) }.accessibilityLabel("15 seconds more")
                Button("Skip") { timer.skip() }.accessibilityLabel("Skip rest")
            }
            .buttonStyle(RestButtonStyle())
            TimelineView(.animation(minimumInterval: 0.25)) { context in
                GeometryReader { box in
                    Capsule().fill(Color.raised)
                    Capsule().fill(Color.plate).frame(width: box.size.width * state.fractionLeft(at: context.date))
                }
            }
            .frame(height: 4)
            .accessibilityHidden(true)
        }
    }

    private func done(_ state: RestState) -> some View {
        HStack {
            Text("Rest done").font(.title2).foregroundStyle(Color.plateText)
            Spacer()
            TimelineView(.periodic(from: state.endsAt, by: 1)) { context in
                Text("\(Format.clock(max(0, Int(context.date.timeIntervalSince(state.endsAt) + 0.05)))) ago")
                    .font(.system(size: 16, weight: .medium)).monospacedDigit().foregroundStyle(Color.dim)
            }
        }
        .frame(minHeight: 48)
        .accessibilityElement(children: .combine)
    }
}

private struct RestButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .semibold)).monospacedDigit()
            .foregroundStyle(Color.ink)
            .frame(width: 66, height: 48)
            .background(Color.raised, in: .rect(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(.rect)
    }
}
