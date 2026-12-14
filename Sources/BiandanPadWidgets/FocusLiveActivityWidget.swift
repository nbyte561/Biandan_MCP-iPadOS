import ActivityKit
import BiandanLive
import SwiftUI
import WidgetKit

// 专注（番茄钟）的实时活动入口。卡片版式在共享模块 `FocusActivityCard` 里，
// 主 App 的调试预览用同一份视图。
//
// 和待办卡片的设计约定一致：只讲一件事（这一轮专注还剩多久）、不放按钮，
// 时间是 `Text(timerInterval:)` 由系统自己走秒；暂停时换成静态数字（不推状态就不动）。

struct FocusLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusActivityAttributes.self) { context in
            FocusActivityCard(state: context.state, tint: tint(context))
                .activitySystemActionForegroundColor(tint(context))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        Capsule()
                            .fill(tint(context))
                            .frame(width: 4, height: 16)
                        Text("专注中")
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    remaining(context)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.state.detail)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } compactLeading: {
                Capsule()
                    .fill(tint(context))
                    .frame(width: 3.5, height: 12)
            } compactTrailing: {
                remaining(context)
            } minimal: {
                Capsule()
                    .fill(tint(context))
                    .frame(width: 3.5, height: 12)
            }
        }
    }

    /// 剩余时间：运行中跟着系统走秒，暂停 / 完成是静态字。
    @ViewBuilder
    private func remaining(_ context: ActivityViewContext<FocusActivityAttributes>) -> some View {
        let state = context.state
        switch state.phase {
        case .running:
            if let endAt = state.endAt, endAt > .now {
                Text(timerInterval: Date.now...endAt, countsDown: true)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            } else {
                Text("已到点").font(.system(size: 12, weight: .semibold))
            }
        case .paused:
            Text(FocusActivityCard.clock(state.pausedRemaining ?? 0))
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
        case .completed:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint(context))
        }
    }

    /// 关联事项的象限色；没关联时是主题金。
    private func tint(_ context: ActivityViewContext<FocusActivityAttributes>) -> Color {
        LivePalette.tint(quadrant: context.attributes.quadrant)
    }
}
