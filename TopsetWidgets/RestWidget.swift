import ActivityKit
import SwiftUI
import WidgetKit

@main
struct TopsetWidgets: WidgetBundle {
    var body: some Widget { RestWidget() }
}

struct RestWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestAttributes.self) { context in
            LockScreenRest(state: context.state, isOver: context.isStale)
                .padding(16)
                .environment(\.colorScheme, .dark)
                .activityBackgroundTint(Color(red: 0.047, green: 0.047, blue: 0.051))
                .activitySystemActionForegroundColor(Color.plate)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) { LockScreenRest(state: context.state, isOver: context.isStale) }
            } compactLeading: {
                Image(systemName: "timer").foregroundStyle(Color.plate)
            } compactTrailing: {
                Countdown(state: context.state, isOver: context.isStale).font(.system(size: 15, weight: .bold)).frame(maxWidth: 46)
            } minimal: {
                Image(systemName: "timer").foregroundStyle(Color.plate)
            }
            .keylineTint(Color.plate)
        }
    }
}

/// iOS counts this down on its own, so it's right even when the app isn't running.
private struct Countdown: View {
    let state: RestState
    let isOver: Bool
    var body: some View {
        if isOver {
            Text("0:00")
        } else {
            Text(timerInterval: state.startedAt...max(state.startedAt, state.endsAt), countsDown: true)
                .multilineTextAlignment(.trailing).monospacedDigit()
        }
    }
}

private struct LockScreenRest: View {
    let state: RestState
    let isOver: Bool

    var body: some View {
        VStack(spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.exercise).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.ink)
                    if !state.detail.isEmpty { Text(state.detail).font(.system(size: 14)).foregroundStyle(Color.dim) }
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                if isOver {
                    Text("Rest done").font(.title2).foregroundStyle(Color.plate)
                } else {
                    Countdown(state: state, isOver: false).font(.numeral(40)).foregroundStyle(Color.plate).frame(width: 100, alignment: .trailing)
                }
            }
            if !isOver {
                ProgressView(timerInterval: state.startedAt...max(state.startedAt, state.endsAt), countsDown: true) {} currentValueLabel: {}
                    .tint(Color.plate)
                HStack(spacing: 8) {
                    Button(intent: AdjustRestIntent(seconds: -15)) { label("−15s") }
                    Button(intent: AdjustRestIntent(seconds: 15)) { label("+15s") }
                    Button(intent: SkipRestIntent()) { label("Skip") }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.ink)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(Color.raised, in: .rect(cornerRadius: 10))
    }
}
