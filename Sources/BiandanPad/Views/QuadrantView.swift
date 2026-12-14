import SwiftUI

/// 四象限视图，配色与截图一致。P3 只读，P4 起支持拖动改写 isImportant / isUrgency。
struct QuadrantView: View {
    @Environment(AppModel.self) private var model
    /// 点象限空白处选中的象限（没有选中任务时高亮它）。
    @State private var focused: Quadrant?

    /// 要高亮的象限：有选中任务时是它们所在的象限，否则是点过的那个象限。
    private func highlighted(_ groups: [Quadrant: [OccurrenceItem]]) -> Set<Quadrant> {
        var ids = model.multiSelection
        if let id = model.selectedOccurrenceID { ids.insert(id) }
        let lit = Quadrant.allCases.filter { quadrant in
            (groups[quadrant] ?? []).contains { ids.contains($0.id) }
        }
        if !lit.isEmpty { return Set(lit) }
        return focused.map { [$0] } ?? []
    }

    private func cell(_ quadrant: Quadrant, _ groups: [Quadrant: [OccurrenceItem]], _ lit: Set<Quadrant>) -> some View {
        QuadrantCell(quadrant: quadrant, items: groups[quadrant] ?? [], highlighted: lit.contains(quadrant)) {
            focused = quadrant
            model.multiSelection = []
            model.selectedOccurrenceID = nil
        }
    }

    var body: some View {
        let groups = model.quadrantItems()
        let lit = highlighted(groups)
        let hidden = model.quadrantHiddenCount
        VStack(spacing: 12) {
            if hidden > 0 {
                HStack(spacing: 8) {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                    Text(verbatim: "\(model.quadrantRange.title)范围外还有 \(hidden) 条待办")
                    Button("显示全部") { model.quadrantRange = .all }
                        .buttonStyle(.padLink)
                    Spacer()
                }
                .font(.system(size: 12))
                .foregroundStyle(Theme.subtext)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.line))
            }
            HStack(spacing: 12) {
                cell(.importantUrgent, groups, lit)
                cell(.importantNotUrgent, groups, lit)
            }
            HStack(spacing: 12) {
                cell(.notImportantUrgent, groups, lit)
                cell(.neither, groups, lit)
            }
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 20)
    }
}

// MARK: - 象限的毛玻璃和单击涟漪（移植自 mac 版 v1.5.0 的 G2）
//
// 单击空白处：这个象限被选中，并从点击位置扩散一圈象限色涟漪；按住时象限压下去、松开弹回。
// 拖着卡片停在上面时毛玻璃更浓、底板微微放大；接上指针时还有淡入的毛玻璃、漂动的柔光和跟手高光。
// 系统开了「减弱动态效果」时只闪一下淡色，压下去和不漂动都不做。

struct QuadrantCell: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let quadrant: Quadrant
    let items: [OccurrenceItem]
    /// 选中的任务在这个象限里，或点选了这个象限。
    var highlighted = false
    var onFocus: () -> Void = {}
    @State private var isTargeted = false
    @State private var hovering = false
    /// 跟手高光的位置（单位坐标）；指针不在象限上时为 nil。
    @State private var hoverPoint: UnitPoint?
    @State private var cellSize: CGSize = .zero
    /// 在空白处按住：象限压下去，松开弹回。用 @GestureState，手势结束或被打断时自动复位。
    @GestureState private var holding = false
    /// 卡片位置，判断按下的是不是空白处；写在普通类里，滚动时不会让象限重绘。
    @State private var cardFrames = QuadrantCardFrames()
    @State private var ripple: QuadrantRipple?
    @State private var rippleCount = 0
    /// 「减弱动态效果」时的单击：闪一下淡色。
    @State private var flash = false

    private var borderWidth: CGFloat {
        if isTargeted { return 4 }
        if highlighted { return 3 }
        return hovering ? 2.5 : 2
    }

    private var glow: Color {
        if isTargeted { return quadrant.tint.opacity(0.5) }
        return highlighted ? quadrant.tint.opacity(0.38) : Color.clear
    }

    /// 拖着卡片停在这个象限上时，象限底板微微放大，松手后弹回。
    private var dropBump: Bool { isTargeted && !reduceMotion }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let glass = QuadrantCellEffects.glassIntensity(hovering: hovering, highlighted: highlighted, targeted: isTargeted)
        // 按下去 / 弹回跟系统的「减弱动态效果」走；涟漪、闪色同理（见 tapBlank）。
        let press = holding && !reduceMotion
        let scale = QuadrantCellEffects.backdropScale(dropBump: dropBump, pressed: press)
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Text(quadrant.title)
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(quadrant.titleColor)
                if !items.isEmpty {
                    Text("\(items.count)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(quadrant.titleColor.opacity(0.8))
                }
                if highlighted {
                    CurrentQuadrantTag(tint: quadrant.tint)
                        .transition(.opacity.combined(with: .scale(scale: 0.8)))
                }
            }
            .padding(.top, 10)

            if items.isEmpty {
                Spacer()
                Text("暂无待办")
                    .font(.system(size: 12))
                    .foregroundStyle(quadrant.titleColor.opacity(0.45))
                Spacer()
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 7) {
                            ForEach(items) { item in
                                OccurrenceCard(item: item)
                                    // 记下卡片位置：按在卡片上时象限不压下去。
                                    .background {
                                        GeometryReader { geo in
                                            Color.clear.preference(
                                                key: QuadrantCardFramesKey.self,
                                                value: [item.id: geo.frame(in: .named(spaceName))])
                                        }
                                    }
                                    .onDisappear { cardFrames.frames[item.id] = nil }
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.bottom, 10)
                    }
                    // 滚动区域露出来的范围，用来把被裁掉的卡片算作看不见。
                    .background {
                        GeometryReader { geo in
                            Color.clear
                                .onAppear { cardFrames.visible = geo.frame(in: .named(spaceName)) }
                                .onChange(of: geo.size) { _, _ in
                                    cardFrames.visible = geo.frame(in: .named(spaceName))
                                }
                        }
                    }
                    // 键盘移动或从冲突浮层跳转时，滚动到这一项。
                    .onChange(of: model.keyboardScrollTarget) { _, target in
                        guard let target, items.contains(where: { $0.id == target }) else { return }
                        withAnimation(.easeInOut(duration: 0.15)) { proxy.scrollTo(target, anchor: .center) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .coordinateSpace(.named(spaceName))
        .onPreferenceChange(QuadrantCardFramesKey.self) { frames in cardFrames.frames = frames }
        // 底板：象限底色 → 毛玻璃（指针移进来淡、选中浓，柔光只在指针在上面时漂动，平时静止不耗电）
        // → 单击的压暗 / 闪色 / 涟漪。缩放只加在底板和描边上，里面的卡片、点击区域都不动。
        .background {
            ZStack {
                shape.fill(quadrant.fill)
                    .shadow(color: glow, radius: 10)
                if let glass {
                    FrostedSurface(shape: shape, tint: quadrant.tint, intensity: glass,
                                   drifting: hovering, highlight: hovering ? hoverPoint : nil)
                        .transition(.opacity)
                }
                shape.fill(Color.black.opacity(press ? 0.05 : 0))
                shape.fill(quadrant.tint.opacity(flash ? 0.12 : 0))
                if let ripple {
                    QuadrantRippleView(ripple: ripple, tint: quadrant.tint)
                        .id(ripple.id)
                        .clipShape(shape)
                }
            }
            .scaleEffect(scale)
            .allowsHitTesting(false)
        }
        // 量一下自己的尺寸：单击位置换算成单位坐标、跟手高光都要用。不画东西，不影响布局。
        .background {
            GeometryReader { geo in
                Color.clear
                    .onAppear { cellSize = geo.size }
                    .onChange(of: geo.size) { _, new in cellSize = new }
            }
        }
        .overlay(shape.stroke(quadrant.tint, lineWidth: borderWidth)
            .scaleEffect(scale)
            .allowsHitTesting(false))
        .animation(press ? .easeOut(duration: 0.08) : .spring(response: 0.35, dampingFraction: 0.7), value: press)
        .animation(.easeOut(duration: 0.2), value: isTargeted)
        .animation(.easeOut(duration: 0.18), value: highlighted)
        .animation(.easeOut(duration: 0.12), value: hovering)
        .animation(.easeOut(duration: 0.2), value: flash)
        .contentShape(shape)
        .onContinuousHover { phase in hover(phase) }
        // 点空白处选中这个象限，并播放涟漪；点卡片时卡片自己处理，不会触发这里。
        .onTapGesture { location in tapBlank(at: location) }
        // 按住空白处时压下去。用 simultaneousGesture：只在旁边「看着」，不接管按下，
        // 所以卡片的点击、拖动（.draggable）、拖入（dropDestination）、滚动都照常；按在卡片上时自己判断后忽略。
        .simultaneousGesture(holdGesture(enabled: !reduceMotion))
        // 拖入卡片：改写该任务的重要 / 紧急。
        .dropDestination(for: String.self) { identifiers, _ in
            guard !identifiers.isEmpty else { return false }
            let target = quadrant
            Task { await model.dropOnQuadrant(identifiers, target) }
            return true
        } isTargeted: { targeted in
            isTargeted = targeted
        }
        .contextMenu {
            Button {
                afterMenuCloses {
                    model.newTaskPreset = NewTaskPreset(important: quadrant.isImportant, urgent: quadrant.isUrgent,
                                                        date: model.today)
                }
            } label: {
                Label("在这里新建任务", systemImage: "plus")
            }
        }
    }

    /// 指针在象限上移动：记下跟手高光的位置。移动很小时不更新，减少重绘。
    private func hover(_ phase: HoverPhase) {
        switch phase {
        case .active(let location):
            if !hovering { hovering = true }
            let point = FrostedSurfaceRules.highlightPoint(location: location, size: cellSize)
            if let old = hoverPoint, abs(old.x - point.x) + abs(old.y - point.y) < 0.02 { return }
            hoverPoint = point
        case .ended:
            hovering = false
            hoverPoint = nil
        }
    }

    private var spaceName: String { "quadrant-cell-\(quadrant.rawValue)" }

    /// 按住空白处：象限压下去，松开（或拖出去 8pt 以上）弹回。按在卡片上不压。
    private func holdGesture(enabled: Bool) -> some Gesture {
        let frames = cardFrames
        return DragGesture(minimumDistance: 0, coordinateSpace: .named(spaceName))
            .updating($holding) { value, state, _ in
                guard enabled else { return }
                let blank = QuadrantCellEffects.isBlank(value.startLocation, cards: Array(frames.frames.values),
                                                        visible: frames.visible)
                let moved = hypot(value.translation.width, value.translation.height)
                state = blank && moved < 8
            }
    }

    /// 单击空白处：选中这个象限，再按档位播放反馈。
    private func tapBlank(at location: CGPoint) {
        onFocus()
        switch QuadrantTapFeedback.mode(reduceMotion: reduceMotion) {
        case .ripple:
            rippleCount += 1
            let id = rippleCount
            // 压下 / 弹回由 holdGesture 负责（按多久压多久），这里只放涟漪。
            ripple = QuadrantRipple(id: id, origin: FrostedSurfaceRules.highlightPoint(location: location, size: cellSize))
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(700))
                if ripple?.id == id { ripple = nil }
            }
        case .flash:
            withAnimation(.easeOut(duration: 0.08)) { flash = true }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(100))
                withAnimation(.easeOut(duration: 0.12)) { flash = false }
            }
        case .none:
            break
        }
    }
}

/// 象限标题旁的「当前象限」标签。
private struct CurrentQuadrantTag: View {
    let tint: Color

    var body: some View {
        HStack(spacing: 3) {
            Circle().fill(tint).frame(width: 6, height: 6)
            Text("当前象限").font(.system(size: 10.5, weight: .bold))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 7)
        .frame(height: 18)
        .floatingSurface(Capsule(), fill: tint.opacity(0.14), border: tint.opacity(0.5), shadowRadius: 0,
                         glassTint: tint.opacity(0.22), glassBorder: true, interactive: false)
    }
}
