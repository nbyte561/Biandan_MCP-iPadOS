import SwiftUI

// MARK: - 原生菜单（长按 / 右键）
//
// 0.3.4 用的是自绘面板 + `.onLongPressGesture` + `.popover`，结果两个触发方式都是死的：
//   * 长按和卡片的 `.draggable`（拖到侧栏 / 象限 / 日历）抢同一个手势，拖动赢了；
//   * 右键 / 触控板双指点按压根没有注册入口。
//
// 这一版交给系统：`.contextMenu` 的触发、命中、定位、关闭动画、滚动都不归我们管，
// 鼠标右键和长按同时生效。菜单内容也只用系统控件：`Section` 分组、`Button` + `Label` 带图标、
// 危险动作给 `role: .destructive`（红字由系统上）。
//
// 菜单只放「抬手就想做」的几件事。改期、象限、分类、收藏、重复规则、清零进度在详情页都有一份，
// 全铺进长按菜单会在 iPad mini 上顶出屏幕（垂直空间只有 700pt 出头），也让两个入口的职责重复。
// 需要在这里加项时先问一句：详情页是不是已经有了？

/// 待办卡片的长按 / 右键菜单。
struct OccurrenceMenu: View {
    let model: AppModel
    let item: OccurrenceItem

    var body: some View {
        if item.status == .pending {
            Section {
                focusItem
                liveActivityItem
            }
        }
        Section {
            statusItem
            Button {
                Platform.copy(item.task.taskTitle)
            } label: {
                Label("复制标题", systemImage: "doc.on.doc")
            }
        }
        Section {
            Button(role: .destructive) {
                afterMenuCloses { model.deleteRequest = item }
            } label: {
                Label("删除…", systemImage: "trash")
            }
        }
    }

    // MARK: 专注与实时活动

    /// 三种情况：没在计时、正在记这条（暂停 / 继续）、正在记别的（只提示，不给重复开）。
    @ViewBuilder
    private var focusItem: some View {
        let session = model.pomodoro
        if let session, session.link?.occurrenceID == item.id {
            let clock = PomodoroSession.clock(session.remaining(at: Date()))
            Button {
                if session.isPaused { model.resumePomodoro() } else { model.pausePomodoro() }
            } label: {
                Label(session.isPaused ? "继续专注 · \(clock)" : "暂停专注 · \(clock)", systemImage: "timer")
            }
        } else if let session {
            Button {} label: {
                Label("正在专注「\(session.title)」", systemImage: "timer")
            }
            .disabled(true)
        } else {
            Button {
                model.startPomodoro(minutes: model.pomodoroMinutes, item: item)
            } label: {
                Label("开始专注", systemImage: "timer")
            }
        }
    }

    @ViewBuilder
    private var liveActivityItem: some View {
        let on = model.isLiveActivity(item)
        let byFocus = model.isFocusLiveActivity(item)
        let allowed = model.liveActivitiesAllowed
        Button {
            if on {
                Task { await model.endLiveActivity(item) }
            } else {
                Task { await model.startLiveActivity(for: item) }
            }
        } label: {
            Label(on ? "结束实时活动"
                    : byFocus ? "已由专注卡片显示"
                    : "接入实时活动",
                  systemImage: "dot.radiowaves.left.and.right")
        }
        .disabled((!on && !allowed) || byFocus)
    }

    // MARK: 放弃 / 撤回

    /// 一行「撤销上一状态」：待完成是放弃，已完成是撤销完成，已放弃是恢复。
    /// 完成本身在卡片左侧的圆圈上点一下就够，不占菜单位置。
    @ViewBuilder
    private var statusItem: some View {
        switch item.status {
        case .pending:
            Button {
                Task { await model.abandon(item) }
            } label: {
                Label("放弃本次", systemImage: "slash.circle")
            }
        case .completed:
            Button {
                Task { await model.toggleCompletion(item) }
            } label: {
                Label("撤销完成", systemImage: "arrow.uturn.backward")
            }
        case .abandoned:
            Button {
                Task { await model.toggleCompletion(item) }
            } label: {
                Label("恢复本次", systemImage: "arrow.uturn.backward")
            }
        }
    }
}

/// 侧栏待办单行上的长按 / 右键菜单。
struct ListMenu: View {
    let model: AppModel
    let list: TodoList

    var body: some View {
        Button {
            afterMenuCloses {
                var preset = NewTaskPreset()
                preset.listID = list.id3
                preset.date = model.today
                model.newTaskPreset = preset
            }
        } label: {
            Label("在此新建任务", systemImage: "plus")
        }
        if !list.isDefault {
            Button {
                afterMenuCloses { model.listEditor = ListEditorRequest(list: list) }
            } label: {
                Label("编辑名称和颜色…", systemImage: "pencil")
            }
            Button(role: .destructive) {
                afterMenuCloses { model.listDeleteRequest = list }
            } label: {
                Label("删除分类…", systemImage: "trash")
            }
        }
    }
}

extension LocalDate {
    /// 下一个周一（今天是周一时取下周一）。
    static func nextMonday(after day: LocalDate) -> LocalDate {
        let weekday = Calendar(identifier: .gregorian).component(.weekday, from: day.date()) // 1 = 周日，2 = 周一
        let offset = (9 - weekday) % 7
        return day.adding(days: offset == 0 ? 7 : offset)
    }
}
