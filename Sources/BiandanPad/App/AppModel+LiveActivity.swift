import ActivityKit
import BiandanLive
import Foundation

// 实时活动：把待办 / 专注挂到锁定屏幕上。
//
// 规则（Apple HIG + 系统限制）：
// - 只在用户主动点（或开始专注）时开始，不在后台自己冒出来；
// - 系统允许每个 App 同时最多 5 个实时活动（超了报 `targetMaximumExceeded`），
//   所以待办卡片最多 5 张，专注卡片挂着时最多 4 张，超了先收最早挂的那张；
// - 同一个事项不摆两块：专注关联 A、A 自己又挂着待办卡片时，只留专注那张；
// - 事情结束后先换状态（对勾 / 减号）停 3 秒再收，让用户看到结果。

extension AppModel {
    /// 同时能挂几张待办卡片：专注卡片占一个名额。
    private var taskActivityLimit: Int { focusActivity == nil ? 5 : 4 }

    /// 这条待办是不是正挂在锁屏上。
    func isLiveActivity(_ item: OccurrenceItem) -> Bool { taskActivities[item.id] != nil }

    /// 这条待办是不是已经由「专注」卡片代表（专注关联了它）。
    func isFocusLiveActivity(_ item: OccurrenceItem) -> Bool {
        focusActivity?.attributes.occurrenceID == item.id
    }

    /// 系统「设置 › 便单 › 实时活动」总开关。
    var liveActivitiesAllowed: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    // MARK: - 待办卡片

    /// 接入实时活动。这条已经挂着就什么都不做。
    func startLiveActivity(for item: OccurrenceItem) async {
        guard liveActivitiesAllowed else {
            operationError = "实时活动没打开：到「设置 › 便单」里允许实时活动后再试。"
            return
        }
        if let current = taskActivities[item.id] {
            if current.activityState == .active { return }
            // 已经结束 / 被系统撤掉的那张先清掉再重开。
            taskActivities[item.id] = nil
            await current.end(nil, dismissalPolicy: .immediate)
        }
        // 专注已经代表这条事项：不再摆第二块（专注里的倒计时就是它）。
        if isFocusLiveActivity(item) {
            operationError = "「\(item.task.taskTitle)」正在专注，锁屏上已经有它的专注卡片了。"
            return
        }
        // 重装 / 上次退出后，系统里可能还留着上一版的实时活动，App 手里的句柄已经没了。
        // 先收掉同 id 的孤儿，否则同一件事会重复出现。
        for stale in Activity<TaskActivityAttributes>.activities
        where stale.attributes.occurrenceID == item.id && stale.id != taskActivities[item.id]?.id {
            await stale.end(nil, dismissalPolicy: .immediate)
        }
        await dropOldestTaskActivitiesIfNeeded()
        let attributes = TaskActivityAttributes(occurrenceID: item.id,
                                                title: item.task.taskTitle,
                                                listName: snapshot.list(item.task.id3)?.displayName ?? "",
                                                quadrant: item.task.quadrant.rawValue)
        let content = ActivityContent(state: liveState(for: item, phase: .running),
                                      staleDate: dueMoment(item)?.addingTimeInterval(1800))
        do {
            taskActivities[item.id] = try Activity.request(attributes: attributes, content: content, pushType: nil)
        } catch {
            operationError = "接入实时活动失败：\(error.localizedDescription)"
        }
    }

    /// 收起某条待办的卡片。`phase` 为完成 / 放弃时先换状态，停 3 秒再撤。
    func endLiveActivity(_ item: OccurrenceItem,
                         phase: TaskActivityAttributes.Phase? = nil) async {
        guard let activity = taskActivities.removeValue(forKey: item.id) else { return }
        await end(activity, phase: phase)
    }

    /// 收起所有待办卡片（退出登录等场景用）。
    func endAllTaskActivities() async {
        let all = taskActivities
        taskActivities = [:]
        for activity in all.values { await end(activity, phase: nil) }
    }

    private func end(_ activity: Activity<TaskActivityAttributes>,
                     phase: TaskActivityAttributes.Phase?) async {
        guard let phase else {
            await activity.end(nil, dismissalPolicy: .immediate)
            return
        }
        var finished = activity.content.state
        finished.phase = phase
        await activity.update(ActivityContent(state: finished, staleDate: nil))
        await activity.end(nil, dismissalPolicy: .after(Date().addingTimeInterval(3)))
    }

    /// 名额不够时先收最早挂的那张（`startedAt` 就是接入时刻）。
    private func dropOldestTaskActivitiesIfNeeded() async {
        while taskActivities.count >= taskActivityLimit {
            guard let oldest = taskActivities.min(by: { $0.value.content.state.startedAt < $1.value.content.state.startedAt })
            else { return }
            taskActivities[oldest.key] = nil
            await end(oldest.value, phase: nil)
        }
    }

    // MARK: - 专注卡片

    /// 开始 / 暂停 / 继续专注后同步卡片：没有就挂一张，有就更新内容。
    ///
    /// 关联事项自己挂着待办卡片时先收掉它 —— 同一个事项只留专注这张。
    func syncFocusLiveActivity(for session: PomodoroSession) async {
        guard liveActivitiesAllowed else { return }
        let linkedID = session.link?.occurrenceID ?? ""
        if !linkedID.isEmpty, let duplicate = taskActivities[linkedID] {
            taskActivities[linkedID] = nil
            // 记下来：专注结束后把它还回去（用户本来是把它挂在锁屏上的）。
            suppressedTaskLiveActivityID = linkedID
            await end(duplicate, phase: nil)
        }
        await dropOldestTaskActivitiesIfNeeded()
        let content = ActivityContent(state: focusState(session),
                                      staleDate: session.isPaused
                                          ? nil
                                          : Date().addingTimeInterval(session.remaining(at: Date()) + 1800))
        if let activity = focusActivity {
            guard activity.content.state != content.state else { return }
            await activity.update(content)
            return
        }
        // 上一轮留下的孤儿（比如刚重装过）：先收掉再挂新的。
        for stale in Activity<FocusActivityAttributes>.activities {
            await stale.end(nil, dismissalPolicy: .immediate)
        }
        let item = linkedID.isEmpty ? nil : snapshot.item(occurrenceID: linkedID)
        let attributes = FocusActivityAttributes(occurrenceID: linkedID,
                                                 quadrant: item?.task.quadrant.rawValue ?? -1)
        do {
            focusActivity = try Activity.request(attributes: attributes, content: content, pushType: nil)
        } catch {
            operationError = "专注接入实时活动失败：\(error.localizedDescription)"
        }
    }

    /// 收起专注卡片。`phase` 为 `.completed` 时先换成对勾，停 3 秒再撤。
    func endFocusLiveActivity(_ phase: FocusActivityAttributes.Phase? = nil) async {
        guard let activity = focusActivity else { return }
        focusActivity = nil
        // 开始时被让位的那张待办卡片：专注结束后还回去（事项还在待完成才还）。
        if let id = suppressedTaskLiveActivityID {
            suppressedTaskLiveActivityID = nil
            if let item = snapshot.item(occurrenceID: id), item.status == .pending {
                Task { await startLiveActivity(for: item) }
            }
        }
        guard let phase else {
            await activity.end(nil, dismissalPolicy: .immediate)
            return
        }
        var finished = activity.content.state
        finished.phase = phase
        await activity.update(ActivityContent(state: finished, staleDate: nil))
        await activity.end(nil, dismissalPolicy: .after(Date().addingTimeInterval(3)))
    }

    // MARK: - 同步

    /// 数据刷新后同步所有实时活动：待办不再「待完成」就收掉，改了时刻就更新倒计时。
    /// 由 `apply(loaded:)` 每次贴快照后调用。
    func reconcileLiveActivities() {
        for (id, activity) in taskActivities {
            guard let item = snapshot.item(occurrenceID: id) else {
                taskActivities[id] = nil
                Task { await end(activity, phase: nil) }
                continue
            }
            switch item.status {
            case .pending:
                // 专注已经代表它了：待办卡片让位。
                if isFocusLiveActivity(item) {
                    taskActivities[id] = nil
                    Task { await end(activity, phase: nil) }
                    continue
                }
                let fresh = liveState(for: item, phase: .running)
                guard !sameLook(fresh, activity.content.state) else { continue }
                Task { await activity.update(ActivityContent(state: fresh, staleDate: fresh.dueAt?.addingTimeInterval(1800))) }
            case .completed:
                taskActivities[id] = nil
                Task { await end(activity, phase: .completed) }
            case .abandoned:
                taskActivities[id] = nil
                Task { await end(activity, phase: .abandoned) }
            }
        }
        // 计时没了（App 重启后计时没持久化 / 用户取消）而卡片还挂着：收掉。
        if pomodoro == nil, focusActivity != nil {
            Task { await endFocusLiveActivity() }
        }
    }

    /// 只比「显示上真的会变」的字段。不能直接用 `ContentState` 整体相等：
    /// 状态写进系统 / 读回来会过一遍 JSON，`Date` 的双精度会被截断，
    /// 于是整体比较永远是 false —— 同步一次就打一次 `update`，白耗电还容易被系统限流。
    private func sameLook(_ a: TaskActivityAttributes.ContentState,
                          _ b: TaskActivityAttributes.ContentState) -> Bool {
        func sameMoment(_ x: Date?, _ y: Date?) -> Bool {
            switch (x, y) {
            case (nil, nil): return true
            case let (x?, y?): return abs(x.timeIntervalSince(y)) < 1
            default: return false
            }
        }
        return a.phase == b.phase && a.detail == b.detail
            && sameMoment(a.dueAt, b.dueAt) && sameMoment(a.spanStartAt, b.spanStartAt)
    }

    // MARK: - 内容

    private func liveState(for item: OccurrenceItem,
                           phase: TaskActivityAttributes.Phase) -> TaskActivityAttributes.ContentState {
        let schedule = item.scheduleText(today: today)
        let list = snapshot.list(item.task.id3)?.displayName ?? ""
        let detail = list.isEmpty ? schedule : "\(schedule) · \(list)"
        // 正计时（没有结束时刻的待办）从「接入那一刻」起算，所以要沿用已有活动的 startedAt：
        // 每次都写 `Date()` 的话，系统 timer 文本会被重置回 0，`reconcileLiveActivities` 的
        // 「只有内容变了才推更新」也会永远成立、每同步一次就打一次 update。
        let attached = taskActivities[item.id]?.content.state.startedAt
        return TaskActivityAttributes.ContentState(phase: phase, startedAt: attached ?? Date(),
                                                   spanStartAt: spanStartMoment(item),
                                                   dueAt: dueMoment(item), detail: detail)
    }

    /// 专注卡片的内容：暂停时冻结剩余秒数（不走秒），运行中给结束时刻让系统自己倒数。
    private func focusState(_ session: PomodoroSession,
                            now: Date = Date()) -> FocusActivityAttributes.ContentState {
        let detail = session.link?.title ?? "未关联事项"
        if session.isPaused {
            return FocusActivityAttributes.ContentState(phase: .paused,
                                                        plannedSeconds: session.plannedSeconds,
                                                        pausedRemaining: session.remaining(at: now),
                                                        detail: detail)
        }
        return FocusActivityAttributes.ContentState(phase: .running,
                                                    plannedSeconds: session.plannedSeconds,
                                                    endAt: now.addingTimeInterval(session.remaining(at: now)),
                                                    detail: detail)
    }

    /// 这一次待办自己的时间段起点。全天待办、无日期待办返回 nil（跟 `dueMoment` 同一套判断）。
    /// 进度条要按「起点 → 结束」的真实跨度走，不能用接入时刻。
    private func spanStartMoment(_ item: OccurrenceItem) -> Date? {
        let occurrence = item.occurrence
        guard !item.task.undated,
              !(occurrence.validStartTime.hasPrefix("00:00") && occurrence.validEndTime.hasPrefix("23:59")),
              let day = occurrence.startDate, let clock = occurrence.startClock else { return nil }
        let components = DateComponents(year: day.year, month: day.month, day: day.day,
                                        hour: clock.hour, minute: clock.minute, second: 0)
        return Calendar.current.date(from: components)
    }

    /// 这一次待办的结束时刻。全天待办、无日期待办返回 nil（锁屏上改成正计时）。
    private func dueMoment(_ item: OccurrenceItem) -> Date? {
        let occurrence = item.occurrence
        guard !item.task.undated,
              !(occurrence.validStartTime.hasPrefix("00:00") && occurrence.validEndTime.hasPrefix("23:59")),
              let day = occurrence.endDate, let clock = occurrence.endClock else { return nil }
        let components = DateComponents(year: day.year, month: day.month, day: day.day,
                                        hour: clock.hour, minute: clock.minute, second: 0)
        return Calendar.current.date(from: components)
    }
}
