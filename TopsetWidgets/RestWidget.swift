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
                .padding(Space.edge)
                .environment(\.colorScheme, .dark)
                .activityBackgroundTint(Color.ground)
                .activitySystemActionForegroundColor(Color.plate)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) { LockScreenRest(state: context.state, isOver: context.isStale, isCompact: true) }
            } compactLeading: {
                Image(systemName: "timer").foregroundStyle(Color.plate)
            } compactTrailing: {
                Countdown(state: context.state, isOver: context.isStale).font(.strong).frame(maxWidth: 46)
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
    /// The Dynamic Island has less height, so there it goes without the bar.
    var isCompact = false

    var body: some View {
        // iOS cuts off anything taller than 160 points, so two lines of name leave little room to spare.
        VStack(spacing: Space.small) {
            HStack(alignment: .center, spacing: Space.medium) {
                VStack(alignment: .leading, spacing: 0) {
                    RestName(name: state.exercise, isCompact: isCompact)
                    if !state.detail.isEmpty { Text(state.detail).font(isCompact ? .footnote : .subheadline).foregroundStyle(Color.dim).lineLimit(1) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if isOver {
                    Text("Rest done").font(.heading).foregroundStyle(Color.plate)
                } else {
                    Countdown(state: state, isOver: false).numeral(.large).foregroundStyle(Color.plate)
                        .lineLimit(1).minimumScaleFactor(0.7).frame(width: 84, alignment: .trailing)
                }
            }
            if !isOver {
                if !isCompact {
                    ProgressView(timerInterval: state.startedAt...max(state.startedAt, state.endsAt), countsDown: true) {} currentValueLabel: {}
                        .tint(Color.plate)
                }
                HStack(spacing: Space.small) {
                    Button(intent: AdjustRestIntent(seconds: -15)) { label("−15s") }
                    Button(intent: AdjustRestIntent(seconds: 15)) { label("+15s") }
                    Button(intent: SkipRestIntent()) { label("Skip") }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).font(.strong).foregroundStyle(Color.ink)
            .frame(maxWidth: .infinity, minHeight: isCompact ? 34 : 40)
            .background(Color.raised, in: .rect(cornerRadius: Radius.control))
    }
}
