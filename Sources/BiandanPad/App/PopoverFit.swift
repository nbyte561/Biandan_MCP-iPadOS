import SwiftUI
import UIKit

// MARK: - 弹层落位：先量锚点，再挑放得下的一侧
//
// 系统的 `.popover` 只按 `arrowEdge` 往**一个**方向摆，摆不下时不会自动翻边：
// 要么把面板压扁、内容被裁掉，要么整块摆到窗口外面（连箭头和「从锚点长出来」的动画一起没了）。
// 而 `arrowEdge` 说的是**气泡自己的哪条边**贴着锚点：
//   `.leading`  = 箭头在气泡左边缘 = 面板落在锚点**右侧**
//   `.trailing` = 箭头在气泡右边缘 = 面板落在锚点**左侧**
//   `.top`      = 面板落在锚点**下方**；`.bottom` = 面板落在锚点**上方**
// 这里把「量位置 → 选边」收成一套，日历的「+N 项」和时刻弹层共用。

/// 当前窗口尺寸：窗口模式下窗口比屏幕小，按 window 算才不会误判空间。
enum PadWindow {
    static var bounds: CGRect {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap(\.windows)
        if let window = windows.first(where: \.isKeyWindow) ?? windows.first {
            return window.bounds
        }
        return UIScreen.main.bounds
    }

    static var width: CGFloat { bounds.width }
    static var height: CGFloat { bounds.height }
}

/// 记录锚点在窗口里的位置（SwiftUI 的 `.global` 就是窗口坐标，和 `PadWindow` 对得上）。
private struct AnchorFrameReader: ViewModifier {
    @Binding var frame: CGRect

    func body(content: Content) -> some View {
        content.background {
            GeometryReader { proxy in
                let rect = proxy.frame(in: .global)
                Color.clear
                    .onAppear { frame = rect }
                    .onChange(of: rect) { _, new in frame = rect }
            }
        }
    }
}

extension View {
    /// 给触发弹层的视图装上位置探针，供 `PopoverSide` 选边。
    func readAnchorFrame(into binding: Binding<CGRect>) -> some View {
        modifier(AnchorFrameReader(frame: binding))
    }
}

enum PopoverSide {
    /// 箭头和阴影要占的余量。
    static let margin: CGFloat = 12

    /// 左右两边各还剩多少宽度。
    static func horizontalSpace(anchor: CGRect) -> (left: CGFloat, right: CGFloat) {
        (max(0, anchor.minX - margin), max(0, PadWindow.width - anchor.maxX - margin))
    }

    /// 上下两边各还剩多少高度。
    static func verticalSpace(anchor: CGRect) -> (above: CGFloat, below: CGFloat) {
        (max(0, anchor.minY - margin), max(0, PadWindow.height - anchor.maxY - margin))
    }

    /// 挑放得下面板的一侧（左右）。返回的是 `arrowEdge`：`.leading` = 面板在右边。
    static func side(anchor: CGRect, panelWidth: CGFloat) -> Edge {
        guard anchor.width > 0 else { return .leading }
        let (left, right) = horizontalSpace(anchor: anchor)
        if right >= panelWidth { return .leading }
        if left >= panelWidth { return .trailing }
        return right >= left ? .leading : .trailing
    }

    /// 挑放得下面板的一侧（上下）。返回的是 `arrowEdge`：`.top` = 面板在下方。
    static func vertical(anchor: CGRect, panelHeight: CGFloat) -> Edge {
        guard anchor.height > 0 else { return .top }
        let (above, below) = verticalSpace(anchor: anchor)
        if below >= panelHeight { return .top }
        if above >= panelHeight { return .bottom }
        return below >= above ? .top : .bottom
    }
}
