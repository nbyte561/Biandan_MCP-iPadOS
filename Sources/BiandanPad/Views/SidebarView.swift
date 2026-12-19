import SwiftUI

struct SidebarView: View {
    @Environment(AppModel.self) private var model

    /// 搜索框在列表里的行 id，用来把初始滚动位置挪到账户卡片上（见 `revealAccountAtLaunch`）。
    private enum ScrollID {
        static let search = "sidebar.search"
        static let account = "sidebar.account"
        /// 调试：`BIANDAN_PAD_SIDEBAR_SCROLL=bottom` 时滚到列表末尾，用来看底栏下面的叠字。
        static let bottom = "sidebar.bottom"
    }
    /// 只在第一次出现时把搜索框滚出去，之后切页面回来保持用户自己的滚动位置。
    @State private var didRestoreScroll = false

    var body: some View {
        @Bindable var model = model
        let counts = model.counts
        let conflictCount = model.scheduleConflicts.count

        ScrollViewReader { proxy in
        List(selection: $model.sidebarSelection) {
            // 搜索框和账户卡片都是普通行，跟着「分类」「记录」一起滚：
            // 不再用 safeAreaInset 钉在顶上，也就没有「展开/收起时 inset 变 52pt、
            // 内容被补偿一次」这回事——小屏上滚过头再上滑不会和收起动作打架。
            Section {
                SidebarSearchField(text: $model.searchText, prompt: "搜索标题、备注、子任务")
                    // 左右不额外留边：和下面账户卡片（同样是 0）对齐，框的宽度就是行的宽度。
                    // 17 / 18 的 UISearchBar 自带一圈留白，由控件自己往外补（见 `LegacySearchBar`）。
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 0, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .id(ScrollID.search)

                // 账户卡片当成普通一行放在列表里：跟着「分类」「记录」一起滚，
                // 不再用 safeAreaInset 钉在顶上（钉住时它会一直占着一条，列表可视高度也被吃掉）。
                AccountCard()
                    .tourAnchor(.account)
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 8, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .id(ScrollID.account)
            }

            Section("视图") {
                // 每一行都显式标注 .tag(SidebarItem)：List(selection:) 只按行标签写回选中值，
                // 写死的行没有隐式标签，NavigationLink(value:) 也不会代劳，否则侧栏高亮了但选中值是 nil。
                ForEach(SidebarItem.views, id: \.self) { item in
                    if item == .conflicts {
                        conflictRow(conflictCount)
                    } else {
                        Label(item.title, systemImage: item.systemImage)
                            .badge(badge(for: item, counts: counts))
                            .sidebarDrop(item, model: model)
                            .tourAnchor(item == .next7 ? TourTarget.rowNext7 : nil)
                            .tag(item)
                    }
                }
            }

            Section {
                ForEach(model.snapshot.lists) { list in
                    Label {
                        Text(list.displayName)
                    } icon: {
                        Circle().fill(list.swatch).frame(width: 10, height: 10)
                    }
                    .badge(counts.perList[list.id3] ?? 0)
                    // 把任务卡片拖到待办单上即可移动（多选时整批移动）。
                    .sidebarDrop(.list(list.id3), model: model)
                    .contextMenu {
                        ListMenu(model: model, list: list)
                    }
                    // ForEach 按分类编号（String）给行加隐式标签，与选中值类型不符，必须显式标注。
                    .tag(SidebarItem.list(list.id3))
                }
                .onMove { source, destination in
                    var ordered = model.snapshot.lists
                    ordered.move(fromOffsets: source, toOffset: destination)
                    Task { await model.reorderLists(ordered) }
                }
            } header: {
                HStack {
                    Text("分类")
                    Spacer()
                    Button {
                        model.listEditor = ListEditorRequest(list: nil)
                    } label: {
                        Image(systemName: "plus")
                    }
                    .buttonStyle(.borderless)
                    .help("新建分类")
                    .disabled(model.authState != .signedIn)
                }
            }

            Section("记录") {
                Label(SidebarItem.habits.title, systemImage: SidebarItem.habits.systemImage)
                    .badge(model.habitSummaries.filter(\.needsCheckIn).count)
                    .tag(SidebarItem.habits)
                Label(SidebarItem.focus.title, systemImage: SidebarItem.focus.systemImage)
                    .badge(counts.focusThisWeek)
                    .tag(SidebarItem.focus)
                Label(SidebarItem.stats.title, systemImage: SidebarItem.stats.systemImage)
                    .tag(SidebarItem.stats)
                    .tourAnchor(.stats)
                Label(SidebarItem.importer.title, systemImage: SidebarItem.importer.systemImage)
                    .tag(SidebarItem.importer)
                    .tourAnchor(.importer)
                    .id(ScrollID.bottom)
            }
        }
        .listStyle(.sidebar)
        .tourAnchor(.sidebar)
        .modifier(SidebarScrollEdge())
        // 底栏交给系统：26 起是 `safeAreaBar`（玻璃条 + 软滚动边缘），更早仍是材质 inset。
        .modifier(SyncFooterBar())
        .navigationSplitViewColumnWidth(min: 210, ideal: 232, max: 300)
        .onAppear {
            revealAccountAtLaunch(proxy)
            // 截图 / 排查用：bottom 滚到末尾；center 把账户卡片放中间，用来让上下两条边缘
            // 都有内容压着（看顶栏 / 底栏的模糊是不是真在渲染）。
            switch ProcessInfo.processInfo.environment["BIANDAN_PAD_SIDEBAR_SCROLL"] {
            case "bottom":
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    withAnimation { proxy.scrollTo(ScrollID.bottom, anchor: .bottom) }
                }
            case "center":
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    withAnimation { proxy.scrollTo(ScrollID.account, anchor: .center) }
                }
            default:
                break
            }
        }
        .onChange(of: model.searchText.isEmpty) { _, isEmpty in
            // 清空搜索词后把搜索框滚回视野，免得列表恢复成完整菜单、框却还藏在上面。
            guard isEmpty else { return }
            withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(ScrollID.search, anchor: .top) }
        }
        }
    }

    /// 打开 App 时账户卡片就是第一个按钮，搜索框藏在它上面——想看搜索框往下拉一下。
    /// 不用 inset 的「展开 / 收起」，所以这里只是一次性的滚动位置，不参与任何布局计算。
    private func revealAccountAtLaunch(_ proxy: ScrollViewProxy) {
        guard !didRestoreScroll else { return }
        didRestoreScroll = true
        // 截图 / 排查用：BIANDAN_PAD_SEARCH_DRAWER=open 时停在搜索框上，方便拍它的样子。
        guard ProcessInfo.processInfo.environment["BIANDAN_PAD_SEARCH_DRAWER"] != "open" else { return }
        // List 首次布局还没定就滚，scrollTo 会被随后的布局吃掉一半（实测只滚了 20 多 pt，
        // 搜索框露半截）。稍等一下再滚，滚完再校一次。
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            proxy.scrollTo(ScrollID.account, anchor: .top)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                proxy.scrollTo(ScrollID.account, anchor: .top)
            }
        }
    }

    /// 日程冲突：有冲突时图标和数字变红。
    private func conflictRow(_ count: Int) -> some View {
        let icon = count > 0 ? AnyShapeStyle(Theme.overdue) : AnyShapeStyle(.tint)
        let number: Text? = count > 0 ? Text(verbatim: "\(count)").foregroundColor(Theme.overdue).bold() : nil
        return Label {
            Text(SidebarItem.conflicts.title)
        } icon: {
            Image(systemName: SidebarItem.conflicts.systemImage)
                .foregroundStyle(icon)
        }
        .badge(number)
        .help(count > 0 ? "近 30 天有 \(count) 处日程时间重叠" : "近 30 天没有日程冲突")
        .tag(SidebarItem.conflicts)
    }

    private func badge(for item: SidebarItem, counts: SidebarCounts) -> Int {
        switch item {
        case .today: return counts.today
        case .next7: return counts.next7Days
        case .all: return counts.allPending
        case .undated: return counts.undated
        case .collected: return counts.collected
        case .important: return counts.important
        case .completed: return counts.completed
        case .abandoned: return counts.abandoned
        default: return 0
        }
    }
}

/// 同步状态的文字行。26 的玻璃胶囊和 17 / 18 的底栏共用这一段，
/// 免得两套界面各写一遍状态渲染。
///
/// 状态行本身不负责点击：26 的胶囊和 17 / 18 的 `SyncStatusBar` 都把整行包进 `Button`。
struct SyncStatusLine: View {
    @Environment(AppModel.self) private var model
    /// 胶囊里只给一行：`Text` 一折行，胶囊就从「一颗」长成「一块」。
    var compact: Bool = false

    var body: some View {
        HStack(spacing: 6) {
            switch model.syncStatus {
            case .syncing(let message):
                ProgressView().controlSize(.mini)
                Text(message).lineLimit(1)
            case .failed(let message):
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.overdue)
                Text(message).lineLimit(compact ? 1 : 2).help(message)
            case .idle where model.isSavingInBackground:
                ProgressView().controlSize(.mini)
                Text(verbatim: "正在保存 \(model.backgroundOperations) 项更改…").lineLimit(1)
            case .idle:
                Circle().fill(Theme.greenDot).frame(width: 8, height: 8)
                if let last = model.lastSyncedAt {
                    Text("已同步 · ") + Text(last, format: .dateTime.hour().minute())
                } else {
                    Text("尚未同步")
                }
            }
        }
        .font(.system(size: 11.5))
        // 胶囊里用 `.primary`（玻璃会给前景套一层 vibrancy，深色下更清）；
        // 17 / 18 的底栏仍在材质上，沿用原来的次要文字色。
        .foregroundStyle(compact ? Color.primary : Theme.subtext)
    }
}

/// 「N 个数据问题」提示。底栏和胶囊共用；它只是文字，不铺背景。
struct SyncWarningsLabel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Label("\(model.snapshot.warnings.count) 个数据问题", systemImage: "exclamationmark.bubble")
            .font(.system(size: 11))
            .foregroundStyle(Theme.overdue)
            .help(model.snapshot.warnings.joined(separator: "\n"))
    }
}

/// iOS 17 / 18 的底栏内容（材质底和分隔线由 `SyncFooterChrome` 给）。
///
/// 0.4.19 补回右下角刷新图标 + 状态行可点；0.4.20 起和 26 的胶囊对齐成**单一入口**：
/// 整行（绿点 + 「已同步 · 时间」/ 同步中 / 出错）就是按钮，去掉 `arrow.clockwise`。
///
/// 0.4.20 曾把命中区垫到 44pt 高，结果底栏整块从 36 长到 44，文字上下各留 15pt，
/// 悬在中间「高不高低不低」。0.4.21 改回原来的 9 + 14 + 13 = 36pt 视觉高度：
/// 按钮的 label 自己带上 9 / 13 的上下留白（整块 36 高、整行宽都可点），
/// 文字和指示灯回到原来的位置，底栏也更贴近底边。
struct SyncStatusBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                Task { await model.syncNow(.manual) }
            } label: {
                SyncStatusLine()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // 原来的底栏留白（上 9 / 下 13）搬进按钮里：整块 36pt 都是命中区，
                    // 视觉位置和 0.4.17 之前一模一样。
                    .padding(.top, 9)
                    .padding(.bottom, 13)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(model.syncStatus.isSyncing)
            .help("点按立即同步（⌘R）")

            if !model.snapshot.warnings.isEmpty {
                SyncWarningsLabel()
            }
        }
    }
}

/// iPadOS 26 起：把「已同步 · 19:53」整条包进一颗液态玻璃胶囊，点它就是手动同步。
///
/// 尺寸完全由内容决定 —— `glassEffect` 把玻璃锚在视图 bounds 上，文字变长胶囊就变宽，
/// 所以不用也不该给固定宽度；同步中 / 出错时那一行换成「正在同步…」/ 错误文案，
/// 胶囊自己跟着伸缩。
@available(iOS 26.0, *)
struct SyncStatusCapsule: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !model.snapshot.warnings.isEmpty {
                SyncWarningsLabel()
            }
            Button {
                Task { await model.syncNow(.manual) }
            } label: {
                SyncStatusLine(compact: true)
                    .padding(.horizontal, 14)
                    // 视觉高度 32（11.5pt 文字上下各 8 左右），比 44 小一圈才像「一颗胶囊」。
                    .frame(height: 32)
                    .glassEffect(.regular.interactive(), in: Capsule(style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(model.syncStatus.isSyncing)
            // 视觉高度 32，命中区域补到 44 —— HIG 的最小可点尺寸，靠外层透明高度补齐。
            .frame(minHeight: 44)
            .help("点按立即同步（⌘R）")
        }
    }
}

/// 侧栏底栏的滚动边缘。
///
/// iPadOS 26 起和顶栏用同一套系统的软边缘（`scrollEdgeEffectStyle(.soft, for: .bottom)`），
/// 列表滚到同步条下面时是柔和虚化而不是一刀切。旧系统这里什么都不做。
struct SidebarScrollEdge: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectStyle(.soft, for: .bottom)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

/// 侧栏底部的同步状态。
///
/// - iOS 17 / 18：保持材质底 + 一条分隔线，但交互和 26 一致 —— 整条状态行
///   （绿点 + 「已同步 · 时间」）就是按钮（`SyncStatusBar` / `SyncFooterChrome`）；
/// - iPadOS 26 起：底栏的材质底、渐隐和刷新按钮全部去掉，只留一颗浮在左下角的
///   液态玻璃胶囊（`SyncStatusCapsule`），点它就是立即同步。
///
/// 这里用 `safeAreaInset` 而不是 `safeAreaBar`：后者在真机 26 上会自己给 bar 铺一层
/// 玻璃底 —— 正是这次要删掉的「底部背景」。`safeAreaInset` 的内容默认透明，列表滚动时
/// 行仍会从胶囊下面经过（由胶囊自己的玻璃负责模糊）；停下来时最后一行落在胶囊上方，
/// 不会被压住。胶囊视觉高度 32，但命中区域补到了 44（HIG 最小可点尺寸）。
struct SyncFooterBar: ViewModifier {
    /// 调试：`BIANDAN_PAD_LEGACY_FOOTER=1` 强制走 17 / 18 的底栏 ——
    /// 本机只有 27 的运行时，用它看旧底栏（状态行可点 + 恢复的刷新图标）。
    private var forceLegacyFooter: Bool {
        ProcessInfo.processInfo.environment["BIANDAN_PAD_LEGACY_FOOTER"] == "1"
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 26.0, *), !forceLegacyFooter {
            content
                // 只留一段空白给列表做底部内边距：停下时最后一行不压在胶囊底下。
                //
                // 胶囊**不能**放在 inset 自己的内容里：`safeAreaInset` 的内容被系统摆在
                // 「底部安全区之上」，那条约 20～34pt 的线是它能到的最低处 ——
                // 调 `.padding(.bottom, _)` 只会让它往上走，永远贴不到窗口圆角
                // （加大反而更远，减小到底也只是停在那条线上，所以看着「怎么改都在原位」）。
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    Color.clear.frame(height: 60)
                }
                // 胶囊改用 overlay 贴容器底边：overlay 按视图 frame 对齐，不吃安全区，
                // 于是「离屏幕底部多远」就是下面这一行 `padding(.bottom, _)`，想贴圆角就调它。
                .overlay(alignment: .bottomLeading) {
                    SyncStatusCapsule()
                        .tourAnchor(.syncBar)
                        .padding(.leading, 16)
                        // 不用 `.padding(.bottom, _)` 挪位置：overlay 的对齐边界在底部安全区
                        // 之上（约 20pt），那里是硬底，往下的距离只能靠 offset 补。
                        .offset(y: 8)
                }
        } else {
            legacy(content)
        }
        #else
        legacy(content)
        #endif
    }

    private func legacy(_ content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            SyncStatusBar().tourAnchor(.syncBar).modifier(SyncFooterChrome())
        }
    }
}

/// 侧栏底部的同步条底座（iOS 17 / 18 用；26 起改成 `SyncStatusCapsule` 那颗玻璃胶囊）。
///
/// 原来只给了 10pt 外边距就贴在列表上：行内容滚到最下面时会从文字底下穿过去
/// （「已同步 · 11:40」和分类名叠在一起，刷新按钮压住角标），既难读也难点。
/// 这里给一条 `.regularMaterial` 底栏 + 一条顶部细线把边界勾出来。
///
/// 上下留白（9 / 13）在 0.4.21 搬进了 `SyncStatusBar` 的按钮 label：底栏总高仍是
/// 9 + 14 + 13 = 36，横向 12 留在这里。
private struct SyncFooterChrome: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial)
            .overlay(alignment: .top) {
                Rectangle().fill(Theme.hairline).frame(height: 0.5)
            }
    }
}
