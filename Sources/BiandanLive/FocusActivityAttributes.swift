import ActivityKit
import SwiftUI

// 专注（番茄钟）的实时活动契约。
//
// 和待办卡片的区别：待办卡片讲「这件事什么时候结束」，专注卡片讲「这一轮专注还有多久」。
// 两者可以同时挂在锁屏上 —— 系统允许每个 App 同时最多 5 个实时活动
// （超出会报 `ActivityAuthorizationError.targetMaximumExceeded`）。
//
// 但同一个事项不摆两块：专注关联了 A、A 又挂着待办卡片时，只留专注那张
// （规则在 `AppModel+LiveActivity.swift`，这里只负责「画什么」）。

/// 一轮专注。
public struct FocusActivityAttributes: ActivityAttributes {
    public enum Phase: String, Codable, Hashable, Sendable {
        /// 正在专注，倒数 + 进度条都在走。
        case running
        /// 暂停中：剩下多少不动，进度条也停住。
        case paused
        /// 记完了：换成对勾，几秒后自动收起。
        case completed
    }

    public struct ContentState: Codable, Hashable, Sendable {
        public var phase: Phase
        /// 计划时长（秒）。标题括号里的「25:00」和进度条的分母都用它。
        public var plannedSeconds: TimeInterval
        /// 运行中：这一轮的结束时刻（倒计时和进度条都按它走，系统自己刷）。
        public var endAt: Date?
        /// 暂停时剩下的秒数：静态显示，不走秒。
        public var pausedRemaining: TimeInterval?
        /// 第二行说明：关联事项的标题，没有关联时是「未关联事项」。
        public var detail: String

        public init(phase: Phase, plannedSeconds: TimeInterval, endAt: Date? = nil,
                    pausedRemaining: TimeInterval? = nil, detail: String) {
            self.phase = phase
            self.plannedSeconds = max(plannedSeconds, 1)
            self.endAt = endAt
            self.pausedRemaining = pausedRemaining
            self.detail = detail
        }
    }

    /// 关联事项的执行实例 id；空字符串表示这次专注没有关联事项（决定和事项卡片互斥）。
    public var occurrenceID: String
    /// 象限 rawValue（左色条跟着重要 / 紧急程度走）；-1 表示未关联事项。
    public var quadrant: Int

    public init(occurrenceID: String, quadrant: Int) {
        self.occurrenceID = occurrenceID
        self.quadrant = quadrant
    }
}
