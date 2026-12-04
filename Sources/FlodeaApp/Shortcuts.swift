// [INPUT]: Keymap（三个全局快捷键现在是什么）· Ink · popCard · PopoverAnchors.space（浮窗内容的坐标：卡片右边贴浮窗右边距、宽度不出浮窗）· t()
// [OUTPUT]: 快捷键卡片：有什么（Shortcuts.panel / .bar：分节 KeySection · 一行 KeyRow · 两种语言写在一起的 Words）和怎么画（KeysGrid · KeysButton）· KeysHover（输入条那张开没开）· TrackingArea（只盖键盘按钮的 AppKit 跟踪区，悬停靠它报）
//           说明的长度有上限（Words.zhLimit 中文 7 个字 · enWords 英文 3 个词，单测管着，以后加新快捷键也跑不掉）；说明里不再写一遍按键
//           排法（定稿：键帽 + 两栏）：说明在左、小键帽靠右（像菜单里的快捷键），节与节之间一道细线、不写节名；几节分到左右两栏、节不拆开，放不下两栏才退成一栏；读屏先左栏后右栏，每一节是一组，每一行念「说明，键」
// [POS]: FlodeaApp 里浮窗和输入条两张快捷键卡片共用的一份，两张同一个样子；浮窗的卡片用 popCard 的底，输入条的卡片由输入条挂在自己下面、用它自己的玻璃底
//        Flodea 的窗口收不到「鼠标移动」事件，SwiftUI 的悬停只在跨过跟踪区边界时更新：键盘按钮自带只盖它的 AppKit 跟踪区（1.9.0 实测 38j 查实，输入条那张原来悬停弹不出来）
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import SwiftUI

/// 一句界面上的话，中英两种写在一起：单测能不改全局语言就把两种都量一遍。
struct Words {
    let zh: String
    let en: String
    init(_ zh: String, _ en: String) { self.zh = zh; self.en = en }
    var text: String { t(zh, en) }

    static let zhLimit = 7                              // 说明最多几个字（标点空格也算）
    static let enWords = 3                              // 英文最多几个词
}

/// 一行：几个键（可以没有）+ 鼠标的做法（可以没有）+ 做什么。
struct KeyRow {
    let keys: [String]
    var mouse: Words?
    let what: Words
}

struct KeySection {
    let title: Words
    let rows: [KeyRow]
}

enum Shortcuts {
    private static func row(_ keys: [String], _ zh: String, _ en: String, mouse: Words? = nil) -> KeyRow {
        KeyRow(keys: keys, mouse: mouse, what: Words(zh, en))
    }

    /// 浮窗那一张。全局快捷键读 Keymap，用户改了跟着变。
    static func panel(_ keymap: Keymap) -> [KeySection] { [
        KeySection(title: Words("选和移动", "Move"), rows: [
            row(["↑", "↓"], "上下移动", "Move"),
            row(["⌘↑", "⌘↓"], "到开头或末尾", "Top or bottom"),
            row(["⇧↑", "⇧↓"], "连选", "Extend selection"),
            row(["⌘A"], "全选", "Select all"),
            row(["→", "←"], "展开或收起", "Expand or collapse"),
        ]),
        KeySection(title: Words("对条目", "Notes"), rows: [
            row([Words("空格", "Space").text], "勾掉或取消", "Toggle used"),
            row(["↩"], "修改", "Edit", mouse: Words("双击", "Double-click")),
            row(["⌘C"], "复制", "Copy"),
            row(["⌥⌘C"], "复制成列表", "Copy as list"),
            row(["⌥↩"], "贴到前台", "Paste into app"),
            row(["⌘E"], "归档或放回", "Archive or restore"),
            row(["⌘Z"], "撤回上一步", "Undo"),
            row(["⌘⌫"], "移到废纸篓", "Move to Trash"),
        ]),
        KeySection(title: Words("浮窗", "Panel"), rows: [
            row(["⌘F"], "搜索", "Search"),
            row(["Esc"], "收起", "Hide"),
            row([], "按标签筛选", "Filter by tag", mouse: Words("点标签", "Click a tag")),
            row([], "跳到引用", "Open link", mouse: Words("点 ↗", "Click ↗")),
        ]),
        KeySection(title: Words("任意 App 里", "Anywhere"), rows: [
            row([keymap.label(.capture)], "记一条", "New note"),
            row([keymap.label(.pin)], "记一条并钉住", "New pinned note"),
            row([keymap.label(.panel)], "开关浮窗", "Toggle panel"),
        ]),
    ] }

    /// 输入条那一张。
    static func bar(_ keymap: Keymap) -> [KeySection] { [
        KeySection(title: Words("记", "Write"), rows: [
            row(["↩", "⌘↩"], "记下", "Save"),
            row(["⇧↩", "⌥↩"], "换行", "New line"),
            row(["⇥"], "换一件事", "Change topic"),
            row([keymap.label(.pin)], "钉住不收起", "Pin open"),
            row(["Esc"], "关闭留草稿", "Close, keep draft"),
            row(["⌘⌫"], "不要摘录", "Drop excerpt"),
        ]),
        KeySection(title: Words("排版", "Format"), rows: [
            row(["⌘B", "⌘I", "⌘E"], "粗体斜体代码", "Bold, italic, code"),
            row(["⇧⌘X"], "删除线", "Strikethrough"),
            row(["⌃⌘H"], "高亮", "Highlight"),
            row(["⇧⌘8", "⇧⌘7"], "列表或编号", "Bullets or numbers"),
        ]),
        KeySection(title: Words("插入", "Insert"), rows: [
            row(["#"], "标签", "Tag"),
            row(["@"], "引用一条", "Link a note"),
            row(["⌘V"], "粘贴文字或图", "Paste text, images"),
        ]),
    ] }
}

// MARK: - 怎么画

/// 快捷键卡片的内容：左右两栏（几节分到两栏、节不拆开），外面给的宽度放不下两栏才退成一栏。
/// 两栏之间只留 18 点空白、不画线：每栏里已经有横的细线分节，再加一道竖线就成了表格。读屏先念左栏、再念右栏，一节一组。
struct KeysGrid: View {
    let sections: [KeySection]
    static let gap: CGFloat = 18

    var body: some View {
        let (left, right) = Self.split(sections)
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Self.gap) {
                stack(left, minWidth: 0)
                stack(right, minWidth: 0)
            }
            .fixedSize()
            stack(sections, minWidth: 196).fixedSize()             // 退成一栏时留宽一点，说明和键帽之间不挤
        }
    }

    /// 几节分到两栏，节不拆开、节里的先后不变：在「切一刀」和「隔一节放一边」里挑两栏行数最接近的那种。
    static func split(_ sections: [KeySection]) -> ([KeySection], [KeySection]) {
        let size: ([KeySection]) -> Int = { $0.reduce(0) { $0 + $1.rows.count + 1 } }
        var options = (1..<max(sections.count, 2)).map { (Array(sections.prefix($0)), Array(sections.dropFirst($0))) }
        options.append((sections.enumerated().filter { $0.offset % 2 == 0 }.map(\.element), sections.enumerated().filter { $0.offset % 2 == 1 }.map(\.element)))
        return options.min { abs(size($0.0) - size($0.1)) < abs(size($1.0) - size($1.1)) } ?? (sections, [])
    }

    private func stack(_ sections: [KeySection], minWidth: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(sections.enumerated()), id: \.offset) { index, section in
                if index > 0 { Rectangle().fill(Ink.hairline).frame(height: 1).padding(.vertical, 7).accessibilityHidden(true) }
                rows(section, minWidth: minWidth)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(section.title.text)         // 节名不画出来，读屏念
            }
        }
    }

    /// 说明在左，键帽靠右对齐；鼠标的做法写在键帽左边，淡一档。
    private func rows(_ section: KeySection, minWidth: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(section.rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 12) {
                    Text(row.what.text).foregroundStyle(.primary.opacity(0.78))
                    Spacer(minLength: 0)
                    HStack(spacing: 3) {
                        if let mouse = row.mouse { Text(mouse.text).font(.system(size: 10.5)).foregroundStyle(.tertiary).padding(.trailing, 2) }
                        ForEach(row.keys, id: \.self) { MiniCap(label: $0) }
                    }
                    .fixedSize()                            // 键帽永远完整，挤的话让说明那一边让
                }
                .frame(height: 19)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Self.spoken(row))
            }
        }
        .font(.system(size: 11.5))
        .frame(minWidth: minWidth, alignment: .leading)
    }

    /// 读屏念的一行：说明在前，再是鼠标的做法和键。
    static func spoken(_ row: KeyRow) -> String {
        ([row.what.text] + [row.mouse?.text].compactMap { $0 } + row.keys).joined(separator: t("，", ", "))
    }
}

/// 小键帽：淡底、一道细线，比设置里的 Keycap 小一号。
private struct MiniCap: View {
    let label: String

    var body: some View {
        Text(label)
            .font(.system(size: 10.5, weight: .medium)).monospacedDigit()
            .foregroundStyle(.secondary)
            .padding(.horizontal, 5).frame(minWidth: 19, minHeight: 17)
            .background(Ink.veil, in: RoundedRectangle(cornerRadius: 4.5))
            .overlay { RoundedRectangle(cornerRadius: 4.5).strokeBorder(Ink.hairline) }
    }
}

/// 输入条那张快捷键卡片开没开：键盘按钮报悬停，输入条按它把卡片挂在整张输入条下面（卡片不归按钮自己摆）。
final class KeysHover: ObservableObject {             // 和 CaptureState 一样只在主线程用
    @Published private(set) var on = false
    func hover(_ inside: Bool) { if on != inside { on = inside } }
}

/// 一个键盘图标，鼠标悬上去弹出快捷键卡片。不占一整行，也不用系统那种要等一会儿才出来的提示。
/// 不给 hover：卡片自己挂在顶栏下面（浮窗）；给了：只把悬停交给它，卡片由外面摆（输入条：挂在整张输入条下面，和它对齐）。
struct KeysButton: View {
    let sections: [KeySection]
    var box: CGFloat?                           // 悬停时浮出的淡底（正方形边长）；不给 = 铺满 26 点
    var hover: KeysHover?
    static var alwaysOpen = false               // 预览截图时让卡片开着（输入条那张走 KeysHover.hover 的同一条路打开，见 CaptureBar.preview）
    @State private var hovering = false
    @State private var place = Place()          // 按钮在浮窗里的右沿、浮窗多宽：卡片右边贴浮窗右边距，宽度不出浮窗

    private struct Place: Equatable { var maxX: CGFloat = 380 - 54; var width: CGFloat = 380 }

    var body: some View {
        if let hover {
            HoverKeys(hover: hover, box: box)
        } else {
            KeyboardIcon(lit: hovering, box: box) { hovering = $0 }
                .onGeometryChange(for: Place.self) { proxy in
                    Place(maxX: proxy.frame(in: .named(PopoverAnchors.space)).maxX, width: proxy.bounds(of: .named(PopoverAnchors.space))?.width ?? 380)
                } action: { place = $0 }
                .overlay(alignment: .topTrailing) {
                    // 卡片最宽用到浮窗左右各留 14 点；右边和浮窗的右边距对齐（顶栏最右的关闭按钮那里），放不下两栏就退成一栏
                    if hovering || Self.alwaysOpen {
                        card.frame(width: max(160, place.width - 28), alignment: .topTrailing)
                            .fixedSize(horizontal: false, vertical: true)
                            .offset(x: place.width - 14 - place.maxX, y: 32)
                            .allowsHitTesting(false)
                    }
                }
        }
    }

    private var card: some View {
        KeysGrid(sections: sections)
            .padding(.horizontal, 14).padding(.vertical, 12)
            .popCard()
    }
}

/// 输入条里的键盘按钮：亮不亮、卡片开不开都看 KeysHover。
private struct HoverKeys: View {
    @ObservedObject var hover: KeysHover
    let box: CGFloat?

    var body: some View {
        KeyboardIcon(lit: hover.on, box: box, hover: hover.hover)
    }
}

/// 键盘图标本身：亮的时候浮出淡底、图标深一档。悬停两路都报：SwiftUI 的 onHover，加上只盖这个按钮的 AppKit 跟踪区（TrackingArea）。
/// 为什么要第二路（1.9.0 实测 38j 查实）：Flodea 的窗口收不到「鼠标移动」事件（浮窗、输入条都是，开发版日志一条都没有），
/// SwiftUI 的悬停只在鼠标跨过某个跟踪区的边界、系统发「进入 / 离开」时才更新；输入条窗口里键盘按钮那儿只有铺满整个窗口的跟踪区，
/// 鼠标在窗口里挪到按钮上一个事件都没有，卡片就出不来（浮窗那张碰巧附近有别的跟踪区，所以 38i 是好的）。按钮自己的跟踪区一进一出都有事件。
private struct KeyboardIcon: View {
    let lit: Bool
    let box: CGFloat?
    let hover: (Bool) -> Void

    var body: some View {
        Image(systemName: "keyboard")
            .font(.system(size: 13))
            .frame(width: 26, height: 26)
            .background {
                RoundedRectangle(cornerRadius: 7).fill(lit ? Ink.lift : .clear).frame(width: box ?? 26, height: box ?? 26)
            }
            .foregroundStyle(lit ? HierarchicalShapeStyle.primary : .secondary)
            .contentShape(Rectangle())
            .onHover(perform: hover)
            .background(TrackingArea(report: hover))
            .accessibilityLabel(t("快捷键", "Keyboard shortcuts"))
    }
}

/// 只盖这一块的 AppKit 跟踪区：鼠标进出这一块时系统发「进入 / 离开」，不靠 SwiftUI 的悬停；不接点击（hitTest 返回 nil）。
struct TrackingArea: NSViewRepresentable {
    let report: (Bool) -> Void

    func makeNSView(context: Context) -> Area { Area(report: report) }
    func updateNSView(_ view: Area, context: Context) { view.report = report }

    final class Area: NSView {
        var report: (Bool) -> Void
        init(report: @escaping (Bool) -> Void) { self.report = report; super.init(frame: .zero) }
        required init?(coder: NSCoder) { nil }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            // 按这一块的矩形登记，不用 inVisibleRect：实测 inVisibleRect 的只在鼠标进出整个窗口时才被判一次，在窗口里挪到按钮上没有事件
            addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self))
        }
        override func mouseEntered(with event: NSEvent) { report(true) }
        override func mouseExited(with event: NSEvent) { report(false) }
    }
}
