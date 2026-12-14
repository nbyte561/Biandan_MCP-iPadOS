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
//
// 数字不做上下滚动。`contentTransition(.numericText(countsDown:))` 曾经挂在倒计时上，
// 但按 `ContentTransition` 文档「仅在应用了 Animation 的事务里生效」，而
// `Text(timerInterval:)` 的每秒换字是系统渲染层自己完成的，没有 SwiftUI 事务 ——
// 真机 iPadOS 18.7.8 上实测完全没反应，26 上也不稳定，于是撤掉，改交给系统默认过渡。
//
// 进度条分两套（原因见 `timerProgressRange`）：跨度 ≤ 2 小时的用系统的定时进度条；
// 跨天的用按当前时刻算一次的静态占比 —— 长区间的定时进度条在扩展里渲染不出来。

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

    /// 进度条要画的那段区间，取待办**真实的起止时刻**（`spanStartAt` → `dueAt`），
    /// 不是接入实时活动的时刻：跨十几天的待办刚挂上锁屏时，进度条应该已经走了大半。
    private var progressSpan: (start: Date, due: Date)? {
        guard state.phase == .running,
              let start = state.spanStartAt, let due = state.dueAt, due > start else { return nil }
        return (start, due)
    }

    /// 跨度短的（≤ 2 小时，番茄钟、一场会）交给系统的定时进度条，让它自己跟着秒走。
    ///
    /// **跨度长的不要用**：3.0.9 拿 `ProgressView(timerInterval:)` 跑 17 天的区间，
    /// 真机上锁屏要等几十秒才出卡片 —— 系统那边渲染不出来（和 3.0.7 的 `.fixedSize()`
    /// 是同一类问题：定时视图在扩展里比普通视图脆）。长跨度改成下面按当前时刻算一次的静态值。
    private var timerProgressRange: ClosedRange<Date>? {
        guard let span = progressSpan,
              span.due.timeIntervalSince(span.start) <= 2 * 3600,
              span.start < .now else { return nil }
        return span.start...span.due
    }

    /// 长跨度用的静态进度：按「现在」算一次占比，夹在 0…1。
    /// 17 天的条子一天只挪 6%，不差这一次快照；换状态时系统会重画。
    private var staticProgress: Double? {
        guard let span = progressSpan, timerProgressRange == nil else { return nil }
        let total = span.due.timeIntervalSince(span.start)
        let elapsed = Date.now.timeIntervalSince(span.start)
        return min(max(elapsed / total, 0), 1)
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
            // 图标 17 + 间距 4 + 三个汉字（17pt）51 ≈ 72，再留 16pt 余量：
            // 3.0.8 给的是 74，真机 / 预览里「已完成」被挤成了两行。
            return 88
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

            if let range = timerProgressRange {
                ProgressView(timerInterval: range, countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .progressViewStyle(.linear)
                .tint(tint)
                .labelsHidden()
            } else if let value = staticProgress {
                ProgressView(value: value)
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
                    Text("已完成").lineLimit(1)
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
                    Text("已放弃").lineLimit(1)
                }
                .font(font)
                .foregroundStyle(tint)
            }
        }
    }
}
