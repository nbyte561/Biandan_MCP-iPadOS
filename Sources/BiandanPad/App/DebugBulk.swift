import Foundation
import SwiftUI

#if DEBUG
/// 排查用：`BIANDAN_PAD_BULK=1400` 时按云端记录格式在本机库里生成一批任务与执行实例，
/// 让「整库重读」这类与数据量相关的耗时能量出来（示例数据只有 10 条，量不出问题）。
///
/// 生成走的是同步落库那条路（`store.apply`），不联网、不碰业务逻辑；
/// 已经生成过同样规模就跳过，所以重复启动不会一直翻倍。
@MainActor
enum DebugBulk {
    static var requestedCount: Int? {
        guard let raw = ProcessInfo.processInfo.environment["BIANDAN_PAD_BULK"] else { return nil }
        return Int(raw)
    }

    /// 主线程是否被卡住：带 `BIANDAN_PAD_STALL=1` 时每 10ms 打一次点，报告最长一次间隔。
    static var watchStalls: Bool {
        ProcessInfo.processInfo.environment["BIANDAN_PAD_STALL"] == "1"
    }

    static func seedIfNeeded(into model: AppModel, count: Int) async {
        let existing = model.snapshot.tasks.keys.filter { $0.hasPrefix("bulk-") }.count
        guard existing < count else { return }
        var tasks: [RawRecord] = []
        var occurrences: [RawRecord] = []
        var focus: [RawRecord] = []
        let today = LocalDate.today()
        for i in 0..<count {
            let id1 = "bulk-\(i)"
            let id2 = "\(id1)-1"
            let day = today.adding(days: (i % 60) - 30)
            let done = i % 5 == 0
            var attributes: JSONObject = [
                "id1": .string(id1),
                "taskTitle": .string("压测任务 \(i)：整理第 \(i % 12) 周的记录与评审意见"),
                "taskContent": .string("为了贴近真实内容长度，这里放一段两三行的说明文字。\n- 第一条\n- 第二条"),
                "id3": .string(["1", "2", "3"][i % 3]),
                "isCollectible": .int(i % 7 == 0 ? 1 : 0),
                "isImportant": .int(Int64(i % 2)),
                "isUrgency": .int(Int64(i % 3 == 0 ? 1 : 0)),
                "startTime": .string(day.iso),
                "endTime": .string(day.iso),
                "isLoop": .int(0),
                "haveNoTime": .int(0),
                "unitTimeNumber": .int(1),
                "validStartTime": .string("09:00:00"),
                "validEndTime": .string("10:00:00"),
                "loopSet": .int(0),
                "loopBaseNumber": .int(1),
                "loopUnit": .int(0),
                "loopDate": .string(""),
                "duration": .int(0),
                "isRemind": .int(Int64(i % 4 == 0 ? 1 : 0)),
                "remindDate": .string(day.iso),
                "remindTime": .string("08:50:00"),
                "isFinish": .int(done ? 1 : 0),
                "latitude": .double(-1),
                "longitude": .double(-1),
                "location": .string(""),
            ]
            attributes["isFinish"] = .int(done ? 1 : 0)
            tasks.append(RawRecord(kind: .task, cloudID: "bulk-task-\(i)", version: 1,
                                   createdTime: "2026-12-01 00:00:00", editedTime: "2026-12-01 00:00:00",
                                   attributes: attributes))
            occurrences.append(RawRecord(kind: .showTask, cloudID: "bulk-occ-\(id2)", version: 1,
                                         createdTime: "2026-12-01 00:00:00", editedTime: "2026-12-01 00:00:00",
                                         attributes: [
                                            "id2": .string(id2),
                                            "id1": .string(id1),
                                            "startTime": .string(day.iso),
                                            "endTime": .string(day.iso),
                                            "validStartTime": .string("09:00:00"),
                                            "validEndTime": .string("10:00:00"),
                                            "completedCount": .int(done ? 1 : 0),
                                            "isFinish": .int(done ? 1 : 0),
                                            "recentFinishedTime": .string(done ? "\(day.iso) 18:00:00" : ""),
                                         ]))
            if i % 5 == 0 {
                focus.append(RawRecord(kind: .tomato, cloudID: "bulk-focus-\(i)", version: 1,
                                       createdTime: "2026-12-01 00:00:00", editedTime: "2026-12-01 00:00:00",
                                       attributes: [
                                        "time": .string("\(1_760_000_000_000 + i * 60_000)"),
                                        "date": .string(day.iso),
                                        "goodCount": .int(Int64(i % 4)),
                                        "badCount": .int(Int64(i % 2)),
                                        "minutes": .double(25 + Double(i % 3) * 10),
                                        "log": .string("{\"title\":\"写代码\"}"),
                                       ]))
            }
        }
        let store = model.store
        do {
            try await Task.detached(priority: .userInitiated) {
                _ = try store.apply([.task: tasks, .showTask: occurrences, .tomato: focus])
            }.value
            print("[BULK] 写入 \(tasks.count) 条任务 / \(occurrences.count) 条实例")
            model.reloadSnapshot()
        } catch {
            print("[BULK] 写入失败：\(error)")
        }
    }
}

/// 主线程停顿探针：MainActor 上每 10ms 让出一次，统计最长一次没让出去的时间。
@MainActor
final class StallWatch {
    static var current: StallWatch?

    static func start(seconds: Double = 6) {
        let watch = StallWatch()
        current = watch
        Task { await watch.run(seconds: seconds) }
    }

    private func run(seconds: Double) async {
        let start = CFAbsoluteTimeGetCurrent()
        var last = start
        var worst: Double = 0
        var samples = 0
        while CFAbsoluteTimeGetCurrent() - start < seconds {
            try? await Task.sleep(for: .milliseconds(10))
            let now = CFAbsoluteTimeGetCurrent()
            let gap = now - last
            if gap > 0.1 {
                print(String(format: "[STALL] +%.0fms 处卡了 %.0fms", (last - start) * 1000, gap * 1000))
            }
            worst = max(worst, gap)
            samples += 1
            last = now
        }
        print(String(format: "[STALL] 最长停顿 %.0fms / 采样 %d 次", worst * 1000, samples))
    }
}
#endif
