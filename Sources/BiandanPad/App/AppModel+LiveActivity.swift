import ActivityKit
import BiandanLive
import Foundation

// 待办的实时活动：把一条待办挂到锁定屏幕上。
//
// 规则（Apple HIG）：只在用户主动点的时候开始；一条待办一张，换待办先收掉旧的；
// 事情结束后立刻收掉，不留在锁屏上继续数数。

extension AppModel {
    /// 这条待办是不是正挂在锁屏上。
    func isLiveActivity(_ item: OccurrenceItem) -> Bool {
        liveActivity?.attributes.occurrenceID == item.id
    }

    /// 系统「设置 › 便单 › 实时活动」总开关。
    var liveActivitiesAllowed: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    /// 接入实时活动。已经挂着这一条就什么都不做，挂着别的先收掉。
    func startLiveActivity(for item: OccurrenceItem) async {
        guard liveActivitiesAllowed else {
            operationError = "实时活动没打开：到「设置 › 便单」里允许实时活动后再试。"
            return
        }
        if let current = liveActivity {
            if current.attributes.occurrenceID == item.id { return }
            await current.end(nil, dismissalPolicy: .immediate)
            liveActivity = nil
        }
        // 重装 / 上次退出后，系统里可能还留着上一版的实时活动，App 手里的句柄已经没了。
        // 先收掉这些孤儿，否则锁屏上会同时挂两条，或者显示的还是旧内容。
        for stale in Activity<TaskActivityAttributes>.activities where stale.attributes.occurrenceID != item.id {
            await stale.end(nil, dismissalPolicy: .immediate)
        }
        let attributes = TaskActivityAttributes(occurrenceID: item.id,
                                                title: item.task.taskTitle,
                                                listName: snapshot.list(item.task.id3)?.displayName ?? "",
                                                quadrant: item.task.quadrant.rawValue)
        let content = ActivityContent(state: liveState(for: item, phase: .running),
                                      staleDate: dueMoment(item)?.addingTimeInterval(1800))
        do {
            liveActivity = try Activity.request(attributes: attributes, content: content, pushType: nil)
        } catch {
            operationError = "接入实时活动失败：\(error.localizedDescription)"
        }
    }

    /// 收起实时活动。`phase` 为完成 / 放弃时先把状态换过去，停 3 秒再撤（HIG：让用户看到结果）。
    func endLiveActivity(phase: TaskActivityAttributes.Phase? = nil) async {
        guard let activity = liveActivity else { return }
        liveActivity = nil
        guard let phase else {
            await activity.end(nil, dismissalPolicy: .immediate)
            return
        }
        var finished = activity.content.state
        finished.phase = phase
        await activity.update(ActivityContent(state: finished, staleDate: nil))
        await activity.end(nil, dismissalPolicy: .after(Date().addingTimeInterval(3)))
    }

    /// 数据刷新后同步实时活动：待办不再「待完成」就收掉，改了时刻就更新倒计时。
    /// 由 `apply(loaded:)` 每次贴快照后调用，代价只有一次字典查询。
    func reconcileLiveActivity() {
        guard let activity = liveActivity else { return }
        let id = activity.attributes.occurrenceID
        guard let item = snapshot.item(occurrenceID: id) else {
            Task { await endLiveActivity() }
            return
        }
        switch item.status {
        case .pending:
            let fresh = liveState(for: item, phase: .running)
            // 只有内容真的变了才推更新，避免每次同步都打一次 update。
            guard fresh != activity.content.state else { return }
            Task { await activity.update(ActivityContent(state: fresh, staleDate: fresh.dueAt?.addingTimeInterval(1800))) }
        case .completed:
            Task { await endLiveActivity(phase: .completed) }
        case .abandoned:
            Task { await endLiveActivity(phase: .abandoned) }
        }
    }

    // MARK: - 内容

    private func liveState(for item: OccurrenceItem,
                           phase: TaskActivityAttributes.Phase) -> TaskActivityAttributes.ContentState {
        let schedule = item.scheduleText(today: today)
        let list = snapshot.list(item.task.id3)?.displayName ?? ""
        let detail = list.isEmpty ? schedule : "\(schedule) · \(list)"
        return TaskActivityAttributes.ContentState(phase: phase, startedAt: Date(),
                                                   dueAt: dueMoment(item), detail: detail)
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
