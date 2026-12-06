import SwiftUI
import UIKit

// MARK: - 主题选择组件：日期、时刻、待办单（遵循 DESIGN.md，替代系统 DatePicker / Picker）

/// 主题输入框外观（米色底、细描边，展开时用强调色描边）；确认卡片的分类选择也用它。
struct FieldChrome: ViewModifier {
    let active: Bool
    let tint: Color

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 8)
                .stroke(active ? tint : Theme.line, lineWidth: active ? 1.5 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 8))
    }
}

extension View {
    func fieldChrome(active: Bool, tint: Color) -> some View {
        modifier(FieldChrome(active: active, tint: tint))
    }
}

private struct Chevron: View {
    var body: some View {
        Image(systemName: "chevron.down")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(Theme.subtext)
    }
}

enum DateText {
    static func relative(_ day: LocalDate, today: LocalDate) -> String {
        let diff = today.days(to: day)
        switch diff {
        case 0: return "今天"
        case 1: return "明天"
        case 2: return "后天"
        case -1: return "昨天"
        case 3...: return "\(diff)天后"
        default: return "\(-diff)天前"
        }
    }

    static func title(_ day: LocalDate, today: LocalDate) -> String {
        let week = LocalDate.weekdayNames[day.weekday]
        if day.year == today.year { return "\(day.month)月\(day.day)日 \(week)" }
        return "\(day.year)年\(day.month)月\(day.day)日 \(week)"
    }

    static func period(_ hour: Int) -> String {
        switch hour {
        case 0..<6: return "凌晨"
        case 6..<12: return "上午"
        case 12..<14: return "中午"
        case 14..<18: return "下午"
        default: return "晚上"
        }
    }
}

// MARK: - 日期

/// 日期输入框：显示「11月24日 周二」+ 相对日期标签，点开主题月历。
struct ThemedDateField: View {
    @Environment(AppModel.self) private var model
    @Binding var date: LocalDate
    let minimum: LocalDate?
    let tint: Color
    @State private var open = false
    /// 输入框在窗口里的位置：决定月历弹层往上还是往下展开。
    @State private var anchor: CGRect = .zero

    /// 完整排版的月历面板高度（标题 24 + 快捷日期 24 + 6 行 ×36 的网格 + 已选行 + 内边距）。
    private static let fullPanelHeight: CGFloat = 383

    init(date: Binding<LocalDate>, minimum: LocalDate? = nil, tint: Color = Theme.accent) {
        _date = date
        self.minimum = minimum
        self.tint = tint
    }

    /// 绑定 Date 时只改日期部分，保留原来的时刻。
    init(date: Binding<Date>, minimum: Date? = nil, tint: Color = Theme.accent) {
        let local = Binding<LocalDate>(
            get: { LocalDate.today(date.wrappedValue) },
            set: { newValue in
                let time = LocalTime.from(date.wrappedValue)
                date.wrappedValue = time.date(on: newValue)
            }
        )
        self.init(date: local, minimum: minimum.map { LocalDate.today($0) }, tint: tint)
    }

    var body: some View {
        let today = model.today
        Button {
            open.toggle()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "calendar")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tint)
                Text(verbatim: DateText.title(date, today: today))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text(DateText.relative(date, today: today))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(tint)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(tint.opacity(0.14)))
                Chevron()
            }
            .fieldChrome(active: open, tint: tint)
        }
        .buttonStyle(.plain)
        .background {
            GeometryReader { proxy in
                let rect = proxy.frame(in: .global)
                Color.clear
                    .onAppear { anchor = rect }
                    .onChange(of: rect) { _, new in anchor = new }
            }
        }
        // 系统默认只会按 arrowEdge 往一个方向摆；摆不下时它不会自动翻边，
        // 而是把弹层高度压到剩余空间、内容被裁掉（截图里的「挤压」）。
        // 这里先量出输入框在窗口里的位置，再挑放得下的一侧。
        .popover(isPresented: $open, arrowEdge: popoverBelow ? .top : .bottom) {
            ThemedCalendarPanel(selection: date, minimum: minimum, today: today,
                                weekStart: model.weekStart, tint: tint,
                                maxHeight: chosenSpace) { picked in
                date = picked
                open = false
            }
        }
    }

    /// 锚点往上、往下各剩多少（留 12pt 给箭头和阴影）。
    private var spaceAbove: CGFloat { max(0, anchor.minY - 12) }
    private var spaceBelow: CGFloat { max(0, PadWindow.height - anchor.maxY - 12) }

    /// 优先选能完整放下的一侧；两边都放不下时选空间大的那边，由面板自己降成紧凑档。
    private var popoverBelow: Bool {
        guard anchor.height > 0 else { return false }
        if spaceBelow >= Self.fullPanelHeight { return true }
        if spaceAbove >= Self.fullPanelHeight { return false }
        return spaceBelow >= spaceAbove
    }

    /// 选中那一侧可用的高度，面板按它决定要不要收起快捷日期 / 压行高。
    private var chosenSpace: CGFloat { popoverBelow ? spaceBelow : spaceAbove }
}

/// 当前窗口高度：窗口模式下比屏幕小，按 window 算才不会误判下方空间。
private enum PadWindow {
    static var height: CGFloat {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap(\.windows)
        if let window = windows.first(where: \.isKeyWindow) ?? windows.first {
            return window.bounds.height
        }
        return UIScreen.main.bounds.height
    }
}

/// 月历面板：快捷日期、农历、节假日「休 / 班」、今天描边、选中用象限色。
struct ThemedCalendarPanel: View {
    let selection: LocalDate
    let minimum: LocalDate?
    let today: LocalDate
    let weekStart: Int
    let tint: Color
    /// 弹层那一侧可用的高度（由输入框在窗口里的位置算出来）。放不下完整排版时自动进入紧凑档。
    let maxHeight: CGFloat
    let onPick: (LocalDate) -> Void
    @State private var month: LocalDate

    init(selection: LocalDate, minimum: LocalDate?, today: LocalDate, weekStart: Int, tint: Color,
         maxHeight: CGFloat = .infinity, onPick: @escaping (LocalDate) -> Void) {
        self.selection = selection
        self.minimum = minimum
        self.today = today
        self.weekStart = weekStart
        self.tint = tint
        self.maxHeight = maxHeight
        self.onPick = onPick
        _month = State(initialValue: selection.firstOfMonth)
    }

    private struct Shortcut: Identifiable {
        let title: String
        let day: LocalDate
        var id: String { title }
    }

    private var shortcuts: [Shortcut] {
        let saturday = today.adding(days: floorMod(6 - today.weekday, 7))
        var toMonday = floorMod(1 - today.weekday, 7)
        if toMonday == 0 { toMonday = 7 }
        return [
            Shortcut(title: "今天", day: today),
            Shortcut(title: "明天", day: today.adding(days: 1)),
            Shortcut(title: "本周末", day: saturday),
            Shortcut(title: "下周一", day: today.adding(days: toMonday)),
            Shortcut(title: "下个月", day: today.adding(months: 1)),
        ]
    }

    private var lunarYear: String {
        LunarCalendar.lunarDay(for: month.adding(days: 14)).map { LunarCalendar.ganzhi(year: $0.year) + "年" } ?? ""
    }

    var body: some View {
        let metrics = metrics(fitting: maxHeight)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(verbatim: "\(month.year)年\(month.month)月")
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundStyle(Theme.text)
                Text(lunarYear)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.subtext)
                Spacer()
                navButton("chevron.left") { month = month.adding(months: -1).firstOfMonth }
                Button {
                    month = today.firstOfMonth
                } label: {
                    Text("本月")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Theme.text)
                        .frame(height: 24)
                        .padding(.horizontal, 8)
                        .background(RoundedRectangle(cornerRadius: 7).fill(Theme.card))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.line))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                navButton("chevron.right") { month = month.adding(months: 1).firstOfMonth }
            }

            if metrics.showsShortcuts {
                HStack(spacing: 5) {
                    ForEach(shortcuts) { shortcut in
                        shortcutChip(shortcut)
                    }
                }
            }

            monthGrid(metrics)

            if metrics.showsFooter {
                HStack(spacing: 6) {
                    Circle().fill(tint).frame(width: 7, height: 7)
                    Text(verbatim: "已选 " + DateText.title(selection, today: today))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Text(LunarCalendar.headerText(for: selection))
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.subtext)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(14)
        .frame(width: 320)
        .background(Theme.panel)
    }

    // MARK: 月网格（左右滑动换月）

    /// 网格宽度：面板 320 − 左右 padding 14×2。滑动一屏正好换一个月。
    private var gridWidth: CGFloat { 292 }

    /// 排版档位：完整版 383pt 高；弹层贴着窗口边缘时先丢快捷日期、再压行高、
    /// 最后丢底部「已选」行——宁可少点装饰，也不让系统把弹层高度裁掉半截。
    struct Metrics {
        let cellHeight: CGFloat
        let showsShortcuts: Bool
        let showsFooter: Bool
        var showsLunar: Bool { cellHeight >= 28 }

        /// 和 body 的实际排版一一对应：上下内边距 28、标题 24、项目间距 10、
        /// 快捷日期 24、网格（内边距 12 + 表头 20 + 6 个 2pt 间距 + 6 行）、已选行 17。
        var totalHeight: CGFloat {
            28 + 24 + 10
                + (showsShortcuts ? 24 + 10 : 0)
                + (44 + 6 * cellHeight)
                + (showsFooter ? 10 + 17 : 0)
        }
    }

    private func metrics(fitting maxHeight: CGFloat) -> Metrics {
        let options: [Metrics] = [
            .init(cellHeight: 36, showsShortcuts: true, showsFooter: true),
            .init(cellHeight: 32, showsShortcuts: true, showsFooter: true),
            .init(cellHeight: 36, showsShortcuts: false, showsFooter: true),
            .init(cellHeight: 32, showsShortcuts: false, showsFooter: true),
            .init(cellHeight: 30, showsShortcuts: false, showsFooter: true),
            .init(cellHeight: 28, showsShortcuts: false, showsFooter: false),
            .init(cellHeight: 26, showsShortcuts: false, showsFooter: false),
            .init(cellHeight: 24, showsShortcuts: false, showsFooter: false),
        ]
        let limit = maxHeight.isFinite ? maxHeight - 6 : .infinity
        return options.first { $0.totalHeight <= limit } ?? options[options.count - 1]
    }

    private func monthGrid(_ metrics: Metrics) -> some View {
        MonthPager(month: $month, selection: selection, today: today, minimum: minimum,
                   weekStart: weekStart, tint: tint, width: gridWidth,
                   cellHeight: metrics.cellHeight, showsLunar: metrics.showsLunar, onPick: onPick)
    }

    private func navButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Theme.text)
                .frame(width: 26, height: 24)
                .background(RoundedRectangle(cornerRadius: 7).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.line))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func shortcutChip(_ shortcut: Shortcut) -> some View {
        let on = shortcut.day == selection
        let disabled = minimum.map { shortcut.day < $0 } ?? false
        return Button {
            onPick(shortcut.day)
        } label: {
            Text(shortcut.title)
                .font(.system(size: 11.5, weight: on ? .bold : .medium))
                .foregroundStyle(on ? Theme.onAccent : Theme.text)
                .frame(maxWidth: .infinity)
                .frame(height: 24)
                .background(RoundedRectangle(cornerRadius: 7).fill(on ? tint : Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(on ? Color.clear : Theme.line))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.4 : 1)
        .help(DateText.title(shortcut.day, today: today))
    }
}

// MARK: - 可滑动的月网格

/// 手势方向：一次拖动手势只判一次方向。
///
/// 之前是每帧比较 `|dx| > |dy|`，斜着拖时这一帧算横向、下一帧算竖向，位移断断续续，
/// 看起来就像「不跟手」。现在越过触发距离时定一次，之后整个手势都按这个方向走。
private enum SwipeAxis { case undecided, horizontal, vertical }

/// 一个月历页：自己持有拖动位移，翻页通过 binding 改外层月份。
///
/// 拖动时只有这个视图重算，弹层标题、快捷日期、底部「已选」都不跟着重建；
/// 前、中、后三页的格子交给 `CalendarMonthGrid`（`Equatable`），输入没变时 SwiftUI 直接
/// 跳过它的 body —— 每帧真正变的只有三个 offset。三页常驻还解决了一个手感问题：
/// 以前邻月是在手指开始拖动的那一帧才插进来，要现排 42 个格子（含农历、节假日），
/// 起步会顿一下，看起来就是「手指动了、格子还没跟上」。
private struct MonthPager: View {
    @Binding var month: LocalDate
    let selection: LocalDate
    let today: LocalDate
    let minimum: LocalDate?
    let weekStart: Int
    let tint: Color
    let width: CGFloat
    let cellHeight: CGFloat
    let showsLunar: Bool
    let onPick: (LocalDate) -> Void

    /// 拖动位移（负 = 往左拖，露出下个月）。
    @State private var dragX: CGFloat = 0
    /// 换页动画期间锁住手势，免得连拖两次打架。
    @State private var paging = false
    @State private var axis: SwipeAxis = .undecided

    var body: some View {
        ZStack {
            grid(month.adding(months: -1).firstOfMonth)
                .offset(x: dragX - width)
            grid(month.adding(months: 1).firstOfMonth)
                .offset(x: dragX + width)
            grid(month)
                .offset(x: dragX)
        }
        .frame(width: width)
        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .contentShape(RoundedRectangle(cornerRadius: 10))
        .gesture(swipe)
    }

    private func grid(_ gridMonth: LocalDate) -> some View {
        CalendarMonthGrid(month: gridMonth, weekStart: weekStart, selection: selection,
                          today: today, minimum: minimum, tint: tint, width: width,
                          cellHeight: cellHeight, showsLunar: showsLunar, onPick: onPick)
            .equatable()
    }

    /// 横向拖动跟手；松手时看「按速度外推后的落点」决定翻不翻页，短距离划一下也能翻。
    ///
    /// 触发距离 5pt：格子本身是 42 个 Button，阈值大了手指得先空走一段才有反馈。
    /// 5pt 仍在轻点的手抖范围内，点选日期不会误判成拖动。
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                guard !paging else { return }
                if axis == .undecided {
                    let dx = abs(value.translation.width)
                    let dy = abs(value.translation.height)
                    guard max(dx, dy) >= 6 else { return }
                    axis = dx >= dy ? .horizontal : .vertical
                }
                guard axis == .horizontal else { return }
                dragX = max(-width, min(width, value.translation.width))
            }
            .onEnded { value in
                let locked = axis
                axis = .undecided
                guard !paging, locked == .horizontal else { return }
                let dx = value.translation.width
                let predicted = abs(value.predictedEndTranslation.width) > abs(dx)
                    ? value.predictedEndTranslation.width
                    : dx
                // 拖过小半个屏幕就一定翻页；没拖到再看甩出去的速度。
                if dx <= -width * 0.5 || predicted <= -44 {
                    page(by: 1)
                } else if dx >= width * 0.5 || predicted >= 44 {
                    page(by: -1)
                } else {
                    withAnimation(.easeOut(duration: 0.16)) { dragX = 0 }
                }
            }
    }

    /// 翻页：先把没走完的那段补完（旧月滑出、新月滑入），落位后再无动画地把月份换掉。
    /// 换成新月份的瞬间画面像素和动画最后一帧完全一样，所以看不到跳变。
    private func page(by months: Int) {
        paging = true
        // 已经滑了大半就短一点，刚过阈值就长一点，落位节奏跟手指走。
        let left = abs(CGFloat(months) * -width - dragX) / max(width, 1)
        withAnimation(.easeOut(duration: 0.10 + 0.12 * Double(left))) {
            dragX = CGFloat(months) * -width
        } completion: {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                month = month.adding(months: months).firstOfMonth
                dragX = 0
            }
            paging = false
        }
    }
}

/// 一个月的完整格子（星期表头 + 6 行）。`inMonth` 以传入的月份为准，
/// 所以它既画当前月，也画正在滑进来的隔壁月。
///
/// `Equatable`：拖动时父视图每帧都会重建这个值，但输入完全相同时 SwiftUI 会跳过 body，
/// 不会重新排 42 个日期格、也不会重算农历 / 节假日。
private struct CalendarMonthGrid: View, Equatable {
    let month: LocalDate
    let weekStart: Int
    let selection: LocalDate
    let today: LocalDate
    let minimum: LocalDate?
    let tint: Color
    let width: CGFloat
    let cellHeight: CGFloat
    let showsLunar: Bool
    let onPick: (LocalDate) -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.month == rhs.month && lhs.weekStart == rhs.weekStart
            && lhs.selection == rhs.selection && lhs.today == rhs.today
            && lhs.minimum == rhs.minimum && lhs.tint == rhs.tint && lhs.width == rhs.width
            && lhs.cellHeight == rhs.cellHeight && lhs.showsLunar == rhs.showsLunar
    }

    var body: some View {
        let days = CalendarView.gridDays(month: month, weekStart: weekStart)
        // 一次取一份节假日集合，别让 42 个格子各自去加锁读一次。
        let makeup = ChinaMakeup.days
        return VStack(spacing: 2) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { index in
                    let weekday = floorMod(index + weekStart, 7)
                    Text(LocalDate.weekdayShortNames[weekday])
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(weekday == 0 || weekday == 6 ? Theme.weekend : Theme.subtext)
                        .frame(maxWidth: .infinity)
                        .frame(height: 20)
                }
            }
            ForEach(0..<6, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { column in
                        let day = days[row * 7 + column]
                        DayCell(day: day,
                                inMonth: day.month == month.month,
                                selected: day == selection,
                                isToday: day == today,
                                disabled: minimum.map { day < $0 } ?? false,
                                makeup: makeup,
                                cellHeight: cellHeight,
                                showsLunar: showsLunar,
                                tint: tint) {
                            onPick(day)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .padding(6)
        .frame(width: width)
    }
}

private struct DayCell: View {
    let day: LocalDate
    let inMonth: Bool
    let selected: Bool
    let isToday: Bool
    let disabled: Bool
    /// 节假日调休集合，由网格一次性取好传进来（避免每个格子各加一次锁）。
    let makeup: Set<LocalDate>
    let cellHeight: CGFloat
    let showsLunar: Bool
    let tint: Color
    let action: () -> Void
    @State private var hovering = false

    private var weekend: Bool { day.pythonWeekday >= 5 }

    private var numberColor: Color {
        if selected { return Theme.onAccent }
        if disabled { return Theme.fieldName.opacity(0.6) }
        if !inMonth { return Theme.fieldName }
        if weekend { return Theme.weekend }
        return Theme.text
    }

    private var fill: Color {
        if selected { return tint }
        if hovering && !disabled { return tint.opacity(0.12) }
        return .clear
    }

    /// 法定节假日（工作日放假）标「休」，调休上班（周末上班）标「班」。
    private var badge: String? {
        guard makeup.contains(day) else { return nil }
        return weekend ? "班" : "休"
    }

    private var lunar: String {
        guard let value = LunarCalendar.lunarDay(for: day) else { return "" }
        return value.day == 1 ? LunarCalendar.monthName(value.month, leap: value.isLeap) : LunarCalendar.dayName(value.day)
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Text(verbatim: "\(day.day)")
                    .font(.system(size: 13, weight: selected || isToday ? .bold : .medium))
                    .monospacedDigit()
                    .foregroundStyle(numberColor)
                if showsLunar {
                    Text(lunar)
                        .font(.system(size: 8.5))
                        .foregroundStyle(selected ? Theme.onAccent.opacity(0.85) : Theme.fieldName)
                        .lineLimit(1)
                }
            }
            .frame(width: 38, height: cellHeight)
            .background(RoundedRectangle(cornerRadius: 9).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: 9)
                .stroke(isToday && !selected ? tint : Color.clear, lineWidth: 1.3))
            .overlay(alignment: .topTrailing) { badgeView }
            .opacity(inMonth ? 1 : 0.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .onHover { hovering = $0 }
    }

    @ViewBuilder
    private var badgeView: some View {
        if let badge {
            Text(badge)
                .font(.system(size: 7.5, weight: .bold))
                .foregroundStyle(Theme.onAccent)
                .frame(width: 12, height: 12)
                .background(Circle().fill(badge == "休" ? Quadrant.importantUrgent.tint : Theme.subtext))
                .offset(x: 3, y: -3)
        }
    }
}

// MARK: - 时刻

/// 时刻输入框：「09:30 上午」，点开选小时和分钟。
struct ThemedTimeField: View {
    @Binding var time: LocalTime
    let tint: Color
    @State private var open = false

    init(time: Binding<LocalTime>, tint: Color = Theme.accent) {
        _time = time
        self.tint = tint
    }

    /// 绑定 Date 时只改时刻部分，保留原来的日期。
    init(time: Binding<Date>, tint: Color = Theme.accent) {
        let local = Binding<LocalTime>(
            get: { LocalTime.from(time.wrappedValue) },
            set: { newValue in
                let day = LocalDate.today(time.wrappedValue)
                time.wrappedValue = newValue.date(on: day)
            }
        )
        self.init(time: local, tint: tint)
    }

    var body: some View {
        Button {
            open.toggle()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "clock")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tint)
                Text(verbatim: time.shortText)
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
                Text(DateText.period(time.hour))
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.subtext)
                Chevron()
            }
            .fieldChrome(active: open, tint: tint)
        }
        .buttonStyle(.plain)
        .popover(isPresented: $open, arrowEdge: .bottom) {
            ThemedTimePanel(initial: time, tint: tint, onChange: { time = $0 }, onDone: { open = false })
        }
    }
}

struct ThemedTimePanel: View {
    let tint: Color
    let onChange: (LocalTime) -> Void
    let onDone: () -> Void
    @State private var hour: Int
    @State private var minute: Int

    private static let presets: [(Int, Int)] = [(9, 0), (12, 0), (14, 0), (18, 0), (21, 0)]

    init(initial: LocalTime, tint: Color, onChange: @escaping (LocalTime) -> Void, onDone: @escaping () -> Void) {
        self.tint = tint
        self.onChange = onChange
        self.onDone = onDone
        _hour = State(initialValue: initial.hour)
        _minute = State(initialValue: initial.minute)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: String(format: "%02d:%02d", hour, minute))
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
                Text(DateText.period(hour))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tint)
                Spacer()
                Button("完成") { onDone() }
                    .buttonStyle(.themedPrimary)
                    .keyboardShortcut(.defaultAction)
            }

            HStack(spacing: 5) {
                ForEach(Array(Self.presets.enumerated()), id: \.offset) { _, preset in
                    chip(String(format: "%02d:%02d", preset.0, preset.1),
                         selected: hour == preset.0 && minute == preset.1) {
                        hour = preset.0
                        minute = preset.1
                        emit()
                    }
                }
            }

            sectionTitle("小时")
            Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                ForEach(0..<4, id: \.self) { row in
                    GridRow {
                        ForEach(0..<6, id: \.self) { column in
                            let value = row * 6 + column
                            chip(String(format: "%02d", value), selected: value == hour) {
                                hour = value
                                emit()
                            }
                        }
                    }
                }
            }

            sectionTitle("分钟")
            Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                ForEach(0..<2, id: \.self) { row in
                    GridRow {
                        ForEach(0..<6, id: \.self) { column in
                            let value = (row * 6 + column) * 5
                            chip(String(format: "%02d", value), selected: value == minute) {
                                minute = value
                                emit()
                            }
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 300)
        .background(Theme.panel)
    }

    private func emit() {
        if let value = LocalTime(hour: hour, minute: minute) { onChange(value) }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Theme.subtext)
    }

    private func chip(_ text: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: text)
                .font(.system(size: 12, weight: selected ? .bold : .medium))
                .monospacedDigit()
                .foregroundStyle(selected ? Theme.onAccent : Theme.text)
                .frame(maxWidth: .infinity)
                .frame(height: 26)
                .background(RoundedRectangle(cornerRadius: 7).fill(selected ? tint : Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(selected ? Color.clear : Theme.line))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 待办单

/// 待办单选择：彩色圆点 + 名称，点开列表选择。
struct ThemedListPicker: View {
    @Environment(AppModel.self) private var model
    @Binding var selection: String
    var tint: Color = Theme.accent
    @State private var open = false

    var body: some View {
        let current = model.snapshot.list(selection)
        Button {
            open.toggle()
        } label: {
            HStack(spacing: 6) {
                Circle().fill(current?.swatch ?? Theme.fieldName).frame(width: 10, height: 10)
                Text(current?.displayName ?? "未分类")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Chevron()
            }
            .fieldChrome(active: open, tint: tint)
        }
        .buttonStyle(.plain)
        .popover(isPresented: $open, arrowEdge: .bottom) {
            VStack(spacing: 0) {
                ForEach(model.snapshot.lists) { list in
                    Button {
                        selection = list.id3
                        open = false
                    } label: {
                        HStack(spacing: 8) {
                            Circle().fill(list.swatch).frame(width: 10, height: 10)
                            Text(list.displayName)
                                .font(.system(size: 13, weight: list.id3 == selection ? .semibold : .regular))
                                .foregroundStyle(Theme.text)
                            Spacer(minLength: 12)
                            if list.id3 == selection {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(tint)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(width: 220)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 6)
            .background(Theme.panel)
        }
    }
}
