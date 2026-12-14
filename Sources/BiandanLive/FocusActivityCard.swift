import SwiftUI

// 锁定屏幕上的专注卡片。
//
// 版式和待办卡片一套（`LiveActivityCard`）：左边象限色竖条、中间标题 + 说明、
// 右边「剩余 + 倒计时」、下面一条进度。区别只在文案和数据：
// - 标题固定是「专注中（25:00）」，括号里是这一轮选定的专注时长；
// - 倒计时是本轮专注的剩余，进度条是本轮专注走过的比例；
// - 暂停时数字和进度条都停住（不推新状态，实时活动自己不会动）。
//
// 定时视图的限制和待办卡片一样：`Text(timerInterval:)` 要固定宽度容器，
// 不能 `.fixedSize()`；进度条区间控制在 ≤ 2 小时（番茄钟最长 60 分钟，安全）。

public struct FocusActivityCard: View {
    public let state: FocusActivityAttributes.ContentState
    public let tint: Color

    public init(state: FocusActivityAttributes.ContentState, tint: Color) {
        self.state = state
        self.tint = tint
    }

    /// 标题：专注中（25:00）／暂停中（25:00）／专注完成。
    private var titleText: String {
        let duration = Self.clock(state.plannedSeconds)
        switch state.phase {
        case .running: return "专注中（\(duration)）"
        case .paused: return "暂停中（\(duration)）"
        case .completed: return "专注完成（\(duration)）"
        }
    }

    /// 这一轮还剩多少秒（暂停时是冻结值）。
    private var remaining: TimeInterval? {
        switch state.phase {
        case .running:
            guard let endAt = state.endAt else { return nil }
            return max(endAt.timeIntervalSinceNow, 0)
        case .paused:
            return state.pausedRemaining
        case .completed:
            return nil
        }
    }

    /// 倒计时那一列的宽度。理由见 `LiveActivityCard.countdownWidth`：
    /// WidgetKit 里 `Text(timerInterval:)` 会把给它的宽度吃满，只能先算文字宽度钉死容器。
    private var countdownWidth: CGFloat {
        guard state.phase != .completed else { return 88 }
        let seconds = remaining ?? state.plannedSeconds
        let digits: CGFloat = seconds < 3600 ? 4 : 6
        let colons: CGFloat = seconds < 3600 ? 1 : 2
        return digits * 10.2 + colons * 7.4 + 2
    }

    /// 运行中：区间 = 「结束时刻往前推计划时长」→ 结束时刻，系统自己推进。
    /// 番茄钟最长 60 分钟，落在「≤ 2 小时才用定时进度条」的安全区里。
    private var timerRange: ClosedRange<Date>? {
        guard state.phase == .running, let endAt = state.endAt else { return nil }
        let start = endAt.addingTimeInterval(-state.plannedSeconds)
        guard start < endAt else { return nil }
        return start...endAt
    }

    /// 暂停时按冻结的剩余算一次静态占比。
    private var pausedProgress: Double? {
        guard state.phase == .paused, let left = state.pausedRemaining else { return nil }
        return min(max(1 - left / state.plannedSeconds, 0), 1)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                Capsule()
                    .fill(tint)
                    .frame(width: 4, height: 30)

                VStack(alignment: .leading, spacing: 2) {
                    Text(titleText)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                    Text(state.detail)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                trailing
                    .frame(width: countdownWidth, alignment: .trailing)
            }

            if let range = timerRange {
                ProgressView(timerInterval: range, countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .progressViewStyle(.linear)
                .tint(tint)
                .labelsHidden()
            } else if let value = pausedProgress {
                ProgressView(value: value)
                    .progressViewStyle(.linear)
                    .tint(tint)
                    .labelsHidden()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    @ViewBuilder
    private var trailing: some View {
        switch state.phase {
        case .running, .paused:
            VStack(alignment: .trailing, spacing: 0) {
                Text(state.phase == .paused ? "已暂停" : "剩余")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                if state.phase == .running, let endAt = state.endAt, endAt > .now {
                    Text(timerInterval: Date.now...endAt, countsDown: true)
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                } else {
                    // 暂停 / 刚好到点：静态数字，不挂 timer 文本。
                    Text(Self.clock(state.pausedRemaining ?? remaining ?? 0))
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                }
            }
        case .completed:
            HStack(spacing: 4) {
                Image(systemName: "checkmark.circle.fill")
                Text("已完成").lineLimit(1)
            }
            .font(.system(size: 17, weight: .semibold, design: .rounded))
            .foregroundStyle(tint)
        }
    }

    /// 「25:00」这种 mm:ss（向上取整，暂停 / 括号里的计划时长都用它）。
    public static func clock(_ seconds: TimeInterval) -> String {
        let total = max(Int(seconds.rounded(.up)), 0)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
