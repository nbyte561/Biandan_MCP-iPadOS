import ActivityKit
import SwiftUI

// 主 App 与实时活动扩展共用的契约。
//
// 两边的进程是分开的：主 App 只负责 request / update / end，扩展只负责画锁屏和灵动岛，
// 中间唯一能传的就是这个 ActivityAttributes。所以这里只放「画界面要用的静态字段」，
// 会变的（剩余时间、状态）放进 ContentState，由系统按 timerInterval 自己刷新。

/// 一条待办的实时活动。
public struct TaskActivityAttributes: ActivityAttributes {
    /// 待办在实时活动上的三种形态。
    public enum Phase: String, Codable, Hashable, Sendable {
        /// 挂在锁屏上倒数（或正数）。
        case running
        /// 已完成：换成对勾，几秒后自动收起。
        case completed
        /// 已放弃：换成减号，几秒后自动收起。
        case abandoned
    }

    public struct ContentState: Codable, Hashable, Sendable {
        public var phase: Phase
        /// 接入实时活动的时刻。没有具体时刻的待办用它做「已进行 xx」的正计时。
        public var startedAt: Date
        /// 这一次待办**自己**的时间段起点（例：11/30 17:32）。
        ///
        /// 进度条按「起点 → 结束」的真实跨度推进。**不要拿 `startedAt` 代替它**：
        /// `startedAt` 只是用户点「接入实时活动」的那一秒，跨十几天的待办刚挂上去时
        /// 进度条几乎是空的，和真实进度完全不符（真机截图撞见过）。
        /// nil 表示全天 / 无日期待办 —— 没有可画的跨度，进度条不画。
        public var spanStartAt: Date?
        /// 这一次待办的结束时刻；nil 表示这条待办没有具体时刻。
        public var dueAt: Date?
        /// 第二行说明，例如「今天 14:00–15:00 · 工作」。
        public var detail: String

        public init(phase: Phase = .running, startedAt: Date = .now, spanStartAt: Date? = nil,
                    dueAt: Date? = nil, detail: String) {
            self.phase = phase
            self.startedAt = startedAt
            self.spanStartAt = spanStartAt
            self.dueAt = dueAt
            self.detail = detail
        }
    }

    /// 执行实例 id（occurrence.id2），主 App 靠它判断「这条待办是不是正挂在锁屏上」。
    public var occurrenceID: String
    public var title: String
    /// 所属分类，空字符串表示未分类。
    public var listName: String
    /// 象限 rawValue，扩展按它取色（两边颜色表必须一致，见 LivePalette）。
    public var quadrant: Int

    public init(occurrenceID: String, title: String, listName: String, quadrant: Int) {
        self.occurrenceID = occurrenceID
        self.title = title
        self.listName = listName
        self.quadrant = quadrant
    }
}

/// 实时活动用的取色表：和 App 里 `Quadrant.tint` 同一组色值，深浅色都跟着系统走。
public enum LivePalette {
    public static func tint(quadrant raw: Int) -> Color {
        switch raw {
        case 0: return adaptive(0xE5483A, dark: 0xFF6D5E)   // 重要且紧急
        case 1: return adaptive(0xE9BC12, dark: 0xF2CE3C)   // 重要但不紧急
        case 2: return adaptive(0x4BA9E0, dark: 0x62B8EA)   // 不重要但紧急
        case 3: return adaptive(0x5DB65A, dark: 0x76C870)   // 不重要且不紧急
        default: return adaptive(0xE9BC12, dark: 0xF2CE3C)  // 专注没关联事项：主题金
        }
    }

    public static let completed = Color(red: 0.18, green: 0.54, blue: 0.17)
    public static let abandoned = Color(white: 0.45)

    public static func adaptive(_ light: UInt32, dark: UInt32) -> Color {
        #if canImport(UIKit)
        return Color(UIColor { traits in
            UIColor(rgb: traits.userInterfaceStyle == .dark ? dark : light)
        })
        #else
        return Color(rgb: light)
        #endif
    }
}

private extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(red: CGFloat((rgb >> 16) & 0xFF) / 255,
                  green: CGFloat((rgb >> 8) & 0xFF) / 255,
                  blue: CGFloat(rgb & 0xFF) / 255,
                  alpha: 1)
    }
}

private extension Color {
    init(rgb: UInt32) {
        self.init(.sRGB,
                  red: Double((rgb >> 16) & 0xFF) / 255,
                  green: Double((rgb >> 8) & 0xFF) / 255,
                  blue: Double(rgb & 0xFF) / 255,
                  opacity: 1)
    }
}
