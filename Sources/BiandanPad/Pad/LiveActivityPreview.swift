import BiandanLive
import SwiftUI

/// 截图/排查用（只有 `BIANDAN_PAD_SHEET=livepreview` 会打开）：
/// 模拟器没法用脚本锁屏（Simulator 的 Cmd+L 需要辅助功能授权），
/// 所以这里在窗口里摆一块「假锁屏」——渲染的就是实时活动扩展用的那张卡片
/// （共享模块里的 `LiveActivityCard`，扩展和这里编译的是同一份代码）。
struct LiveActivityPreviewSheet: View {
    @Environment(\.dismiss) private var dismiss

    private var running: TaskActivityAttributes.ContentState {
        TaskActivityAttributes.ContentState(
            phase: .running,
            startedAt: Date().addingTimeInterval(-22 * 60),
            dueAt: Date().addingTimeInterval(42 * 60),
            detail: "今天 18:00–18:30 · 工作"
        )
    }

    /// 跨天很远的一条：倒计时是「97:42:32」这种七位数，用来核对它会不会把标题挤掉。
    private var longRunning: TaskActivityAttributes.ContentState {
        TaskActivityAttributes.ContentState(
            phase: .running,
            startedAt: Date().addingTimeInterval(-3 * 3600),
            dueAt: Date().addingTimeInterval(97 * 3600 + 42 * 60),
            detail: "11/30 → 12/17 17:32–23:59 · 工作"
        )
    }

    private var done: TaskActivityAttributes.ContentState {
        TaskActivityAttributes.ContentState(phase: .completed, startedAt: Date(), detail: "今天 · 生活")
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
                    Text("12月13日 星期日").font(.system(size: 13, weight: .medium))
                }
                .foregroundStyle(.white)
                .padding(.bottom, 10)

                VStack(spacing: 14) {
                    LiveActivityCard(title: "每天读 20 页书", detail: running.detail,
                                     state: running, tint: LivePalette.tint(quadrant: 1))
                    LiveActivityCard(title: "《民法典与生活》期末考复习", detail: longRunning.detail,
                                     state: longRunning, tint: LivePalette.tint(quadrant: 3))
                    LiveActivityCard(title: "回运营的排期确认", detail: done.detail,
                                     state: done, tint: LivePalette.completed)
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
