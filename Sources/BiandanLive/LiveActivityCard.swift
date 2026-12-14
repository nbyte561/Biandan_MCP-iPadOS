import SwiftUI

// 锁定屏幕上的卡片本体。
//
// 放在共享模块里有两个原因：扩展和主 App 都能编译它 —— 扩展拿它当实时活动的锁屏视图，
// 主 App 用 `BIANDAN_PAD_SHEET=livepreview` 在窗口里放一个「假锁屏」来核对版式
// （模拟器没法用脚本锁屏，否则只能靠肉眼在真机上验）。
//
// 版式遵循 Live Activities HIG：
// - 一块信息：做什么 + 还剩多久，最多两行字；
// - 不按钮、不交互，点整块进 App；
// - 时间交给系统的 timer 文本走，App 不需要每秒推状态。
//
// 标题不会滚动。实时活动的视图是系统从「静态视图快照」渲染的，连续动画（跑马灯、位移循环）
// 不会播 —— 只有 `Text(timerInterval:)` 的走秒、`ProgressView(timerInterval:)` 的推进、
// 以及换 ContentState 时的那次过渡是系统自己动的。所以长标题只能靠截断 / 轻微缩字，
// 想读全文就点卡片进 App。

/// 锁屏卡片：左边一条象限色竖条，中间标题 + 说明，右边倒计时，下面一条进度。
public struct LiveActivityCard: View {
    public let title: String
    public let detail: String
    public let state: TaskActivityAttributes.ContentState
    public let tint: Color

    public init(title: String, detail: String, state: TaskActivityAttributes.ContentState, tint: Color) {
        self.title = title
        self.detail = detail
        self.state = state
        self.tint = tint
    }

    /// 只有「正在进行且有时刻」才画进度条：系统按区间自己推进。
    private var progressRange: ClosedRange<Date>? {
        guard state.phase == .running, let due = state.dueAt, due > state.startedAt else { return nil }
        return state.startedAt...due
    }

    /// 倒计时那一列的宽度。
    ///
    /// WidgetKit 里 `Text(timerInterval:)` 会把给它的宽度**全部占满**，数字却从 frame 的左边开始画：
    /// 给它弹性宽度，标题被挤扁、数字还飘在卡片中间（真机截图量过：内容宽 385pt，数字只画 76pt，
    /// frame 却占 173pt）。所以只能先算这段文字实际多宽，把这一列钉死。
    ///
    /// **不要用 `.fixedSize()` 去「钉」它** —— 3.0.7 试过，扩展直接渲染不出卡片，
    /// 锁屏上整个实时活动都不见了。固定宽度的容器是安全的，`fixedSize` 不是。
    ///
    /// 数值来源：17pt SF Rounded semibold + `monospacedDigit` 下数字前进宽 10.2pt、冒号 7.4pt。
    private var countdownWidth: CGFloat {
        switch state.phase {
        case .completed, .abandoned:
            return 74                                   // 图标 + 「已完成 / 已放弃」
        case .running:
            guard let due = state.dueAt, due > .now else {
                return state.dueAt == nil ? 78 : 56     // 正计时 HH:MM:SS / 「已到期」
            }
            let remaining = due.timeIntervalSinceNow
            let colons: CGFloat = remaining < 3600 ? 1 : 2
            let digits: CGFloat
            if remaining < 3600 { digits = 4 }          // 04:23
            else if remaining < 100 * 3600 { digits = 6 } // 09:42:32
            else { digits = 7 }                          // 97:42:32
            return digits * 10.2 + colons * 7.4 + 2
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                Capsule()
                    .fill(tint)
                    .frame(width: 4, height: 30)

                // 标题列吃掉剩下的宽度，按这个宽度截断。
                VStack(alignment: .leading, spacing: 2) {
                    Text(title.isEmpty ? "（无标题）" : title)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                    Text(detail)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                LiveActivityCountdown(state: state, tint: tint, size: 17)
                    .frame(width: countdownWidth, alignment: .trailing)
            }

            if let range = progressRange {
                ProgressView(timerInterval: range, countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .progressViewStyle(.linear)
                .tint(tint)
                .labelsHidden()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}

/// 倒计时 / 正计时 / 完成态。锁屏卡片和灵动岛共用。
public struct LiveActivityCountdown: View {
    public let state: TaskActivityAttributes.ContentState
    public let tint: Color
    public var size: CGFloat
    public var compact: Bool

    public init(state: TaskActivityAttributes.ContentState, tint: Color, size: CGFloat = 17, compact: Bool = false) {
        self.state = state
        self.tint = tint
        self.size = size
        self.compact = compact
    }

    private var font: Font { .system(size: size, weight: .semibold, design: .rounded) }

    public var body: some View {
        switch state.phase {
        case .running:
            if let due = state.dueAt {
                if due > .now {
                    VStack(alignment: .trailing, spacing: 0) {
                        if !compact {
                            Text("剩余")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        Text(timerInterval: Date.now...due, countsDown: true)
                            .font(font)
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                    }
                } else {
                    Text("已到期")
                        .font(font)
                        .foregroundStyle(.primary)
                }
            } else {
                // 没有具体时刻的待办：正计时，表示这条待办已经挂了多久。
                VStack(alignment: .trailing, spacing: 0) {
                    if !compact {
                        Text("进行中")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    Text(state.startedAt, style: .timer)
                        .font(font)
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                }
            }
        case .completed:
            if compact {
                Image(systemName: "checkmark.circle.fill").font(font).foregroundStyle(tint)
            } else {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                    Text("已完成")
                }
                .font(font)
                .foregroundStyle(tint)
            }
        case .abandoned:
            if compact {
                Image(systemName: "minus.circle.fill").font(font).foregroundStyle(tint)
            } else {
                HStack(spacing: 4) {
                    Image(systemName: "minus.circle.fill")
                    Text("已放弃")
                }
                .font(font)
                .foregroundStyle(tint)
            }
        }
    }
}
