import ActivityKit
import SwiftUI
import WidgetKit

@main struct DawnlineWidgets: WidgetBundle {
    var body: some Widget { RunLiveActivity() }
}

struct RunLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RunActivity.self) { context in
            RunCard(state: context.state, isStale: context.isStale).activityBackgroundTint(Color(red: 0.06, green: 0.08, blue: 0.16).opacity(0.6)).activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let steps = context.state.steps, first = steps[0], isStale = context.isStale
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: first.symbol).font(.title2).foregroundStyle(.orange).padding(.leading, 6) }
                DynamicIslandExpandedRegion(.trailing) { Text(timerInterval: first.start...first.end, countsDown: true).font(.title2.weight(.medium)).monospacedDigit().multilineTextAlignment(.trailing).frame(width: 80) }
                DynamicIslandExpandedRegion(.center) { Text(isStale ? "stale" : first.name).font(.headline) }
                DynamicIslandExpandedRegion(.bottom) { Segments(steps: steps, done: context.state.done).padding(.top, 8) }
            } compactLeading: {
                Image(systemName: isStale ? "sun.max.fill" : first.symbol).foregroundStyle(.orange)
            } compactTrailing: {
                Text(timerInterval: isStale ? first.end...(steps.last?.end ?? first.end) : first.start...first.end, countsDown: true).monospacedDigit().foregroundStyle(.orange).multilineTextAlignment(.trailing).frame(width: 46)
            } minimal: {
                ProgressView(timerInterval: first.start...first.end, countsDown: true) { EmptyView() } currentValueLabel: { Image(systemName: first.symbol) }.progressViewStyle(.circular).tint(.orange)
            }
        }
    }
}

struct RunCard: View {
    let state: RunActivity.ContentState
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(isStale ? "STALE" : "FRESH").font(.caption2)
            ForEach(state.steps.prefix(3), id: \.self) { step in
                HStack(spacing: 10) {
                    ProgressView(timerInterval: step.start...step.end, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }.progressViewStyle(.circular).tint(.orange).frame(width: 20, height: 20)
                    Text(step.name)
                    Spacer()
                    Text(timerInterval: step.start...step.end, countsDown: true).monospacedDigit().multilineTextAlignment(.trailing).frame(width: 70)
                }
            }
            Segments(steps: state.steps, done: state.done)
        }
        .foregroundStyle(.white)
        .padding(16)
    }
}

/// One piece for each task. Those to come fill up by themselves, one after the other.
struct Segments: View {
    let steps: [RunActivity.Step]
    let done: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<done, id: \.self) { _ in Capsule().fill(.orange).frame(height: 5) }
            ForEach(steps, id: \.self) { step in
                ProgressView(timerInterval: step.start...step.end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }.progressViewStyle(.linear).tint(.orange)
            }
        }
    }
}
