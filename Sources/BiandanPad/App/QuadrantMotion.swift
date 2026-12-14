import SwiftUI

// MARK: - 四象限的毛玻璃与单击反馈（移植自 BiandanMac v1.5.0）
//
// 对照 mac 版 Views/QuadrantView.swift 的 G2 段与 Views/FrostedSurface.swift：
// - 单击象限空白处：从点击位置扩散一圈象限色涟漪（0.55 秒），按住时象限压下去、松开弹回；
// - 拖着卡片停在上面时毛玻璃更浓、底板微放大；选中这个象限时毛玻璃常驻；
// - 接上指针（妙控板 / 触控板）时，鼠标移进来淡入一层毛玻璃，底下几团象限色柔光慢慢漂动，
//   还有一块跟着鼠标走的高光。
//
// 与 mac 版的两处差异：
// - mac 的档位是设置里的「完整 / 精简 / 关闭」，iPad 版没有应用内设置页，改成跟随系统的
//   「减弱动态效果」：打开时涟漪换成闪一下淡色（等同 mac 的「精简」），不做缩放、不漂动；
// - mac 用 MotionSettings 的弹簧参数，这里固定用系统 easeOut / spring，参数写在下面方便调。

/// 单击象限空白处的反馈。
enum QuadrantTapFeedback: Equatable {
    /// 按下压一下、弹回，从点击位置扩散一圈涟漪。
    case ripple
    /// 系统「减弱动态效果」：象限闪一下淡色。
    case flash
    case none

    /// - enabled: 四象限效果总开关（先留着，以后加设置项时接上）。
    static func mode(reduceMotion: Bool, enabled: Bool = true) -> QuadrantTapFeedback {
        guard enabled else { return .none }
        return reduceMotion ? .flash : .ripple
    }
}

/// 四象限效果的数值（纯函数，便于对照 mac 版与测试）。
enum QuadrantCellEffects {
    /// 毛玻璃浓度：选中这个象限、或拖着卡片停在上面时浓；只是指针移进来时淡；都不是时不画玻璃。
    static func glassIntensity(hovering: Bool, highlighted: Bool, targeted: Bool) -> FrostedIntensity? {
        if highlighted || targeted { return .selected }
        return hovering ? .hover : nil
    }

    /// 底板缩放：拖着卡片停在上面时放大 1.015，按住空白处时缩下去，平时 1。
    static func backdropScale(dropBump: Bool, pressed: Bool, depth: CGFloat = 0.03) -> CGFloat {
        if dropBump { return 1.015 }
        return pressed ? 1 - depth : 1
    }

    /// 按下的位置是不是空白处：不在任何一张卡片上。卡片被滚动区域裁掉的部分不算
    /// （滚到顶上被遮住一半的卡片，露在标题那一带的部分其实看不见）。
    static func isBlank(_ point: CGPoint, cards: [CGRect], visible: CGRect?) -> Bool {
        for frame in cards {
            let shown = visible.map { frame.intersection($0) } ?? frame
            if !shown.isNull && shown.contains(point) { return false }
        }
        return true
    }

    /// 涟漪要扩散到多大：从点击位置到最远的那个角，保证盖满整个象限。
    static func rippleRadius(origin: CGPoint, size: CGSize) -> CGFloat {
        let dx = max(origin.x, size.width - origin.x)
        let dy = max(origin.y, size.height - origin.y)
        return (dx * dx + dy * dy).squareRoot()
    }
}

/// 一次单击的涟漪。
struct QuadrantRipple: Equatable {
    let id: Int
    /// 点击位置（单位坐标）。
    let origin: UnitPoint
}

/// 从点击位置扩散开的一圈象限色涟漪，播放一次后停在透明状态。
///
/// 参数比 mac 版（0.55 秒、填充 0.14、描边 2pt）稍重一点：iPad 的象限面积是 mac 的三四倍，
/// 同样的圆环扫过去几乎看不见。现在扩散 0.6 秒，前 0.15 秒保持不透明再淡出，
/// 好让「从点击处荡开一圈」这件事真的看得见。
struct QuadrantRippleView: View {
    let ripple: QuadrantRipple
    let tint: Color
    @State private var spread = false
    @State private var fade = false

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let origin = CGPoint(x: ripple.origin.x * size.width, y: ripple.origin.y * size.height)
            let radius = QuadrantCellEffects.rippleRadius(origin: origin, size: size)
            ZStack {
                Circle().fill(tint.opacity(0.16))
                Circle().stroke(tint.opacity(0.75), lineWidth: 2.5)
            }
            .frame(width: radius * 2, height: radius * 2)
            .scaleEffect(spread ? 1 : 0.04)
            .opacity(fade ? 0 : 1)
            .position(origin)
        }
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.easeOut(duration: 0.6)) { spread = true }
            withAnimation(.easeIn(duration: 0.45).delay(0.15)) { fade = true }
        }
    }
}

/// 象限里每张卡片的位置（象限自己的坐标），只用来判断按下的是不是空白处。
/// 放在普通的类里而不是 @State 字典：滚动时卡片位置每帧都在变，写进这里不会让象限重绘。
final class QuadrantCardFrames {
    var frames: [String: CGRect] = [:]
    /// 滚动区域露出来的范围。
    var visible: CGRect?
}

/// 卡片把位置报给象限用。iOS 17 没有 `onGeometryChange`，走 PreferenceKey；写进上面的类，不触发重绘。
struct QuadrantCardFramesKey: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]

    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

// MARK: - 毛玻璃底
//
// 便单背景是纯米色：直接盖系统材质只会模糊一片米色，像一层发灰的薄膜。所以玻璃下面先垫几团柔光色块
// （象限用象限色），再盖毛玻璃 + 上亮下暗的高光描边。

/// 玻璃有多「亮」：悬停淡一些，选中浓一些。
enum FrostedIntensity: Equatable {
    case hover, selected

    /// 垫底柔光色块的不透明度。
    var blobOpacity: Double { self == .selected ? 0.42 : 0.26 }
    /// 玻璃上从左上往右下的一层淡色。
    var washOpacity: Double { self == .selected ? 0.22 : 0.12 }
    /// 高光描边上沿的亮度。
    var rimOpacity: Double { self == .selected ? 0.85 : 0.6 }
    /// 「降低透明度」时实心底的着色。
    var solidOpacity: Double { self == .selected ? 0.16 : 0.09 }
}

/// 最终怎么画。
enum FrostedRendering: Equatable {
    /// 设置里关掉了：什么也不画。
    case off
    /// 系统开了「降低透明度」：实心浅色底 + 描边。
    case solid
    /// 毛玻璃。
    case glass
}

/// 毛玻璃的规则（纯函数）。
enum FrostedSurfaceRules {
    static func rendering(enabled: Bool, reduceTransparency: Bool) -> FrostedRendering {
        guard enabled else { return .off }
        return reduceTransparency ? .solid : .glass
    }

    /// 柔光色块的基准位置（单位坐标 0…1）：左上、右上、下方各一团，错开排，盖住大部分面积。
    static let blobAnchors: [CGPoint] = [CGPoint(x: 0.22, y: 0.3), CGPoint(x: 0.78, y: 0.28), CGPoint(x: 0.5, y: 0.82)]

    /// 第 index 团柔光在 time 时刻的位置（单位坐标）。time 为 nil 时停在基准位置（不漂动时）。
    /// 漂动幅度 ±0.1，周期十几秒，很慢；结果夹在 0…1 里，不会漂出去。
    static func blobCenter(index: Int, time: Double?) -> CGPoint {
        let anchor = blobAnchors[((index % blobAnchors.count) + blobAnchors.count) % blobAnchors.count]
        guard let t = time else { return anchor }
        let phase = Double(index) * 1.7
        let x = anchor.x + 0.1 * CGFloat(sin(t * 0.42 + phase))
        let y = anchor.y + 0.1 * CGFloat(cos(t * 0.33 + phase))
        return CGPoint(x: min(max(x, 0), 1), y: min(max(y, 0), 1))
    }

    /// 跟着指针走的高光：把位置换算成单位坐标，夹在 0…1 里（指针贴着边缘移出时不会跑到外面）。
    static func highlightPoint(location: CGPoint, size: CGSize) -> UnitPoint {
        let x = size.width > 0 ? location.x / size.width : 0.5
        let y = size.height > 0 ? location.y / size.height : 0.5
        return UnitPoint(x: min(max(x, 0), 1), y: min(max(y, 0), 1))
    }
}

/// 毛玻璃底。放在 `.background { }` 里用，铺满所在视图；不接收点击。
struct FrostedSurface<S: InsettableShape>: View {
    let shape: S
    /// 垫底颜色：象限用象限色。
    let tint: Color
    var intensity: FrostedIntensity = .selected
    /// 柔光慢慢漂动（有指针在上面时才开，平时静止不耗电）。
    var drifting = false
    /// 跟着指针走的高光位置；nil 时不画。
    var highlight: UnitPoint?

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let rendering = FrostedSurfaceRules.rendering(enabled: true, reduceTransparency: reduceTransparency)
        Group {
            switch rendering {
            case .off:
                Color.clear
            case .solid:
                solid
            case .glass:
                glass
            }
        }
        .allowsHitTesting(false)
    }

    // MARK: 实心（降低透明度）

    private var solid: some View {
        ZStack {
            shape.fill(Theme.card)
            shape.fill(tint.opacity(intensity.solidOpacity))
        }
        .overlay(shape.strokeBorder(tint.opacity(0.55), lineWidth: 1))
    }

    // MARK: 玻璃

    private var glass: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack {
                // 1. 垫底柔光：漂动时每帧只改位置，模糊在每团上各做一次。
                if drifting {
                    TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                        blobs(size: size, time: context.date.timeIntervalSinceReferenceDate)
                    }
                } else {
                    blobs(size: size, time: nil)
                }
                // 2. 玻璃本体
                pane
                // 3. 一层淡淡的同色，从左上往右下变淡
                shape.fill(LinearGradient(colors: [tint.opacity(intensity.washOpacity), .clear],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
                // 4. 跟手高光
                if let highlight {
                    shape.fill(RadialGradient(colors: [Theme.card.opacity(0.55), .clear], center: highlight,
                                              startRadius: 0, endRadius: max(size.width, size.height) * 0.7))
                        .blendMode(.plusLighter)
                }
            }
            .clipShape(shape)
            // 5. 上亮下暗的高光描边
            .overlay(shape.strokeBorder(LinearGradient(colors: [Theme.card.opacity(intensity.rimOpacity),
                                                                tint.opacity(0.25),
                                                                tint.opacity(0.55)],
                                                       startPoint: .top, endPoint: .bottom),
                                        lineWidth: 1))
        }
    }

    private func blobs(size: CGSize, time: Double?) -> some View {
        let d = min(size.width, size.height) * 0.95
        return ZStack {
            ForEach(FrostedSurfaceRules.blobAnchors.indices, id: \.self) { index in
                let center = FrostedSurfaceRules.blobCenter(index: index, time: time)
                Circle()
                    .fill(tint.opacity(intensity.blobOpacity * (index == 2 ? 0.75 : 1)))
                    .frame(width: d, height: d)
                    .blur(radius: d * 0.32)
                    .position(x: center.x * size.width, y: center.y * size.height)
            }
        }
    }

    /// iOS 26 起用系统液态玻璃，旧系统用 .ultraThinMaterial。写法和 GlassSurface.swift 一致：
    /// 外层 #if compiler(>=6.2) 让旧版 Xcode（没有玻璃接口的 SDK）也能编译。
    @ViewBuilder
    private var pane: some View {
        #if compiler(>=6.2)
        if #available(iOS 26, macOS 26, *) {
            Color.clear.glassEffect(.clear.tint(tint.opacity(0.10)), in: shape)
        } else {
            shape.fill(.ultraThinMaterial)
        }
        #else
        shape.fill(.ultraThinMaterial)
        #endif
    }
}
