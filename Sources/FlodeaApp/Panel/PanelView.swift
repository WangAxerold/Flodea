// [INPUT]: Model / Keymap / KeysButton · Shortcuts（快捷键卡片）/ ScrollSpot · JumpPill（到开头 / 到末尾，Jump.swift）（快捷键现在是什么）/ t() / PopoverButtons · PopoverLayer · PopoverAnchors（Popovers.swift）/ ClampedText / IconButton / Receipt / Ink / cardText 与 Thumb（图片在文字里的样子，Capture/Pictures.swift）/ FlodeaCore 的 NoteGroup 与 Note
// [OUTPUT]: PanelView：浮窗内容。顶栏（搜索 · 分组 · 筛选 · 钉住 · 快捷键 · 关闭）· 分段的卡片 · 多选操作条 · 回执；分组、筛选的悬浮卡片盖在最上面一层（不占布局高度）
//           列表把停在哪、最近往哪滚、在不在滚交给 JumpPill（滚动时浮出的胶囊），到开头 / 到末尾的请求（scrollRequest）在这里带过渡滚过去
//           勾掉、归档、放回时卡片带一个短过渡滑到新位置（同一段里 matchedGeometryEffect），收进段底「已用」时那一行亮一下；已归档的卡片上有「放回」
// [POS]: FlodeaApp/Panel 的界面；只读 Model，动作都调 Model。每个动作都要有看得见的入口，不只留键盘。
//        拖着挪（1.5.2）：只有空处能抓（顶栏四周的留白 · 分组标题那一行 · 没有条目时的空白 · 多选操作条的空处，dragsWindow）；卡片上不加，免得和单击选中、⇧ 点选、双击修改打架
//        卡片和输入条是同一种排法：上面是内容，最下面一行是这张卡能做的事
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import FlodeaCore
import SwiftUI

struct PanelView: View {
    @ObservedObject var model: Model
    @ObservedObject private var keymap: Keymap          // 快捷键改了，卡片和空白处的提示跟着变

    init(model: Model) {
        self.model = model
        keymap = model.keymap
    }
    @FocusState private var searching: Bool
    @Namespace private var places                       // 卡片挪位置时从哪儿滑到哪儿（同一段里按条目认）
    @State private var anchors: [Popover: CGRect] = [:] // 顶栏分组、筛选按钮的位置：悬浮卡片挂在它下面
    @State private var position = ScrollPosition()     // 列表滚到哪：到开头 / 到末尾经它带过渡滚过去
    @State private var spot = ScrollSpot.fits          // 列表停在哪：决定给不给「到开头 / 到末尾」的入口（Jump.swift）
    @State private var heading = ListEdge.bottom        // 最近一次往哪个方向滚
    @State private var scrolling = false
    @State private var pillAwake = JumpLook.awake != nil  // 刚滚过：到开头 / 到末尾的胶囊开着（停下 1.4 秒后关）

    var body: some View {
        VStack(spacing: 0) {
            header                                  // 顶栏下面直接是列表：分组、筛选都是浮在上面的卡片，点开点关列表不动（1.8.0 第二轮）
            if model.sections.isEmpty { empty } else { list }
            if model.chosen.count > 1 { selectionBar }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottom) { toast }
        .overlay { PopoverLayer(model: model, anchors: anchors) }
        .coordinateSpace(name: PopoverAnchors.space)
        .onPreferenceChange(PopoverAnchors.self) { anchors = $0 }
        .glass(radius: 24)
        .tint(Ink.tint)                             // 文字里的链接跟着强调色走，不用系统蓝
        .onChange(of: model.searchTick) { searching = true }
        .environment(\.openURL, OpenURLAction { url in model.open(url); return .handled })
    }

    // MARK: - 顶栏

    private var header: some View {
        HStack(spacing: 2) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(t("搜索", "Search"), text: $model.filter.text)
                    .textFieldStyle(.plain)
                    .focused($searching)
                if !model.filter.text.isEmpty {
                    Button { model.filter.text = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(t("清空搜索", "Clear search"))
                }
            }
            .font(.system(size: 13))
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Ink.veil, in: Capsule())
            .padding(.trailing, 6)

            PopoverButtons(model: model)              // 分组 · 筛选：点了弹出悬浮卡片，收起时按钮上留「不是默认」的痕迹
            IconButton(symbol: model.pinned ? "pin.fill" : "pin", name: model.pinned ? t("取消钉住", "Unpin") : t("钉住", "Pin"),
                       help: model.pinned ? t("已钉住：点别处不收起", "Pinned: stays open when you click elsewhere")
                                          : t("钉住：一直显示", "Pin: keep the panel open"), lit: model.pinned) { model.pinned.toggle() }
            KeysButton(sections: Shortcuts.panel(keymap))     // 有什么、怎么画都在 Shortcuts.swift，和输入条那张同一份
            IconButton(symbol: "xmark", name: t("收起浮窗", "Hide panel"), help: t("收起浮窗（Esc）", "Hide the panel (Esc)")) { model.onHide() }
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 8)
        .dragsWindow()                              // 顶栏的空处（四周留白、搜索框和按钮之间）按住能拖着浮窗挪；搜索框和按钮照常
        .zIndex(1)                                  // 快捷键卡片要盖在下面的列表上
    }

    // MARK: - 列表

    private var empty: some View {
        VStack(spacing: 6) {
            Spacer()
            let filtering = model.filter != model.filter.keepingLayout
            Text(model.filter.status == .archived ? t("没有已归档的条目", "No archived notes")
                 : filtering ? t("没有符合条件的条目", "No matching notes") : t("还没有条目", "No notes yet")).font(.system(size: 13, weight: .medium))
            if filtering {
                Button(t("清除筛选和搜索", "Clear Filters and Search")) { model.filter = model.filter.keepingLayout }
                    .buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(Ink.tint)
            } else {
                Text(t("在任意 App 里按 \(keymap.label(.capture)) 记一条", "Press \(keymap.label(.capture)) in any app to write one"))
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .dragsWindow()                              // 没有条目时整片空白都能抓（「清除筛选」按钮照常）
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(model.sections) { section in
                        if section.heading != .none { title(section) }
                        ForEach(section.open, id: \.self) { card($0, in: section) }      // 以内容为标识：内容一变就重画，不复用旧画面
                        if !section.done.isEmpty {
                            doneToggle(section)
                            if model.showsDone(section) { ForEach(section.done, id: \.self) { card($0, in: section) } }
                        }
                    }
                }
                .padding(.horizontal, 14).padding(.top, 2).padding(.bottom, 14)
            }
            .scrollPosition($position)
            .onScrollGeometryChange(for: ScrollSpot.self) {
                ScrollSpot.of(offset: $0.contentOffset.y + $0.contentInsets.top, content: $0.contentSize.height, container: $0.containerSize.height)
            } action: { _, new in spot = new }
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: { old, new in
                let way: ListEdge = new > old ? .bottom : .top
                if abs(new - old) > 0.5, way != heading { heading = way }
            }
            .onScrollPhaseChange { _, phase in scrolling = phase.isScrolling }
            .mask { PillFade(edge: pill) }                       // 胶囊出来时那一头的字淡下去，不和胶囊打架
            .overlay { JumpPill(edge: pill, awake: $pillAwake, scrolling: scrolling) { model.jump($0) } }      // 滚动时浮出「到末尾 / 回到开头」
            .onChange(of: model.scrollTarget) {
                guard let target = model.scrollTarget else { return }
                // 每张卡片在列表里的标识就是那一条的内容，所以按「当前的那一条」去滚
                if let note = model.visible.first(where: { $0.key == target }) {
                    withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(note) }
                }
                model.scrollTarget = nil
            }
            .onChange(of: model.scrollRequest) {
                guard let request = model.scrollRequest else { return }
                model.scrollRequest = nil
                // 到末尾可能刚展开了「已用」：等这一轮排好版再滚。过渡够长，看得出是往上还是往下滚过去的，不是一闪就到
                DispatchQueue.main.async {
                    withAnimation(.smooth(duration: 0.45)) {
                        switch request {
                        case .edge(.top): position.scrollTo(edge: .top)
                        case .edge(.bottom): position.scrollTo(edge: .bottom)
                        }
                    }
                }
            }
            .onAppear { previewScroll(proxy) }
        }
    }

    private var pill: ListEdge? { JumpPill.edge(awake: pillAwake, heading: heading, spot: spot) }

    /// 预览：PREVIEW_SCROLL=top|middle|end 摆成停在开头 / 中间 / 末尾（末尾走 jump，「已用」照真的那样展开）；PREVIEW_JUMP_GO 过一会儿走一次 jump，连拍看过渡。
    private func previewScroll(_ proxy: ScrollViewProxy) {
        let env = ProcessInfo.processInfo.environment
        guard KeyPanel.inert else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            switch env["PREVIEW_SCROLL"] {
            case "end": model.jump(.bottom)
            case "middle":
                let shown = model.visible
                if !shown.isEmpty { proxy.scrollTo(shown[shown.count / 2], anchor: .center) }
            default: break
            }
        }
        if let go = ["top": ListEdge.top, "bottom": .bottom][env["PREVIEW_JUMP_GO"] ?? ""] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { model.jump(go) }
        }
    }

    private func title(_ section: NoteGroup) -> some View {
        HStack(spacing: 8) {
            Text(section.heading.title(model.shown)).font(.system(size: 11, weight: .semibold)).kerning(0.6).lineLimit(1)
            Rectangle().fill(Ink.hairline).frame(height: 1)
            Text("\(section.open.filter { !$0.isDone }.count)").font(.system(size: 10.5)).monospacedDigit()
        }
        .foregroundStyle(.secondary)
        .padding(.top, 10)
        .dragsWindow()                              // 分组标题那一行也能抓
    }

    private func doneToggle(_ section: NoteGroup) -> some View {
        let shown = model.showsDone(section)
        let landed = model.landed.contains(section.id)        // 刚有条目收进来：亮一下，看得出去了哪儿
        return Button {
            model.expanded.formSymmetricDifference([section.id])
        } label: {
            HStack(spacing: 4) {
                Image(systemName: shown ? "chevron.down" : "chevron.right").font(.system(size: 8, weight: .bold))
                Text(t("已用 \(section.done.count)", "Used \(section.done.count)"))
            }
            .font(.system(size: 11))
            .foregroundStyle(landed ? .secondary : .tertiary)
            .padding(.horizontal, 6).frame(height: 20)
            .background(landed ? Ink.lift : .clear, in: Capsule())
            .padding(.leading, -2)
        }
        .buttonStyle(.plain)
    }

    /// 一张卡片能做的所有事。右键菜单和悬停时的「…」按钮共用，保证两处永远一致。
    /// 事情本身列在 Model.actions(for:)，这里只负责画成菜单项（预览摆的菜单也用那一份）。
    @ViewBuilder private func actions(for note: Note) -> some View {
        ForEach(Array(model.actions(for: note).enumerated()), id: \.offset) { _, action in
            if let action {
                Button(action.title, role: action.destructive ? .destructive : nil, action: action.run)
            } else {
                Divider()
            }
        }
    }

    private func card(_ note: Note, in section: NoteGroup) -> some View {
        // 不要给卡片另加固定的 .id：它会盖过 ForEach 里「以内容为标识」，画面又开始复用旧的（0.3.0 实测：点圆圈后画面不变、取消不了）。
        // 挪位置的过渡靠 matchedGeometryEffect：勾掉后内容变了、是另一张卡，按「哪一段的哪一条」认出是同一条，从旧位置滑到新位置；
        // 收进折叠着的「已用」时没有落脚处，就往下淡出。按标签分组时同一条在几段里各一张，所以带上段的标识
        Card(note: note, selected: model.selection.contains(note.key), unfolded: model.isUnfolded(note), model: model) { actions(for: note) }
            .matchedGeometryEffect(id: section.id + "|" + note.key, in: places)
            .transition(.asymmetric(insertion: .opacity, removal: .opacity.combined(with: .offset(y: 18))))
            .onTapGesture {
                let flags = NSEvent.modifierFlags
                model.click(note, command: flags.contains(.command), shift: flags.contains(.shift))
            }
            .simultaneousGesture(TapGesture(count: 2).onEnded { model.onEdit(note) })
            .contextMenu { actions(for: note) }
    }

    // MARK: - 多选操作条：选了两条以上时，把能一起做的事摆出来

    private var selectionBar: some View {
        let chosen = model.chosen
        return HStack(spacing: 6) {
            Text(t("已选 \(chosen.count) 条", "\(chosen.count) selected")).font(.system(size: 11.5, weight: .medium)).lineLimit(1).fixedSize()
            Spacer(minLength: 4)
            bulk(t("复制", "Copy"), help: t("复制选中的（⌘C）", "Copy the selected notes (⌘C)")) { model.copy(asList: false) }
            bulk(t("编号列表", "List"), help: t("复制成编号列表（⌥⌘C）", "Copy as a numbered list (⌥⌘C)")) { model.copy(asList: true) }
            bulk(t("贴到前台", "Paste"), help: t("备好：到要贴的地方按 ⌥↩，文字和图一段一段贴进去，字里留 [图 N]", "Get ready: then press ⌥↩ where you want it, and the text and images go in piece by piece")) { model.pasteToFront() }
            bulk(chosen.contains { !$0.isDone } ? t("勾掉", "Mark used") : t("取消勾选", "Unmark"),
                 help: t("勾掉或取消勾选（空格）", "Mark as used or unused (Space)")) { model.toggleDone() }
            bulk(chosen.allSatisfy(\.isArchived) ? t("放回", "Restore") : t("归档", "Archive"),
                 help: t("归档：平时看不到，在「状态 › 已归档」里放回（⌘E）", "Archive: hidden from the list, restore from Status › Archived (⌘E)")) { model.archive() }
            bulk(t("删除", "Delete"), help: t("移到废纸篓，可以放回（⌘⌫）", "Move to the Trash; you can put them back (⌘⌫)")) { model.trash() }
            Button { model.selection = [] } label: {
                Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help(t("取消选择", "Deselect"))
            .accessibilityLabel(t("取消选择", "Deselect"))
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .dragsWindow()                              // 多选操作条的空处也能抓（按钮照常）
        .overlay(alignment: .top) { Rectangle().fill(Ink.hairline).frame(height: 1) }
    }

    /// 操作条上的按钮：只用文字、不换行，四个加起来在最窄的浮窗里也放得下。
    private func bulk(_ title: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5))
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(Ink.lift, in: Capsule())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .help(help)
        .accessibilityLabel(t("选中的：", "Selected notes: ") + title)
    }

    // MARK: - 回执

    @ViewBuilder private var toast: some View {
        if let message = model.toast {
            Receipt(message: message, tone: model.toastTone).padding(.bottom, model.chosen.count > 1 ? 52 : 14)
        }
    }
}

private let cardTime: DateFormatter = {
    let f = DateFormatter(); f.dateFormat = "MM-dd HH:mm"; return f
}()

/// 一张卡片。排法和输入条一样：上面是内容，占满整张卡的宽度；最下面一行是这张卡能做的事——
/// 左边圆圈（勾掉）和来历，右边「展开」和「…」。内容旁边不再留一列给圆圈，也没有东西会盖到字上。
private struct Card<Actions: View>: View {
    let note: Note
    let selected: Bool
    let unfolded: Bool
    let model: Model
    @ViewBuilder let actions: () -> Actions
    @State private var excerptCut = false
    @State private var textCut = false
    @State private var hovering = false
    @State private var lit: Int?                    // 鼠标停在第几张缩略图上：字里同一个编号的胶囊跟着亮

    /// 内容没显示全（文字被截断，或图片多于四张），或者已经展开了：给一个展开 / 收起的开关。
    private var foldable: Bool { unfolded || excerptCut || textCut || note.images.count > 4 }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 12) }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            VStack(alignment: .leading, spacing: 6) {
                if note.isExcerpt {
                    ClampedText(text: Text(markdown: note.excerpt), limit: unfolded ? nil : 3, cut: $excerptCut)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 10)
                        .overlay(alignment: .leading) { Capsule().fill(.tertiary).frame(width: 2.5) }
                }
                // 我的话：图片在原位画成编号胶囊（1.6.0）；老条目的图本来就在最后，胶囊也就在最后
                if !note.words.isEmpty {
                    ClampedText(text: cardText(note.words, font: 13, thumb: { model.thumbnail($0, of: note) }, lit: lit),
                                limit: unfolded ? nil : 6, cut: $textCut)
                }
                if !note.images.isEmpty { pictures }
            }
            .font(.system(size: 13))
            .lineSpacing(2)
            .strikethrough(note.isDone)
            footer
        }
        .padding(.horizontal, 13).padding(.top, 12).padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(hovering || selected ? Ink.cardLit : Ink.card, in: shape)
        .overlay { shape.strokeBorder(selected ? Color.primary.opacity(0.55) : Ink.hairline, lineWidth: selected ? 1.5 : 1) }
        .opacity(note.isDone ? 0.55 : 1)
        .contentShape(shape)
        .onHover { hovering = $0 }
    }

    /// 最下面一行：勾掉 · 来历 ｜ 展开 · 更多。「…」平时看不见但位置一直留着，悬停或选中时显出来，卡片不会因此跳动。
    private var footer: some View {
        HStack(spacing: 6) {
            Button { model.toggleDone([note]) } label: {
                Image(systemName: note.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 15, weight: .light))
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help(note.isDone ? t("取消勾选（空格）", "Mark as unused (Space)") : t("用过了，勾掉（空格）", "Mark as used (Space)"))
            .accessibilityLabel(note.isDone ? t("取消勾选", "Mark as unused") : t("勾掉", "Mark as used"))
            .padding(.leading, -3)                  // 圆圈的笔画和上面的字左对齐

            Text(meta).foregroundStyle(.tertiary).lineLimit(1).truncationMode(.tail).help(when + meta)
            Spacer(minLength: 4)
            if note.isArchived {                    // 已归档的：放回摆在明处，不只藏在菜单里
                Button { model.archive([note]) } label: {
                    Text(t("放回", "Restore")).padding(.horizontal, 7).frame(height: 20)
                        .background(Ink.veil, in: Capsule()).fixedSize()
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help(t("放回列表（⌘E）", "Restore to the list (⌘E)"))
                .accessibilityLabel(t("放回", "Restore"))
            }
            if foldable {
                Button { model.unfold([note]) } label: {
                    HStack(spacing: 2) {
                        Text(unfolded ? t("收起", "Less") : t("展开", "More"))
                        Image(systemName: unfolded ? "chevron.up" : "chevron.down").font(.system(size: 7, weight: .bold))
                    }
                    .padding(.horizontal, 6).frame(height: 20)
                    .background(Ink.veil, in: Capsule())
                    .fixedSize()
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityLabel(unfolded ? t("收起全文", "Collapse") : t("展开全文", "Expand"))
            }
            Menu(content: actions) {
                Image(systemName: "ellipsis").font(.system(size: 11, weight: .semibold)).frame(width: 22, height: 20)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .tint(.secondary)                       // 菜单按钮的图标跟的是强调色，这里压回墨色
            .opacity(hovering || selected ? 1 : 0)
            .help(t("更多操作（也可以右键）", "More actions (or right-click)"))
            .accessibilityLabel(t("更多操作", "More actions"))
        }
        .font(.system(size: 10.5))
    }

    /// 编号缩略图：编号和字里的胶囊一致，鼠标停在哪张，字里那个胶囊跟着亮；收起时最多摆四张，展开时全摆出来；点开用系统的看图程序看大图。
    private var pictures: some View {
        let shown = unfolded ? note.images : Array(note.images.prefix(4))
        return Flow(spacing: 6) {
            ForEach(Array(shown.enumerated()), id: \.offset) { index, link in
                Button { NSWorkspace.shared.open(model.imageURL(link, of: note)) } label: {
                    Thumb(image: model.thumbnail(link, of: note), number: index + 1, lit: lit == index + 1, dim: lit != nil && lit != index + 1, size: 58)
                }
                .buttonStyle(.plain)
                .onHover { inside in
                    if inside { lit = index + 1 } else if lit == index + 1 { lit = nil }
                }
                .accessibilityLabel(t("图 \(index + 1)", "Image \(index + 1)"))
            }
            if !unfolded, note.images.count > 4 {
                Text("+\(note.images.count - 4)").font(.system(size: 11)).foregroundStyle(.secondary).frame(height: 58)
            }
        }
    }

    /// 来历：时间在最前（最短，永远看得全），后面是来自哪个 App 和窗口；放不下就截断，悬停能看全。
    /// 时间和排序用的是同一个（Note.time）：改过内容的写「改于」+ 修改时间，没改过的就是记下的时间。
    private var meta: String {
        [note.edited.map { t("改于 ", "Edited ") + cardTime.string(from: $0) } ?? cardTime.string(from: note.created),
         model.filter.grouping == .thing ? "" : model.shown(note.thing),        // 不按事分组时，卡片上写明它属于哪件事
         note.source.by.isEmpty ? note.source.app : t("由 \(note.source.by) 放入", "Added by \(note.source.by)"),
         note.source.title]
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// 悬停提示的第一行：改过的把记下和修改的时间都写全；归档了的写归档时间。
    private var when: String {
        var lines: [String] = []
        if let edited = note.edited { lines.append(t("记于 \(cardTime.string(from: note.created)) · 改于 \(cardTime.string(from: edited))", "Written \(cardTime.string(from: note.created)) · edited \(cardTime.string(from: edited))")) }
        if let archived = note.archived { lines.append(t("归档于 \(cardTime.string(from: archived))", "Archived \(cardTime.string(from: archived))")) }
        return lines.map { $0 + "\n" }.joined()
    }
}
