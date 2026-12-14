import SwiftUI

// MARK: - 主题规范（所有页面必须遵守）
//
// 便单 for macOS 的所有窗口、弹窗、设置页都沿用四象限主界面的风格，不要另起一套：
// - 背景 Theme.background（暖米色），面板 Theme.panel，卡片 Theme.card + Theme.line 描边，圆角 10（大块 14）。
// - 强调色只用 Theme.accent（黄）；和四象限相关的颜色只用 Quadrant.tint / fill / titleColor。
// - 页面标题用 heavy 粗体；分区标题 11pt、Theme.subtext；云端字段名用 FieldTag。
// - 不要用 .formStyle(.grouped)、系统蓝色强调、默认灰色背景或 .borderedProminent 按钮。
// 新页面直接组合本文件的组件：ThemedSheet / InspectorSection / ThemedRow / ThemedSwitch /
// ThemedSegmented / ThemedChoiceList / QuadrantPicker / ThemedErrorText / .themedField() /
// ThemedDateField / ThemedTimeField / ThemedListPicker（见 ThemedPickers.swift） /
// ThemedMenuRow / .themedCard()（点击弹出的菜单面板） /
// ThemedMenuPanel / ThemedMenuGroup（面板骨架，见 Pad/PadContextMenu.swift；
// 卡片的长按 / 右键菜单用系统的 .contextMenu，见 Views/CardMenus.swift） /
// .buttonStyle(.themedPrimary | .themed | .themedDestructive)。

struct ThemeTag: Equatable {
    var text: String
    var color: Color
}

// MARK: - 弹窗外框

/// 弹层上的一个动作按钮（导航栏左右两侧）。
struct SheetAction: Identifiable {
    enum Role {
        /// 左上角的「取消」，同时接管键盘 Esc。
        case cancel
        /// 右上角的主操作（创建 / 保存 / 使用这个地点），同时接管键盘回车。
        case primary
        /// 右上角的破坏性操作（删除 / 退出登录），红字。
        case destructive
    }

    let id = UUID()
    let title: String
    var role: Role = .primary
    var disabled = false
    let action: () -> Void

    init(_ title: String, role: Role = .primary, disabled: Bool = false,
         action: @escaping () -> Void) {
        self.title = title
        self.role = role
        self.disabled = disabled
        self.action = action
    }
}

/// 标准弹窗：Apple 表单弹层的骨架 —— 顶部导航栏（左「取消」/ 中间标题 / 右主操作）+
/// 可滚动内容。不再有底部按钮栏，也不再给标题垫一整块象限色：
/// iPad 上系统自己的表单弹层（新建提醒、新建日程）就是这个结构。
struct ThemedSheet<Content: View>: View {
    let title: String
    let subtitle: String?
    let tag: ThemeTag?
    let leading: [SheetAction]
    let trailing: [SheetAction]
    /// 主操作正在提交：导航栏右侧换成转圈（Apple 的做法），按钮仍留在原位。
    let busy: Bool
    let content: Content

    init(_ title: String, subtitle: String? = nil, tag: ThemeTag? = nil,
         leading: [SheetAction] = [], trailing: [SheetAction] = [], busy: Bool = false,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.tag = tag
        self.leading = leading
        self.trailing = trailing
        self.busy = busy
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            Rectangle().fill(Theme.line).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    content
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
                // 系统给 form sheet 的宽度（11 寸上 900 多）比表单需要的宽，
                // 内容列收窄居中一层，导航栏仍然是通栏。
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
        .tint(Theme.accent)
        // iOS 26 起系统弹层自带玻璃底，但内容不满高时会露出一圈系统灰（深色下近黑），
        // 和暖色主题割裂，所以这里直接铺主题底色。
        .presentationBackground(Theme.background)
    }

    private var header: some View {
        VStack(spacing: 2) {
            ZStack {
                // 标题始终在整张弹层的正中间（左右按钮宽度不影响它）。
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(title)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    if let tag {
                        Text(tag.text)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Theme.onAccent)
                            .lineLimit(1)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(tag.color))
                    }
                }
                .padding(.horizontal, 118)
                .frame(maxWidth: .infinity)
                .animation(.easeInOut(duration: 0.2), value: tag)

                HStack(spacing: 4) {
                    ForEach(leading) { SheetActionButton(action: $0) }
                    Spacer(minLength: 0)
                    if busy {
                        ProgressView().controlSize(.small).padding(.trailing, 6)
                    }
                    ForEach(trailing) { SheetActionButton(action: $0) }
                }
                .padding(.horizontal, 6)
                .frame(maxWidth: 600)
            }
            .frame(height: 44)

            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.subtext)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 6)
            }
        }
        .background(Theme.panel)
    }
}

/// 导航栏按钮：纯文字、44pt 触控高度、按住时淡下去（Apple 的分段/纯文字按钮手感）。
private struct SheetActionButton: View {
    let action: SheetAction

    var body: some View {
        Button { action.action() } label: {
            Text(action.title)
                .font(.system(size: 17, weight: action.role == .cancel ? .regular : .semibold))
                .foregroundStyle(action.disabled ? Theme.muted : tint)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(SheetActionButtonStyle())
        .disabled(action.disabled)
        .keyboardShortcut(action.role == .cancel ? .cancelAction : .defaultAction)
        .accessibilityLabel(action.title)
    }

    private var tint: Color {
        switch action.role {
        case .cancel: return Theme.label
        case .primary: return Theme.accentText
        case .destructive: return Theme.overdue
        }
    }
}

private struct SheetActionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.4 : 1)
    }
}



// MARK: - 表单行与控件

/// 卡片里的一行：左侧标签（可带云端字段名），右侧控件。放在 InspectorSection 里使用。
struct ThemedRow<Content: View>: View {
    @Environment(AppModel.self) private var model
    let label: String
    let field: String?
    let content: Content

    init(_ label: String, field: String? = nil, @ViewBuilder content: () -> Content) {
        self.label = label
        self.field = field
        self.content = content()
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
                .foregroundStyle(Theme.label)
                .fixedSize()
            if let field, model.showFieldNames {
                FieldTag(field)
            }
            Spacer(minLength: 6)
            content
        }
        .font(.system(size: 12.5))
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(minHeight: 32)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
    }
}

struct ThemedSwitch: View {
    @Binding var isOn: Bool

    var body: some View {
        Toggle("", isOn: $isOn)
            .toggleStyle(.switch)
            .labelsHidden()
            .controlSize(.mini)
            .tint(Theme.accent)
    }
}

struct ThemeOption<Value: Hashable>: Identifiable {
    let value: Value
    let title: String
    var id: Value { value }
}

/// 与内容区标题栏「列表 / 四象限 / 日历」一致的分段选择。
struct ThemedSegmented<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [ThemeOption<Value>]
    /// 内容区标题栏上的分段按钮在 macOS 26 起用液态玻璃底；表单里的保持原样。
    var glass = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                let on = option.value == selection
                Button {
                    selection = option.value
                } label: {
                    Text(option.title)
                        .font(.system(size: 12, weight: on ? .semibold : .regular))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(on ? Theme.text : Theme.subtext)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(on ? Theme.thumb : Color.clear)
                                .shadow(color: .black.opacity(on ? 0.1 : 0), radius: 1, y: 1)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .floatingSurface(RoundedRectangle(cornerRadius: 8), fill: Theme.trough, border: .clear,
                         shadowRadius: 0, glass: glass)
    }
}

/// 内容区标题栏上的分段选择（列表 / 四象限 / 日历、四象限时间范围）。
///
/// iPadOS 26 起直接用系统 `Picker(.segmented)`：选中块就是系统的液态玻璃镜片，
/// 按住会长出玻璃、可以在几段之间拖着换选中（UISegmentedControl 自带的手感），
/// 不需要自己写拖拽手势，也不用模拟玻璃。旧系统仍用自绘的主题分段控件。
struct HeaderSegmented<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [ThemeOption<Value>]
    /// 旧系统分支是否铺液态玻璃底（与替换前保持一致）。
    var glass = false

    var body: some View {
        #if os(iOS)
        if #available(iOS 26.0, *) {
            Picker(selection: $selection) {
                ForEach(options) { option in
                    Text(option.title).tag(option.value)
                }
            } label: {
                EmptyView()
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        } else {
            legacy
        }
        #else
        legacy
        #endif
    }

    private var legacy: some View {
        ThemedSegmented(selection: $selection, options: options, glass: glass)
    }
}

/// 单选列表（替代系统 radioGroup），每项一行，带圆圈勾选。
struct ThemedChoiceList<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [ThemeOption<Value>]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(options) { option in
                let on = option.value == selection
                Button {
                    selection = option.value
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: on ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(on ? Theme.accent : Theme.muted)
                        Text(option.title)
                            .font(.system(size: 12.5, weight: on ? .semibold : .regular))
                            .foregroundStyle(Theme.text)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .overlay(alignment: .top) {
                    Rectangle().fill(Theme.hairline).frame(height: 1)
                }
            }
        }
    }
}

/// 2×2 四象限选择，颜色与主界面四个象限一致。
struct QuadrantPicker: View {
    @Binding var selection: Quadrant

    var body: some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow {
                chip(.importantUrgent)
                chip(.importantNotUrgent)
            }
            GridRow {
                chip(.notImportantUrgent)
                chip(.neither)
            }
        }
    }

    private func chip(_ quadrant: Quadrant) -> some View {
        let on = selection == quadrant
        return Button {
            selection = quadrant
        } label: {
            HStack(spacing: 6) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(quadrant.tint)
                Text(quadrant.title)
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(quadrant.titleColor)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(quadrant.fill))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(quadrant.tint.opacity(on ? 1 : 0.45), lineWidth: on ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct ThemedErrorText: View {
    let message: String?

    var body: some View {
        if let message {
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(Theme.overdue)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension View {
    /// 主题输入框：白色卡片底、细描边、圆角 8。
    func themedField() -> some View {
        self.textFieldStyle(.plain)
            .font(.system(size: 13))
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.thumb))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.line))
    }
}

// MARK: - 按钮

struct ThemedButtonStyle: ButtonStyle {
    enum Kind {
        case primary, secondary, destructive
    }

    var kind: Kind = .secondary

    func makeBody(configuration: Configuration) -> some View {
        ThemedButtonBody(configuration: configuration, kind: kind)
    }
}

private struct ThemedButtonBody: View {
    @Environment(\.isEnabled) private var isEnabled
    let configuration: ButtonStyleConfiguration
    let kind: ThemedButtonStyle.Kind

    var body: some View {
        configuration.label
            .font(.system(size: 13, weight: kind == .secondary ? .regular : .semibold))
            .foregroundStyle(kind == .secondary ? Theme.text : Theme.onAccent)
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(kind == .secondary ? Theme.line : Color.clear))
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
            .contentShape(RoundedRectangle(cornerRadius: 8))
    }

    private var fill: Color {
        switch kind {
        case .primary: return Theme.accent
        case .secondary: return Theme.card
        case .destructive: return Theme.overdue
        }
    }
}

extension ButtonStyle where Self == ThemedButtonStyle {
    static var themedPrimary: ThemedButtonStyle { ThemedButtonStyle(kind: .primary) }
    static var themed: ThemedButtonStyle { ThemedButtonStyle(kind: .secondary) }
    static var themedDestructive: ThemedButtonStyle { ThemedButtonStyle(kind: .destructive) }
}

// MARK: - 系统表格

extension View {
    /// 系统 Table 在 iPadOS 上用的是系统灰 / 纯黑底，和暖色主题不搭；
    /// 收起系统背景，改成和卡片一致的一层。浅色、深色都适用。
    func themedTable() -> some View {
        self.scrollContentBackground(.hidden)
            .background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line))
    }
}

// MARK: - 卡片与弹出面板菜单行

extension View {
    /// 白色卡片底 + 细描边，圆角 10。
    func themedCard(cornerRadius: CGFloat = 10) -> some View {
        self.background(RoundedRectangle(cornerRadius: cornerRadius).fill(Theme.card))
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius).stroke(Theme.line))
    }
}

/// 弹出面板里的一行操作：彩色图标块 + 标题 / 说明 + 快捷键，悬停高亮。替代系统 Menu 的菜单项。
struct ThemedMenuRow: View {
    let icon: String
    let title: String
    var detail: String? = nil
    var tint: Color = Theme.accent
    var shortcut: String? = nil
    var destructive = false
    var busy = false
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7).fill(tint.opacity(0.15))
                    if busy {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: icon)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(tint)
                    }
                }
                .frame(width: 26, height: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(destructive ? Theme.overdue : Theme.text)
                    if let detail {
                        Text(detail)
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.subtext)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 6)
                if let shortcut {
                    Text(shortcut)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Theme.chipText)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(RoundedRectangle(cornerRadius: 4).fill(Theme.chipFill))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(hovering && isEnabled
                        ? (destructive ? Theme.overdue.opacity(0.08) : Theme.accent.opacity(0.12))
                        : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .opacity(isEnabled || busy ? 1 : 0.45)
    }
}
