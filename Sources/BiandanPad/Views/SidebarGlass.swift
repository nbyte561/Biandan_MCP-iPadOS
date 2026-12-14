import SwiftUI
#if os(iOS)
import UIKit
#endif

// 侧栏的液态玻璃（iPadOS 26 起），横屏并排、竖屏浮层统一一套；旧系统保持主题原样。
//
// 为什么需要自己画：
// 竖屏（宽度 < 1024）用 `.prominentDetail`，系统把侧栏当浮层压在内容上；
// iPadOS 26 的设计语言里，侧栏（横竖屏都一样）应该是液态玻璃。
// 但 SwiftPM 这套构建用 `--triple arm64-apple-ios17.0` 链接（见 Tools/package_ipa.sh），
// 二进制的 `LC_BUILD_VERSION` 记的是 `sdk 17.0`，iPadOS 26 按「旧 SDK 链接」走兼容外观，
// 不会自动套新设计 —— 27.2 上实测就是一块不透明面板
// （docs/screenshots/34-sidebar-glass-before.png）。
// 把链接 SDK 报成 26 / 27 能自动拿到新外观，但那是全局改（顶栏、按钮、弹层一起换），
// 不在这次范围内。所以这里自己给侧栏补这一块玻璃：
//
// 1. 藏掉 List 自己的滚动底色（`.scrollContentBackground(.hidden)`）；
// 2. 用 `.glassEffect` 把**整列**铺成一层玻璃 —— 顶栏、列表、底栏都在这一层上，
//    玻璃通到窗口四边，不内缩、不切圆角、不投影（0.4.14 是内缩 10pt 的圆角板，
//    结果深色外框里嵌着板，看起来是两层）；
// 3. 清掉侧栏列自身的 UIKit 底色（`SidebarColumnClear`）—— 不清的话玻璃后面
//    还是那块不透明面板，内容透不出来，等于白玻璃。
//
// HIG 还建议「延伸边栏下方的内容」（`backgroundExtensionEffect()` 或让内容横向滚动）。
// 试过把详情挂 `.backgroundExtensionEffect()`：它会把内容镜像到所有安全区外，
// 连顶栏那圈一起复制，结果右边顶栏下多出一条模糊的标题 / 分段按钮重影
// （这是个自带标题栏的 App，不是照片流）。所以这里不用那个效果 ——
// 竖屏浮层时玻璃本来就压在真实内容上，够了；并排时没有内容可透是分栏布局本身决定的。
//
// 横竖屏都上玻璃（0.4.14 起）：一开始只给竖屏，结果同一个 App 转个方向侧栏就换一套皮，
// 看起来像两个版本。并排时玻璃后面只有窗口底色（`NavigationSplitView` 的列布局不会让内容
// 压到侧栏下面），那里玻璃是一层「有厚度、有高光、但不透内容」的材质 —— 和系统
// 分栏侧栏的观感一致；要真让内容从侧栏底下穿过得换自绘容器，不在这次范围。

enum SidebarGlass {

    /// 玻璃的着色。系统默认的 `.regular` 玻璃是中性色，这里掺一层极淡的主题面板色，
    /// 让侧栏和 App 的暖色底对得上（不掺时偏冷，和米色内容放一起像贴了块灰玻璃）。
    /// 0.16 已经很淡：再浓就会盖掉后面镜像上来的内容，玻璃退化成一层面板。
    static let tint = Theme.panel.opacity(0.16)

    /// 是否给侧栏上玻璃：iOS 26 起，横竖屏都上。旧系统返回 false，走原样式。
    ///
    /// 调试：`BIANDAN_PAD_SIDEBAR_GLASS=0` 强制退回纯色面板对照。
    static func enabled() -> Bool {
        #if compiler(>=6.2)
        if ProcessInfo.processInfo.environment["BIANDAN_PAD_SIDEBAR_GLASS"] == "0" { return false }
        if #available(iOS 26.0, *) { return true }
        #endif
        return false
    }
}

/// 把整个侧栏列铺成一层液态玻璃。
struct SidebarGlassChrome: ViewModifier {
    /// 由 `SidebarGlass.enabled()` 算好传进来，26 以下恒为 false。
    let enabled: Bool

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if enabled, #available(iOS 26.0, *) {
            content
                // 玻璃自己就是底色，列表不能再铺一层不透明的 systemBackground。
                .scrollContentBackground(.hidden)
                // 整列一块玻璃：不内缩、不切圆角、不投影 —— 顶栏、列表、底栏都在同一层上，
                // 玻璃一直铺到窗口四边（`ignoresSafeArea` 让它盖住顶栏和底部安全区），
                // 只剩窗口自己那圈圆角。这样才没有「深色外框里嵌一块板」的分层。
                .background {
                    Rectangle()
                        .fill(.clear)
                        .glassEffect(.regular.tint(SidebarGlass.tint), in: .rect)
                        .ignoresSafeArea()
                }
                // 列底色交给玻璃，UIKit 那层不透明底必须清掉（见 SidebarColumnClear）。
                .background(SidebarColumnClear())
                .environment(\.sidebarGlassEnabled, true)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

// MARK: - 环境值

private struct SidebarGlassEnabledKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// 侧栏当前是不是玻璃底盘：底栏、分隔线之类的附属件据此换样式。
    var sidebarGlassEnabled: Bool {
        get { self[SidebarGlassEnabledKey.self] }
        set { self[SidebarGlassEnabledKey.self] = newValue }
    }
}

#if os(iOS)
/// 清掉侧栏所在 UIKit 容器的底色。
///
/// 侧栏列是 `UISplitViewController` 的 primary column，它的 `view.backgroundColor`
/// 是系统给的不透明面板色，SwiftUI 层改不到。这里从 List 的宿主视图往上找：
/// 把沿路祖先里「有实色背景」的那些清成 `.clear`，玻璃才能透出底下的内容。
/// 只清背景色，不动布局、不碰其它属性。
///
/// 转回横屏时这个修饰器会被移除（横屏不上玻璃），`dismantleUIView` 负责把
/// 原底色装回去 —— 否则横屏的并排侧栏会跟着变透明。
private struct SidebarColumnClear: UIViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let probe = Probe()
        probe.onAttach = { [weak coordinator = context.coordinator] view in
            coordinator?.clear(from: view)
        }
        return probe
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.clear(from: uiView)
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: Coordinator) {
        coordinator.restore()
    }

    final class Coordinator {
        private var originals: [(view: UIView, color: UIColor?)] = []
        private var recorded: Set<ObjectIdentifier> = []

        func clear(from probe: UIView) {
            var current = probe.superview
            var depth = 0
            while let view = current, !(view is UIWindow), depth < 12 {
                let id = ObjectIdentifier(view)
                if recorded.insert(id).inserted {
                    originals.append((view, view.backgroundColor))
                }
                // 系统有时会在布局时把列底色写回来，这里补一次。
                if view.backgroundColor != .clear { view.backgroundColor = .clear }
                current = view.superview
                depth += 1
            }
        }

        func restore() {
            for item in originals { item.view.backgroundColor = item.color }
            originals.removeAll()
            recorded.removeAll()
        }
    }

    final class Probe: UIView {
        var onAttach: ((UIView) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }
            onAttach?(self)
        }

        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
    }
}
#endif
