import SwiftUI

// MARK: - 待办单新建 / 编辑（遵循 ThemeKit 主题规范）

struct ListEditorRequest: Identifiable {
    let id = UUID()
    /// nil 表示新建。
    var list: TodoList?
}

struct ListEditorSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let request: ListEditorRequest

    @State private var name: String
    @State private var colorIndex: Int
    @State private var saving = false

    init(request: ListEditorRequest) {
        self.request = request
        _name = State(initialValue: request.list?.favoritesName ?? "")
        _colorIndex = State(initialValue: request.list?.color.colorIndex ?? 1)
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        let swatchColor = ListColor(sortIndex: 0, colorIndex: colorIndex).color
        ThemedSheet(request.list == nil ? "新建分类" : "编辑分类",
                    subtitle: "分类会同步到你的便单账号",
                    tag: ThemeTag(text: trimmed.isEmpty ? "未命名" : trimmed, color: swatchColor),
                    leading: [SheetAction("取消", role: .cancel) { dismiss() }],
                    trailing: [SheetAction(request.list == nil ? "创建" : "保存", role: .primary,
                                           disabled: saving || trimmed.isEmpty) { save() }],
                    busy: saving) {
            InspectorSection("名称") {
                TextField("", text: $name, prompt: Text("例如：工作"))
                    .themedField()
                    .padding(10)
            }

            InspectorSection("颜色") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        swatch(0)
                        Text("默认色").font(.system(size: 11.5)).foregroundStyle(Theme.subtext)
                        Spacer()
                        FieldTag("favoritesColor % 100")
                    }
                    ForEach(0..<3, id: \.self) { group in
                        HStack(spacing: 8) {
                            Text(ListColor.groupNames[group])
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.subtext)
                                .frame(width: 40, alignment: .leading)
                            ForEach(1...8, id: \.self) { hue in
                                swatch(group * 8 + hue)
                            }
                        }
                    }
                }
                .padding(12)
            }

            ThemedErrorText(message: model.operationError)
        }
        .onAppear { model.operationError = nil }
    }

    private func swatch(_ index: Int) -> some View {
        Button {
            colorIndex = index
        } label: {
            Circle()
                .fill(ListColor(sortIndex: 0, colorIndex: index).color)
                .frame(width: 22, height: 22)
                .overlay(Circle().stroke(Theme.text, lineWidth: colorIndex == index ? 2 : 0).padding(-3))
        }
        .buttonStyle(.plain)
        .help(index == 0 ? "默认色" : "\(ListColor.groupNames[(index - 1) / 8])\(ListColor.hueNames[(index - 1) % 8])（\(index)）")
    }

    private func save() {
        let newName = trimmed
        let color = colorIndex
        saving = true
        Task {
            let ok: Bool
            if let list = request.list {
                ok = await model.updateList(list.id3,
                                            name: newName != list.favoritesName ? newName : nil,
                                            colorIndex: color != list.color.colorIndex ? color : nil)
            } else {
                ok = await model.createList(name: newName, colorIndex: color) != nil
            }
            saving = false
            if ok { dismiss() }
        }
    }
}

// MARK: - 待办单删除

struct ListDeleteSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let list: TodoList
    @State private var working = false
    /// 分类里还有任务时：关掉是移回「未分类」，打开是连同任务一起删除。
    @State private var deleteTasks = false

    var body: some View {
        let count = model.snapshot.tasks.values.filter { $0.id3 == list.id3 }.count
        ThemedSheet("删除分类", subtitle: list.displayName,
                    tag: ThemeTag(text: "无法撤销", color: Theme.overdue),
                    leading: [SheetAction("取消", role: .cancel) { dismiss() }],
                    trailing: [SheetAction("删除", role: .destructive, disabled: working) {
                        run(deleteTasks: count > 0 && deleteTasks)
                    }],
                    busy: working) {
            InspectorSection("影响范围") {
                HStack(spacing: 8) {
                    Circle().fill(list.swatch).frame(width: 10, height: 10)
                    Text(verbatim: count == 0 ? "这个分类里没有任务。" : "其中有 \(count) 个任务。")
                    Spacer(minLength: 0)
                }
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.label)
                .padding(10)
            }
            if count > 0 {
                // 两条路只留一条，用一开关代替原来底部并排的两个删除按钮（Apple 的
                // 破坏性操作只在导航栏留一个红字按钮，选项放进表单里）。
                InspectorSection("任务怎么处理") {
                    ThemedRow("连同任务一起删除") { ThemedSwitch(isOn: $deleteTasks) }
                }
                Text(deleteTasks
                     ? "分类里的 \(count) 个任务会一起删除，无法撤销。"
                     : "分类里的 \(count) 个任务会移回「未分类」，不会丢失。")
                    .font(.system(size: 12))
                    .foregroundStyle(deleteTasks ? Theme.overdue : Theme.subtext)
            }
            Text("删除会同步到云端和其他设备。")
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.overdue)
            ThemedErrorText(message: model.operationError)
        }
        .onAppear { model.operationError = nil }
    }

    private func run(deleteTasks: Bool) {
        working = true
        let id = list.id3
        Task {
            let ok = await model.deleteList(id, deleteTasks: deleteTasks)
            working = false
            if ok { dismiss() }
        }
    }
}
