import BiandanLive
import SwiftUI

/// 截图/排查用（`BIANDAN_PAD_SHEET=livepreview` / `focuspreview` 会打开）：
/// 模拟器没法用脚本锁屏（Simulator 的 Cmd+L 需要辅助功能授权），
/// 所以这里在窗口里摆一块「假锁屏」——渲染的就是实时活动扩展用的那几张卡片
/// （共享模块里的 `LiveActivityCard` / `FocusActivityCard`，扩展和这里编译的是同一份代码）。
///
/// 两类卡片分开看（同屏六张会顶出窗口，而且截图时看不清单张的排版）：
/// 待办卡片用 `livepreview`，专注卡片用 `focuspreview`。
/// 假锁屏预览的两种内容：待办卡片 / 专注卡片。
enum LivePreviewKind: String, Identifiable {
    case tasks, focus
    var id: String { rawValue }
    var showsFocus: Bool { self == .focus }
}

struct LiveActivityPreviewSheet: View {
    var showsFocus = false

    @Environment(\.dismiss) private var dismiss

    // MARK: 待办卡片样例

    private var running: TaskActivityAttributes.ContentState {
        let now = Date()
        return TaskActivityAttributes.ContentState(
            phase: .running,
            startedAt: now.addingTimeInterval(-22 * 60),
            spanStartAt: now.addingTimeInterval(-22 * 60),
            dueAt: now.addingTimeInterval(42 * 60),
            detail: "今天 18:00–18:30 · 工作"
        )
    }

    /// 对齐真机截图那条：《民法典与生活》11/30 17:32 → 12/17 23:59，12/14 接入。
    /// 倒计时是七位数，进度条按真实跨度应该已经走了八成多（不是从 0 起）。
    private var longRunning: TaskActivityAttributes.ContentState {
        let now = Date()
        return TaskActivityAttributes.ContentState(
            phase: .running,
            startedAt: now.addingTimeInterval(-3 * 3600),
            spanStartAt: now.addingTimeInterval(-14 * 86_400),      // 11/30
            dueAt: now.addingTimeInterval(97 * 3600 + 42 * 60),     // 12/17
            detail: "11/30 → 12/17 17:32–23:59 · 工作"
        )
    }

    /// 还没到点的待办：进度条应该是空的，倒计时照走。
    private var upcoming: TaskActivityAttributes.ContentState {
        let now = Date()
        return TaskActivityAttributes.ContentState(
            phase: .running,
            startedAt: now,
            spanStartAt: now.addingTimeInterval(2 * 3600),
            dueAt: now.addingTimeInterval(3 * 3600),
            detail: "今天 18:00–19:00 · 生活"
        )
    }

    private var done: TaskActivityAttributes.ContentState {
        TaskActivityAttributes.ContentState(phase: .completed, startedAt: Date(), detail: "今天 · 生活")
    }

    // MARK: 专注卡片样例

    /// 进行中：25 分钟番茄钟，已经走了 6 分钟（还剩 19 分左右）。
    private var focusRunning: FocusActivityAttributes.ContentState {
        let now = Date()
        return FocusActivityAttributes.ContentState(
            phase: .running,
            plannedSeconds: 25 * 60,
            endAt: now.addingTimeInterval(19 * 60 + 8),
            detail: "《民法典与生活》期末考复习"
        )
    }

    /// 暂停中：数字和进度条都冻结。
    private var focusPaused: FocusActivityAttributes.ContentState {
        FocusActivityAttributes.ContentState(
            phase: .paused,
            plannedSeconds: 45 * 60,
            pausedRemaining: 31 * 60 + 46,
            detail: "回运营的排期确认"
        )
    }

    /// 记完：换成对勾，几秒后收起。
    private var focusDone: FocusActivityAttributes.ContentState {
        FocusActivityAttributes.ContentState(
            phase: .completed,
            plannedSeconds: 15 * 60,
            detail: "未关联事项"
        )
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.09, green: 0.10, blue: 0.17),
                                    Color(red: 0.20, green: 0.14, blue: 0.20)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 22) {
                VStack(spacing: 2) {
                    Text("17:20").font(.system(size: 54, weight: .light, design: .rounded))
                    Text(showsFocus ? "12月13日 星期日 · 专注卡片" : "12月13日 星期日")
                        .font(.system(size: 13, weight: .medium))
                }
                .foregroundStyle(.white)
                .padding(.bottom, 10)

                VStack(spacing: 14) {
                    if showsFocus {
                        FocusActivityCard(state: focusRunning, tint: LivePalette.tint(quadrant: 1))
                        FocusActivityCard(state: focusPaused, tint: LivePalette.tint(quadrant: 2))
                        FocusActivityCard(state: focusDone, tint: LivePalette.tint(quadrant: -1))
                    } else {
                        LiveActivityCard(title: "每天读 20 页书", detail: running.detail,
                                         state: running, tint: LivePalette.tint(quadrant: 1))
                        LiveActivityCard(title: "《民法典与生活》期末考复习", detail: longRunning.detail,
                                         state: longRunning, tint: LivePalette.tint(quadrant: 3))
                        LiveActivityCard(title: "取快递", detail: upcoming.detail,
                                         state: upcoming, tint: LivePalette.tint(quadrant: 2))
                        LiveActivityCard(title: "回运营的排期确认", detail: done.detail,
                                         state: done, tint: LivePalette.completed)
                    }
                }
                // 锁屏上的实时活动卡片就是一条 380pt 宽的圆角条，这里按真实尺寸摆。
                .frame(width: 380)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .shadow(color: .black.opacity(0.3), radius: 12, y: 6)

                Button("关闭") { dismiss() }
                    .buttonStyle(.themed)
                    .padding(.top, 8)
            }
        }
        .tint(Theme.accent)
    }
}
