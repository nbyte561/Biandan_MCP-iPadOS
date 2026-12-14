import SwiftUI

// MARK: - 主题面板组件
//
// 卡片 / 分类 / 象限的长按菜单已经改用系统的 `.contextMenu`（见 Views/CardMenus.swift）：
// 触发、定位、关闭都交给 UIKit，长按和右键才能同时生效。
// 这里只剩**面板**组件 —— 账户菜单、批量操作栏、卡片右下角的快捷操作这些「点按钮弹一块内容」
// 的地方仍然用它们，配色与分组沿用 DESIGN.md 的规范。

/// 长按面板可用的高度：由触发它的卡片在窗口里的位置算出来，面板据此封顶（超出就滚动）。
private struct MenuMaxHeightKey: EnvironmentKey {
    static let defaultValue: CGFloat = 520
}

extension EnvironmentValues {
    var menuMaxHeight: CGFloat {
        get { self[MenuMaxHeightKey.self] }
        set { self[MenuMaxHeightKey.self] = newValue }
    }
}

/// 等弹出面板收起后再执行（例如打开弹窗），避免和 popover 的关闭动画冲突。
func afterMenuCloses(_ body: @escaping @MainActor () -> Void) {
    Task { @MainActor in
        try? await Task.sleep(for: .milliseconds(180))
        body()
    }
}

// MARK: - 面板组件

/// 弹出面板外框：可选的标题（左侧色条）+ 分组卡片。
///
/// 高度跟内容走，但封顶在窗口内：菜单里放得下就原样铺开，放不下（卡片在窗口下半屏时）
/// 就滚动 —— 否则最底下那排图标按钮（删除）会被窗口边裁掉，根本点不到。
struct ThemedMenuPanel<Content: View>: View {
    let title: String?
    let subtitle: String?
    let tint: Color
    let content: Content
    @Environment(\.menuMaxHeight) private var menuMaxHeight

    init(title: String? = nil, subtitle: String? = nil, tint: Color = Theme.accent,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.tint = tint
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(tint)
                        .frame(width: 4, height: subtitle == nil ? 16 : 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                            .font(.system(size: 13.5, weight: .heavy))
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                        if let subtitle {
                            Text(subtitle)
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.subtext)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 2)
                .padding(.bottom, 2)
            }
            MenuScrollBody(maxHeight: max(240, min(menuMaxHeight, PadWindow.height - 120))) {
                VStack(alignment: .leading, spacing: 8) { content }
            }
        }
        .padding(10)
        .frame(width: 270)
        .popoverBackground(Theme.panel)
    }
}

/// 菜单内容区：矮的时候按内容高度，超过上限就自己滚。
private struct MenuScrollBody<Content: View>: View {
    let maxHeight: CGFloat
    let content: Content
    @State private var contentHeight: CGFloat = 0

    init(maxHeight: CGFloat, @ViewBuilder content: () -> Content) {
        self.maxHeight = maxHeight
        self.content = content()
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            content.background {
                GeometryReader { proxy in
                    Color.clear.preference(key: MenuContentHeightKey.self, value: proxy.size.height)
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        // 先按 0 量一次内容高度，量到之后再决定要不要封顶（0 时不设高度，避免先闪一帧空白）。
        .frame(height: contentHeight > 0 ? min(contentHeight, maxHeight) : nil)
        .onPreferenceChange(MenuContentHeightKey.self) { contentHeight = $0 }
        // 装不下时底部淡出，提示下面还有（否则用户以为菜单就这些）。
        .mask {
            if contentHeight > maxHeight {
                LinearGradient(stops: [.init(color: .black, location: 0),
                                       .init(color: .black, location: 0.9),
                                       .init(color: .clear, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            } else {
                Rectangle()
            }
        }

    }
}

private struct MenuContentHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// 一组菜单行，放在白色卡片里。
struct ThemedMenuGroup<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) { content }.themedCard()
    }
}

struct ThemedMenuSeparator: View {
    var body: some View {
        Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, 46)
    }
}

struct ThemedMenuCaption: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Theme.subtext)
            .padding(.leading, 2)
            .padding(.top, 2)
    }
}

/// 带颜色圆点的选择行（待办单）。
struct ThemedMenuListRow: View {
    let color: Color
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Circle().fill(color).frame(width: 10, height: 10).frame(width: 26)
                Text(title)
                    .font(.system(size: 13, weight: selected ? .bold : .medium))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                Spacer(minLength: 6)
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.accent)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(selected ? Theme.accent.opacity(0.14) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // 只屏蔽点击，不用 .disabled（会把选中项调淡）。
        .allowsHitTesting(!selected)
    }
}

/// 2×2 象限色块（菜单里的「移到象限」）。当前象限打勾、不可点。
struct QuadrantMiniGrid: View {
    let current: Quadrant?
    let onPick: (Quadrant) -> Void

    var body: some View {
        Grid(horizontalSpacing: 6, verticalSpacing: 6) {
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
        let on = quadrant == current
        return Button {
            onPick(quadrant)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(quadrant.tint)
                Text(quadrant.title)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(quadrant.titleColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(quadrant.fill))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(quadrant.tint.opacity(on ? 1 : 0.4), lineWidth: on ? 2 : 1))
            .shadow(color: quadrant.tint.opacity(on ? 0.25 : 0), radius: 3, y: 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!on)
    }
}

// MARK: - 快捷操作条 / 批量操作栏里的小控件

/// 小号胶囊按钮（菜单里的快捷改期）。
struct ThemedMenuChip: View {
    let title: String
    var tint: Color = Theme.accent
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint == Theme.subtext ? Theme.subtext : Theme.text)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 4)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.line))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 面板底部的一排图标按钮（图标 + 小字），用来把次要操作压成一行。
struct ThemedMenuIconButton: View {
    let icon: String
    let title: String
    var tint: Color = Theme.accent
    var destructive = false
    let action: () -> Void

    var body: some View {
        let labelColor: Color = destructive ? Theme.overdue : Theme.subtext
        return Button(action: action) {
            VStack(spacing: 3) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7).fill(tint.opacity(0.15))
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(tint)
                }
                .frame(width: 28, height: 26)
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(labelColor)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
