import SwiftUI

/// 日历：年视图（12 个小月历）、月视图（6×7 网格）、周视图（7 列）和单日视图。显示与每天有交集的执行实例（含已完成、已放弃），
/// 可以把实例拖到其他日期改期。
struct CalendarView: View {
    @Environment(AppModel.self) private var model

    static func gridDays(month: LocalDate, weekStart: Int) -> [LocalDate] {
        let first = month.firstOfMonth
        let offset = floorMod(first.weekday - weekStart, 7)
        let start = first.adding(days: -offset)
        return (0..<42).map { start.adding(days: $0) }
    }

    static func weekDays(containing day: LocalDate, weekStart: Int) -> [LocalDate] {
        let start = CalendarDrop.weekStart(of: day, weekStart: weekStart)
        return (0..<7).map { start.adding(days: $0) }
    }

    var body: some View {
        @Bindable var model = model
        let scope = model.calendarScope
        let days = visibleDays(scope)
        let rangeStart = days[0]
        let rangeEnd = days[days.count - 1]
        // 月视图滑动换月时，隔壁月也要立刻画出来，所以这里拿「日历可见的全部实例」，
        // 各页自己按月范围筛；其余视图仍只用当前范围那一段。
        let allItems = model.items(for: .calendar)
        let visible = allItems.filter {
            !$0.task.undated && $0.occurrence.overlaps(rangeStart, rangeEnd)
        }
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Text(verbatim: title(days: days))
                    .font(.system(size: 17, weight: .bold))
                HeaderSegmented(selection: $model.calendarScope,
                                options: CalendarScope.allCases.map { ThemeOption(value: $0, title: $0.title) },
                                glass: true)
                    .help("日历显示范围")
                Spacer()
                Text("拖动任务到其他日期即可改期")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.fieldName)
                ThemedDateField(date: Binding(get: { model.calendarFocus },
                                              set: { model.jumpCalendar(to: $0) }))
                    .help("跳转到任意一天")
                Group {
                    Button { step(-1) } label: { Image(systemName: "chevron.left") }
                        .help(stepHelp(-1))
                    Button("今天") { model.jumpCalendar(to: model.today) }
                    Button { step(1) } label: { Image(systemName: "chevron.right") }
                        .help(stepHelp(1))
                }
                .buttonStyle(.themed)
            }

            if scope == .year {
                CalendarYearGrid(year: model.calendarMonth.year, items: visible)
            } else if scope == .month {
                weekdayHeader
                monthGrid(base: allItems, token: allItems.hashValue)
            } else if scope == .week {
                HStack(spacing: 6) {
                    ForEach(days, id: \.self) { day in
                        CalendarWeekColumn(day: day, isToday: day == model.today,
                                           items: visible.filter { $0.occurrence.overlaps(day, day) })
                    }
                }
            } else {
                CalendarWeekColumn(day: model.calendarFocus, isToday: model.calendarFocus == model.today,
                                   items: visible)
            }
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 20)
    }

    private func visibleDays(_ scope: CalendarScope) -> [LocalDate] {
        switch scope {
        case .year: return CalendarYear.days(year: model.calendarMonth.year)
        case .month: return Self.gridDays(month: model.calendarMonth, weekStart: model.weekStart)
        case .week: return Self.weekDays(containing: model.calendarFocus, weekStart: model.weekStart)
        case .day: return [model.calendarFocus]
        }
    }

    private func stepHelp(_ direction: Int) -> String {
        let word = direction < 0 ? "上" : "下"
        switch model.calendarScope {
        case .year: return word + "一年"
        case .month: return word + "个月"
        case .week: return word + "一周"
        case .day: return direction < 0 ? "前一天" : "后一天"
        }
    }

    /// 月视图的 6×7 网格，左右滑动换月。
    ///
    /// 行高按**可用高度**平分，而不是让每行按内容自撑：真实数据里天天排着三四条任务，
    /// 一撑就把 6 行顶出可视区，横屏下最下面一行被裁掉、而且没有滚动（界面被切在半截）。
    /// 现在 6 行永远等高、平分剩余高度，每格能显示几条任务由 `CalendarDayCell.chipCapacity` 按行高算，
    /// 放不下的折成日期那行右侧的「+N 项」（点开是当天全部），所以一屏永远是完整的 6 行。
    /// 只有窗口矮到连「日期 + 一条任务」都放不进（iPad mini 横屏那种），才退化成滚动。
    ///
    /// 拖动时正在滑的那一页和两个隔壁月都常驻，翻页只是平移 —— 和日期弹层里的月历同一套做法，
    /// 详见 `CalendarMonthDeck`。
    private func monthGrid(base: [OccurrenceItem], token: Int) -> some View {
        let spacing: CGFloat = 6
        let rowCount: CGFloat = 6
        return GeometryReader { geometry in
            let share = (geometry.size.height - spacing * (rowCount - 1)) / rowCount
            let rowHeight = max(CalendarDayCell.minimumRowHeight, share)
            let capacity = CalendarDayCell.chipCapacity(rowHeight: rowHeight)
            CalendarMonthDeck(month: model.calendarMonth, weekStart: model.weekStart,
                              today: model.today, width: geometry.size.width,
                              height: geometry.size.height, rowHeight: rowHeight,
                              capacity: capacity, base: base, token: token) { direction in
                step(direction)
            }
        }
    }

    private var weekdayHeader: some View {
        HStack(spacing: 6) {
            ForEach(0..<7, id: \.self) { index in
                Text(LocalDate.weekdayShortNames[floorMod(index + model.weekStart, 7)])
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.subtext)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func title(days: [LocalDate]) -> String {
        if model.calendarScope == .year {
            return "\(model.calendarMonth.year)年"
        }
        if model.calendarScope == .day {
            let day = model.calendarFocus
            return "\(day.year)年\(day.month)月\(day.day)日 " + LocalDate.weekdayNames[day.weekday]
        }
        if model.calendarScope == .month {
            let month = model.calendarMonth
            return "\(month.year)年\(month.month)月"
        }
        let first = days[0], last = days[days.count - 1]
        let tail = first.month == last.month ? "\(last.day)日" : "\(last.month)月\(last.day)日"
        return "\(first.year)年\(first.month)月\(first.day)日 – " + tail
    }

    private func step(_ direction: Int) {
        let next = CalendarNavigation.step(scope: model.calendarScope, month: model.calendarMonth,
                                           focus: model.calendarFocus, direction: direction)
        model.calendarMonth = next.month
        model.calendarFocus = next.focus
    }
}

// MARK: - 月视图：左右滑动换月

private enum PagerAxis { case undecided, horizontal, vertical }

/// 月份翻页容器：前、中、后三页常驻，拖动只改三个 offset。
///
/// 之前月历只能点标题栏左右箭头。加滑动时最怕两件事：
/// 一是拖动时重排 126 个日期格（每格还有任务条、农历、拖放），帧率撑不住；
/// 二是邻月到了手指抬起才出现，看起来「不跟手」。
/// 所以三页一开始就画好，每页是 `CalendarMonthPage`（`Equatable`，数据没变就跳过重算），
/// 拖动期间只有 offset 在变。
private struct CalendarMonthDeck: View {
    let month: LocalDate
    let weekStart: Int
    let today: LocalDate
    let width: CGFloat
    let height: CGFloat
    let rowHeight: CGFloat
    let capacity: Int
    let base: [OccurrenceItem]
    let token: Int
    let onStep: (Int) -> Void

    @State private var dragX: CGFloat = 0
    @State private var paging = false
    @State private var axis: PagerAxis = .undecided

    var body: some View {
        ZStack {
            page(month.adding(months: -1).firstOfMonth).offset(x: dragX - width)
            page(month.adding(months: 1).firstOfMonth).offset(x: dragX + width)
            page(month).offset(x: dragX)
        }
        .frame(width: width, height: height)
        .clipped()
        .contentShape(Rectangle())
        .gesture(swipe)
    }

    private func page(_ pageMonth: LocalDate) -> some View {
        CalendarMonthPage(month: pageMonth, weekStart: weekStart, today: today,
                          width: width, height: height, rowHeight: rowHeight,
                          capacity: capacity, base: base, token: token)
            .equatable()
    }

    /// 阈值 5pt：格子本身是 Button，触发距离大了手指得先空走一段才有位移。
    /// 方向在越过阈值时定一次，斜着拖也不会一帧横向一帧竖向地抖。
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
                let threshold = min(width * 0.32, 240)
                if dx <= -threshold || predicted <= -threshold {
                    step(by: 1)
                } else if dx >= threshold || predicted >= threshold {
                    step(by: -1)
                } else {
                    withAnimation(.easeOut(duration: 0.16)) { dragX = 0 }
                }
            }
    }

    /// 松手后把剩下那段滑完，落位后再无动画地换月（画面最后一帧和新月份第一帧一致）。
    private func step(by months: Int) {
        paging = true
        let left = abs(CGFloat(months) * -width - dragX) / max(width, 1)
        withAnimation(.easeOut(duration: 0.10 + 0.12 * Double(left))) {
            dragX = CGFloat(months) * -width
        } completion: {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                onStep(months)
                dragX = 0
            }
            paging = false
        }
    }
}

/// 一页月网格（6 行 × 7 列）。
///
/// `Equatable` 只比月份、尺寸和 `token`（父级对整份实例表算好的哈希），
/// 不逐条比任务——拖动时每帧都会来比较一次，逐条比几千条实例太贵。
/// 数据真变了 `token` 就会变，页面照常重画。
private struct CalendarMonthPage: View, Equatable {
    let month: LocalDate
    let weekStart: Int
    let today: LocalDate
    let width: CGFloat
    let height: CGFloat
    let rowHeight: CGFloat
    let capacity: Int
    let base: [OccurrenceItem]
    let token: Int

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.month == rhs.month && lhs.weekStart == rhs.weekStart && lhs.today == rhs.today
            && lhs.width == rhs.width && lhs.height == rhs.height
            && lhs.rowHeight == rhs.rowHeight && lhs.capacity == rhs.capacity
            && lhs.token == rhs.token
    }

    private var contentHeight: CGFloat { 6 * rowHeight + 5 * 6 }

    var body: some View {
        Group {
            // 矮窗口（iPad mini 横屏那种）里 6 行放不下，才退回纵向滚动；
            // 正常尺寸下没有 ScrollView，滑动手势不会和纵向滚动打架。
            if contentHeight > height + 0.5 {
                ScrollView(.vertical) {
                    gridBody
                }
                .scrollBounceBehavior(.basedOnSize)
            } else {
                gridBody
            }
        }
        .frame(width: width, height: height, alignment: .top)
    }

    private var gridBody: some View {
        let spacing: CGFloat = 6
        let days = CalendarView.gridDays(month: month, weekStart: weekStart)
        // 一次筛出这两屏里出现的实例，别让 42 个格子各自把几千条扫一遍。
        let items = base.filter {
            !$0.task.undated && $0.occurrence.overlaps(days[0], days[days.count - 1])
        }
        return VStack(spacing: spacing) {
            ForEach(0..<6, id: \.self) { row in
                HStack(spacing: spacing) {
                    ForEach(0..<7, id: \.self) { column in
                        let day = days[row * 7 + column]
                        CalendarDayCell(day: day, inMonth: day.month == month.month,
                                        isToday: day == today,
                                        items: items.filter { $0.occurrence.overlaps(day, day) },
                                        chipCapacity: capacity)
                            .frame(maxHeight: .infinity)
                    }
                }
                .frame(height: rowHeight)
            }
        }
        .frame(width: width)
    }
}

/// 初一显示月名，其余显示日名，例如「十月」「十二」。
func calendarLunarText(_ day: LocalDate) -> String {
    guard let lunar = LunarCalendar.lunarDay(for: day) else { return "" }
    return lunar.day == 1 ? LunarCalendar.monthName(lunar.month, leap: lunar.isLeap) : LunarCalendar.dayName(lunar.day)
}

/// 把拖进来的实例改期到这一天。
private struct CalendarDropModifier: ViewModifier {
    @Environment(AppModel.self) private var model
    let day: LocalDate
    @Binding var targeted: Bool

    func body(content: Content) -> some View {
        content.dropDestination(for: String.self) { identifiers, _ in
            for identifier in identifiers {
                Task { await model.dropOnDay(identifier, day: day) }
            }
            return !identifiers.isEmpty
        } isTargeted: { value in
            targeted = value
        }
    }
}

struct CalendarDayCell: View {
    @Environment(AppModel.self) private var model
    let day: LocalDate
    let inMonth: Bool
    let isToday: Bool
    let items: [OccurrenceItem]
    /// 这一行能塞下几条任务（由月视图按行高算），超出的折成「+N 项」。
    var chipCapacity: Int = 3
    @State private var showAll = false
    /// 「+N 项」在窗口里的位置：决定列表弹层往左还是往右展开。
    @State private var overflowAnchor: CGRect = .zero
    @State private var targeted = false

    /// 「+N 项」弹层的宽度（任务卡片按这个宽度排版）。
    private static let overflowPanelWidth: CGFloat = 300

    /// 一行最少要这么高才能放下「日期 + 一条任务」：低于它，月视图整体改为可滚动。
    static let minimumRowHeight: CGFloat = 50

    /// 一行里最多能排下几条任务条。
    ///
    /// 这几个数字要和下面的布局对上：上下 padding 6+6、日期行约 17、条目间距 3、
    /// 一条任务 18 高再加 3 的间距。第一条只占 18（前面那个 3 已经算在 inner 里），
    /// 所以用 (inner + 3) / 21 而不是 inner / 21 —— 否则刚好 50 的行高会算出 0 条。
    static func chipCapacity(rowHeight: CGFloat) -> Int {
        let inner = rowHeight - 12 - 17 - 3
        let count = Int((inner + 3) / 21)
        return min(3, max(0, count))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(verbatim: "\(day.day)")
                    .font(.system(size: 13, weight: isToday ? .heavy : .semibold))
                    .foregroundStyle(isToday ? Theme.onAccent : (inMonth ? Theme.text : Theme.fieldName))
                    .padding(.horizontal, isToday ? 6 : 0)
                    .background(Capsule().fill(isToday ? Theme.accent : Color.clear))
                    .contentShape(Rectangle())
                    .onTapGesture { model.showDay(day) }
                    .help("查看这一天")
                Text(calendarLunarText(day))
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.fieldName)
                    .lineLimit(1)
                Spacer(minLength: 0)
                // 「+N 项」放日期这一行的右侧，不再单独占一行：
                // 横屏一行只有 50 出头的高度，单独一行就会把整个 6 行网格顶出屏幕。
                if items.count > chipCapacity {
                    Button {
                        showAll = true
                    } label: {
                        Text(verbatim: "+\(items.count - chipCapacity) 项")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.subtext)
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)
                    .readAnchorFrame(into: $overflowAnchor)
                    // 格子只有 100 出头宽，面板 300：靠左的格子往右开、靠右的格子往左开。
                    // 原来写死 `.trailing`（= 永远往锚点左边开），第一列的格子就整块跑到窗口外。
                    .popover(isPresented: $showAll,
                             arrowEdge: PopoverSide.side(anchor: overflowAnchor, panelWidth: Self.overflowPanelWidth)) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(day.shortTitle).font(.system(size: 13, weight: .bold))
                            ScrollView {
                                VStack(spacing: 6) {
                                    ForEach(items) { item in
                                        OccurrenceCard(item: item)
                                    }
                                }
                            }
                            .frame(maxHeight: min(360, max(160, PadWindow.height - 150)))
                        }
                        .padding(12)
                        .frame(width: Self.overflowPanelWidth)
                        .popoverBackground(Theme.background)
                    }
                }
            }
            ForEach(Array(items.prefix(chipCapacity))) { item in
                CalendarChip(item: item, day: day)
            }
            Spacer(minLength: 0)
        }
        .padding(6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 8)
            .fill(targeted ? Theme.accent.opacity(0.14) : (inMonth ? Theme.card : Theme.card.opacity(0.45))))
        // 兜底：行高被压到极短时裁掉溢出，而不是画到隔壁格子上。
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8)
            .stroke(targeted || isToday ? Theme.accent : Theme.line, lineWidth: targeted ? 2 : 1))
        .contentShape(RoundedRectangle(cornerRadius: 8))
        .modifier(CalendarDropModifier(day: day, targeted: $targeted))
    }
}

/// 周视图的一列：当天的完整任务卡片。
struct CalendarWeekColumn: View {
    @Environment(AppModel.self) private var model
    let day: LocalDate
    let isToday: Bool
    let items: [OccurrenceItem]
    @State private var targeted = false

    var body: some View {
        let weekend = day.pythonWeekday >= 5
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(LocalDate.weekdayShortNames[day.weekday])
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(weekend ? Theme.weekend : Theme.subtext)
                Text(verbatim: "\(day.day)")
                    .font(.system(size: 16, weight: .heavy))
                    .monospacedDigit()
                    .foregroundStyle(isToday ? Theme.onAccent : Theme.text)
                    .padding(.horizontal, isToday ? 7 : 0)
                    .background(Capsule().fill(isToday ? Theme.accent : Color.clear))
                    .contentShape(Rectangle())
                    .onTapGesture { model.showDay(day) }
                    .help("查看这一天")
                Text(calendarLunarText(day))
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.fieldName)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if !items.isEmpty {
                    Text(verbatim: "\(items.count)")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Theme.subtext)
                }
            }
            if items.isEmpty {
                Text("拖到这里改期")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.fieldName)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 12)
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(items) { item in
                            OccurrenceCard(item: item)
                        }
                    }
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 10)
            .fill(targeted ? Theme.accent.opacity(0.14) : Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 10)
            .stroke(targeted || isToday ? Theme.accent : Theme.line, lineWidth: targeted ? 2 : 1))
        .contentShape(RoundedRectangle(cornerRadius: 10))
        .modifier(CalendarDropModifier(day: day, targeted: $targeted))
    }
}

struct CalendarChip: View {
    @Environment(AppModel.self) private var model
    let item: OccurrenceItem
    let day: LocalDate

    var body: some View {
        let selected = model.selectedOccurrenceID == item.id || model.multiSelection.contains(item.id)
        let tint = item.task.quadrant.tint
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 1.5).fill(tint).frame(width: 3)
            Text(label)
                .font(.system(size: 11))
                .lineLimit(1)
                .strikethrough(item.status != .pending)
                .foregroundStyle(item.status == .pending ? Theme.text : Theme.subtext)
            Spacer(minLength: 0)
        }
        .padding(.trailing, 4)
        .frame(height: 18)
        .background(RoundedRectangle(cornerRadius: 4).fill(tint.opacity(selected ? 0.32 : 0.12)))
        .contentShape(Rectangle())
        .onTapGesture {
            model.tapSelect(item)
        }
        .draggable(item.id)
        .help(item.task.taskTitle + " · " + item.scheduleText(today: model.today) + " · 拖到其他日期可改期")
    }

    private var label: String {
        let title = item.task.taskTitle.isEmpty ? "（无标题）" : item.task.taskTitle
        guard item.occurrence.startDate == day, !item.occurrence.validStartTime.hasPrefix("00:00"),
              let clock = item.occurrence.startClock else { return title }
        return clock.shortText + " " + title
    }
}
