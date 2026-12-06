import SwiftUI
import UIKit

/// 让整扇窗口对键盘「免疫」：键盘弹出只盖在上面，App 的布局一个像素都不变。
///
/// 为什么不能只靠 `.ignoresSafeArea(.keyboard)`：那是 **SwiftUI 排版层**的开关，
/// 只对 SwiftUI 自己排版的子树生效。界面里一旦夹了 UIKit 撑起来的容器——
/// `NavigationSplitView` 底下的 `UISplitViewController`、sheet 的 presentation controller——
/// 它们仍然会按「带键盘的安全区」自己收窄。于是侧栏被压短、四象限的两行挤成一团、
/// 卡片互相重叠，看起来就像整个 App 被键盘顶起来了。
///
/// `UIHostingController.safeAreaRegions` 是 UIKit 层的官方开关（iOS 16.4+）：
/// 默认 `.all`，宿主视图会把容器安全区和键盘安全区一起喂给内容；
/// 设成 `.container` 之后，这扇窗口不再把键盘算进安全区，整棵树（含 UIKit 容器）都不会重排。
/// 键盘仍然是独立窗口，照旧盖在最上面——这正是「完全悬浮」想要的效果。
///
/// 只作用于主窗口的控制器树（含 `NavigationSplitView` 各栏的宿主）。
/// 详情 sheet 属于 `presentedViewController`，不在遍历范围里：它自己的避让要保留，
/// 不然在 sheet 里打字时输入框会被键盘盖住。
enum KeyboardImmunity {
    /// 遍历窗口里所有宿主控制器：把键盘从它们的安全区里摘掉。
    ///
    /// 只设根宿主不够 —— `NavigationSplitView` 的每一栏都是**独立**的宿主控制器，
    /// 它们各自按键盘算出来的安全区缩自己的内容（实测量过：键盘弹出后详情栏从 713pt 掉到 316pt）。
    /// 所以这里从上往下走整棵树；`presentedViewController` 那一支**不碰**，
    /// 详情 sheet 是另一套模态，它自己的键盘避让要保留。
    static func install() {
        #if DEBUG
        if ProcessInfo.processInfo.environment["BIANDAN_PAD_KB_SHIELD"] == "0" { return }
        #endif
        guard let window = keyWindow else { return }
        for host in hosts(in: window) where host.safeAreaRegions != .container {
            host.safeAreaRegions = .container
        }
    }

    private static var keyWindow: UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap(\.windows)
        return windows.first(where: \.isKeyWindow) ?? windows.first
    }

    private static func hosts(in window: UIWindow) -> [any SafeAreaRegionHost] {
        var found: [any SafeAreaRegionHost] = []
        var queue: [UIViewController] = window.rootViewController.map { [$0] } ?? []
        while !queue.isEmpty {
            let controller = queue.removeFirst()
            if let host = controller as? (any SafeAreaRegionHost) { found.append(host) }
            queue.append(contentsOf: controller.children)
        }
        return found
    }
}

/// `UIHostingController` 是泛型类，没法直接转型；用一个协议做类型擦除，
/// 就能在不知道具体 `Content` 的情况下拿到 `safeAreaRegions` 这个公开属性。
protocol SafeAreaRegionHost: AnyObject {
    var safeAreaRegions: SafeAreaRegions { get set }
}

extension UIHostingController: SafeAreaRegionHost {}

/// 挂在根视图的背景里：等宿主控制器就位后把键盘从安全区里摘掉，
/// 并在键盘每次出现时复查一遍（系统偶尔会在换窗口 / 转屏后把它重置回去）。
struct KeyboardImmunityProbe: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> ProbeController { ProbeController() }
    func updateUIViewController(_ controller: ProbeController, context: Context) {}
}

final class ProbeController: UIViewController {
    private var observers: [NSObjectProtocol] = []

    override func loadView() {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        self.view = view
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        KeyboardImmunity.install()
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        for name in [UIResponder.keyboardWillShowNotification,
                     UIResponder.keyboardWillChangeFrameNotification,
                     UIWindow.didBecomeKeyNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { _ in
                KeyboardImmunity.install()
            })
        }
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }
}
