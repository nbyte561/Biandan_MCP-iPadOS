import ActivityKit
import BiandanLive
import SwiftUI
import WidgetKit

// 便单的实时活动入口。锁屏卡片的版式在共享模块 `LiveActivityCard` 里，
// 主 App 的调试预览用的也是同一个视图，改版式只改一处。
//
// 设计照 Apple 的 Live Activities HIG：
// - 锁屏卡片只讲一件事 —— 这条待办是什么、还剩多久；不放进需要点的按钮（HIG 不建议）。
// - 时间一律用 `Text(timerInterval:)` 由系统自己走秒，不需要 App 每秒推状态，也不额外耗电。
//   进度条只有跨度 ≤ 2 小时的用 `ProgressView(timerInterval:)`；跨天的用静态占比
//   （长区间的定时进度条在扩展里渲染不出来，见 `LiveActivityCard.timerProgressRange`）。
// - 最多两行文字 + 一条进度条，再多也会被锁屏裁掉。
// - 颜色只借象限色做一条 4pt 竖色条和计时文字，卡片底交给系统材质，深浅色都不打架。

@main
struct BiandanLiveWidgets: WidgetBundle {
    var body: some Widget {
        TaskLiveActivityWidget()
        FocusLiveActivityWidget()
    }
}

struct TaskLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TaskActivityAttributes.self) { context in
            LiveActivityCard(title: context.attributes.title,
                             detail: context.state.detail,
                             state: context.state,
                             tint: tint(context))
                .activitySystemActionForegroundColor(tint(context))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        Capsule()
                            .fill(tint(context))
                            .frame(width: 4, height: 16)
                        Text(context.attributes.title.isEmpty ? "（无标题）" : context.attributes.title)
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    LiveActivityCountdown(state: context.state, tint: tint(context), size: 13)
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
                LiveActivityCountdown(state: context.state, tint: tint(context), size: 12, compact: true)
            } minimal: {
                Capsule()
                    .fill(tint(context))
                    .frame(width: 3.5, height: 12)
            }
        }
    }

    /// 象限色；做完 / 放弃后换成对勾绿、灰色。
    private func tint(_ context: ActivityViewContext<TaskActivityAttributes>) -> Color {
        switch context.state.phase {
        case .running: return LivePalette.tint(quadrant: context.attributes.quadrant)
        case .completed: return LivePalette.completed
        case .abandoned: return LivePalette.abandoned
        }
    }
}
