// [INPUT]: SwiftUI / AppKit · FlodeaCore.Tags · Capture/Editor 的排版快捷键 · t()（开关的无障碍说法按界面语言；快捷键卡片已搬到 Shortcuts.swift）
// [OUTPUT]: Ink（全程序的配色：墨色 + 一个强调色 + 淡底与细线 + 按钮痕迹的墨点 mark + 分段选中的 raised + 浮在字上的小胶囊 chip）· IconButton（只有图标的小按钮，输入条和浮窗共用；图标点数、点击区域、淡底大小可调）· KeyPanel（不抢前台、能接键盘的浮动窗，跨所有桌面、盖在全屏 App 上（「拖背景就挪」开着，但内容是 SwiftUI 时不起作用，要拖得由内容自己发起：dragsWindow）；预览模式下 inert 置真就不接键盘；单测 offstage 置真就只记显示与否、不真摆出来；自带全选 / 复制 / 剪切 / 粘贴 / 撤销 / 重做；输入框有焦点时接走带 Shift 的键会记日志；sink：列表有焦点时接键的 KeySink）· KeySink（浮窗列表有焦点时的接键框：看不见、不收字，带 Shift 的键先过输入法再交回 onKey）· FirstClickView（第一下点击即生效）· 玻璃底样式 · dragsWindow（这块地方按住能拖着窗口挪，输入条和浮窗共用）· popCard（悬浮卡片的质感：快捷键卡片和浮窗的分组、筛选卡片共用）· outerShadow（只在外侧、跟着卡片形状走的阴影）· Markdown 行内渲染（高亮底色、可点的标签与引用）· Flow（放不下就换行）· ClampedText（限行并报告是否截断）· 按键码常量 · GlassWindow（设置和引导用的窗：会到前台、能接键盘，预览里同样不接；打开时按 Placement 整个摆进鼠标所在屏幕的可见范围、内容经 fit 按屏幕收住高度，屏幕变了重新摆）· Placement（窗口摆在哪：放得下正中略偏上，放不下贴边）· InkButtonStyle（有字的淡底胶囊按钮，solid = 墨色实心）· InkSwitchStyle（墨色开关）· Receipt（回执，浮窗 / 设置 / 引导 / 贴到前台共用；Tone 五种语气，绿勾只给做成了）· Keycap（键帽）· AppIcon（本程序的应用图标，设置的「关于」和引导第一步用）
// [POS]: FlodeaApp 的公共外观与窗口基类；输入条、浮窗、设置窗口、首次引导都用它，所以四处是同一种质感
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import FlodeaCore
import SwiftUI

/// 不激活本 App 也能成为键盘焦点的浮动窗：原来的 App 仍在前台，键盘输入进这里。
/// 跨所有桌面和全屏 App 可见。按键先交给 onKey，返回 true 表示已处理。
final class KeyPanel: NSPanel {
    var onKey: (NSEvent) -> Bool = { _ in false }
    /// 列表有焦点时接键用的看不见的文字框（浮窗用；输入条没有）。见 KeySink。
    var sink: KeySink? {
        didSet {
            oldValue?.removeFromSuperview()
            if let sink { contentView?.addSubview(sink) }
        }
    }

    /// shadow = false：窗口自己不投阴影，由里面的卡片画（卡片会变形的窗口用这个，见 View.outerShadow）。
    init(size: NSSize, shadow: Bool = true) {
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.borderless, .nonactivatingPanel, .resizable], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = shadow
        hidesOnDeactivate = false
        isMovableByWindowBackground = true          // 内容是 SwiftUI 时这一条不起作用（1.5.1 真鼠标实测输入条拖不动）：输入条由卡片自己发起拖动（WindowDragGesture）
        isReleasedWhenClosed = false
    }

    /// 预览模式置 true：窗口只给人看，不许成为接键盘的窗口（否则用户正在别处打的字会落进来）。
    @MainActor static var inert = false
    override var canBecomeKey: Bool { !Self.inert }
    override var canBecomeMain: Bool { false }

    /// 单测置 true：叫出、收起只记一笔，窗口不真摆到屏幕上（单测跑在有人正在用的桌面上，不能弹窗口、更不能接键盘）。
    @MainActor static var offstage = false
    private var shownOffstage = false
    override var isVisible: Bool { Self.offstage ? shownOffstage : super.isVisible }
    override func makeKeyAndOrderFront(_ sender: Any?) {
        if Self.offstage { shownOffstage = true } else { super.makeKeyAndOrderFront(sender) }
    }
    override func orderOut(_ sender: Any?) {
        if Self.offstage { shownOffstage = false } else { super.orderOut(sender) }
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, !isComposing, let sink, typingField == nil, KeySink.wants(event) {
            if firstResponder !== sink { makeFirstResponder(sink) }
            super.sendEvent(event)                      // 交给接键框：先过输入法，输入法不要的再经它交回 onKey
            return
        }
        if event.type == .keyDown, !isComposing, edit(event) || onKey(event) { noteShift(event); return }
        super.sendEvent(event)
    }

    /// 列表有焦点：键盘交给接键框（有的话），没有就交给窗口自己。
    func focusList() {
        makeFirstResponder(sink)
    }

    /// 真正在打字的输入框（搜索框、输入条的编辑器）。接键框不算：它不收字。
    private var typingField: NSTextView? {
        guard let field = firstResponder as? NSTextView, !(field is KeySink) else { return nil }
        return field
    }

    /// 排查「搜狗被切成英文」用：焦点在输入框时吞掉一个带 Shift 的键，输入法收到了 Shift 的按下松开、却没收到中间那个键，
    /// 看起来像单按了一下 Shift（搜狗用它切中英文）。只记键码和修饰键，不记字。焦点不在输入框时输入法什么都收不到，不记。
    private func noteShift(_ event: NSEvent) {
        guard event.modifierFlags.contains(.shift), firstResponder is NSTextView else { return }
        let held = event.modifierFlags.intersection([.command, .option, .control])
        Log.write("按键：输入框有焦点时接走了带 Shift 的键（键码 \(event.keyCode)\(held.isEmpty ? "，只带 Shift" : "，另带 ⌘⌥⌃")）")
    }

    /// 标准编辑键：全选、复制、剪切、粘贴、撤销、重做。只有菜单栏图标的程序没有「编辑」菜单，
    /// 系统不会替我们把这些键送到文字框，这里接住。输入条和搜索框都受用。
    private func edit(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard let field = typingField, flags.contains(.command) else { return false }
        if let editor = field as? EditorTextView, editor.format(code: event.keyCode, flags: flags) { return true }
        guard flags.isSubset(of: [.command, .shift]) else { return false }
        switch (event.keyCode, flags.contains(.shift)) {
        case (Key.a, false): field.selectAll(nil)
        case (Key.c, false): field.copy(nil)
        case (Key.x, false): field.cut(nil)
        case (Key.v, false): field.paste(nil)
        case (Key.z, false): field.undoManager?.undo()
        case (Key.z, true): field.undoManager?.redo()
        default: return false
        }
        return true
    }

    /// 输入法正在组字时，回车、Esc、Tab 都属于输入法。
    private var isComposing: Bool {
        (firstResponder as? NSTextView)?.hasMarkedText() ?? false
    }

    var isTyping: Bool { typingField != nil }
}

/// 浮窗列表有焦点时的接键框：看不见、不收字的文字框，平时就是浮窗的第一响应者。
/// 为什么要它：浮窗不激活，前台 App 还在前台，搜狗看得到 Shift 的按下松开；
/// 列表有焦点时如果本程序这边没有输入框，中间那个键（比如 ⇧↓ 的 ↓）搜狗看不到，就当成单按了一下 Shift，切成英文
/// （1.4.3 实测：浮窗里按一次 ⇧↓ 切，连按两次切过去又切回来）。
/// 带 Shift（不带 ⌘ ⌃）的键交给它：先给输入法看完整的按键，输入法不要的变成编辑命令时，原样交回浮窗的 onKey，
/// 走和以前一样的处理；它自己不执行命令、不留字。别的键照旧由窗口那一层先处理，一点不变。
final class KeySink: NSTextView {
    var onKey: (NSEvent) -> Bool = { _ in false }
    /// 最近一次交给输入法的键。输入法可能晚一点才把它放回来，所以不清。
    private(set) var lastKey: NSEvent?

    /// 要先过输入法的键：带 Shift、不带 ⌘ ⌃。（⇧⌘ 这类组合实测不会切：搜狗看到了 ⌘，不算单按 Shift）
    static func wants(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        return flags.contains(.shift) && flags.isDisjoint(with: [.command, .control])
    }

    init() {
        super.init(frame: .zero)
        isRichText = false
        drawsBackground = false
        alphaValue = 0
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override init(frame: NSRect, textContainer: NSTextContainer?) { super.init(frame: frame, textContainer: textContainer) }

    override func keyDown(with event: NSEvent) {
        guard Self.wants(event) else { nextResponder?.keyDown(with: event); return }     // 和以前一样交给窗口
        lastKey = event
        super.keyDown(with: event)
    }

    /// 输入法放回来的键要变成编辑命令：不执行命令，原样交回浮窗；浮窗不要的，和以前一样交给窗口。
    override func doCommand(by selector: Selector) {
        guard let key = lastKey, !onKey(key) else { return }
        nextResponder?.keyDown(with: key)
    }

    /// 输入法上屏的字（比如 ⇧A 打出的 A）不留：列表有焦点时打字本来就什么也不做。
    override func insertText(_ string: Any, replacementRange: NSRange) {}
}

/// 窗口还不是键盘焦点时（钉住着、人在别的 App 里），第一下点击直接生效，不用先点一下「唤醒」。
final class FirstClickView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// 全程序的配色，只有这一处定义。
/// 墨色：文字和控件一律用系统的主次三级灰，跟着深浅色走，不上彩色。
/// 强调色：只给「内容里能点的字」（标签、引用、链接）和光标。一个安静的松绿，不用系统那种饱和的蓝。
/// 绿色：只留给「做成了」的回执。黄色：只留给高亮。
/// 底：玻璃上蒙一层纸色（浅色下偏白、深色下偏黑），垫在什么窗口上字都读得清；卡片再比底亮一档。
enum Ink {
    private static func dynamic(light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light }
    }

    static let nsTint = dynamic(light: NSColor(srgbRed: 0.13, green: 0.40, blue: 0.36, alpha: 1),
                                dark: NSColor(srgbRed: 0.56, green: 0.80, blue: 0.74, alpha: 1))
    /// 选中文字的底色：强调色冲淡。
    static let nsWash = dynamic(light: NSColor(srgbRed: 0.13, green: 0.40, blue: 0.36, alpha: 0.20),
                                dark: NSColor(srgbRed: 0.56, green: 0.80, blue: 0.74, alpha: 0.30))
    static let tint = Color(nsColor: nsTint)

    /// 蒙在玻璃上的那层。玻璃的着色不会自己跟着深浅色重算，所以这里按当前外观明着给。
    static func base(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.11, opacity: 0.55) : Color(white: 1, opacity: 0.60)
    }
    static let card = Color(nsColor: dynamic(light: NSColor(white: 1, alpha: 0.42), dark: NSColor(white: 1, alpha: 0.07)))     // 卡片
    static let cardLit = Color(nsColor: dynamic(light: NSColor(white: 1, alpha: 0.66), dark: NSColor(white: 1, alpha: 0.12)))  // 悬停或选中的卡片
    static let veil = Color.primary.opacity(0.06)           // 控件的淡底
    static let lift = Color.primary.opacity(0.12)           // 悬停、生效中
    static let hairline = Color.primary.opacity(0.10)       // 细线
    static let paper = Color(nsColor: .textBackgroundColor) // 墨色实心按钮上的字：浅色下是白，深色下是黑
    static let mark = Color.primary.opacity(0.85)           // 墨点：顶栏按钮上「不是默认」的痕迹（分组的点、筛选的数字），深色下是近白
    static let chip = Color(nsColor: dynamic(light: NSColor(white: 0.99, alpha: 0.94), dark: NSColor(white: 0.19, alpha: 0.94)))     // 浮在卡片字上的小胶囊（到开头 / 到末尾）：差不多不透明，压在字上也读得清
    static let chipLit = Color(nsColor: dynamic(light: NSColor(white: 1, alpha: 1), dark: NSColor(white: 0.25, alpha: 0.97)))       // 悬停时亮一档
    static let raised = Color(nsColor: dynamic(light: NSColor(white: 1, alpha: 0.95), dark: NSColor(white: 1, alpha: 0.18)))  // 分段里选中的那一段：浮起来一点
}

private struct Glass: ViewModifier {
    let radius: CGFloat
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        // 纸色画在玻璃上面、内容下面：玻璃自带的着色在深色窗口上压不住（实测蒙了也还是发黑）
        content
            .background(Ink.base(scheme), in: RoundedRectangle(cornerRadius: radius))
            .glassEffect(.regular, in: .rect(cornerRadius: radius))
    }
}

/// 只有图标的小按钮：平时没有底，鼠标悬上去或生效中才浮出淡底。
/// 输入条的工具栏和浮窗的顶栏共用，两处是同一种手感。
struct IconButton: View {
    let symbol: String
    let name: String                            // 无障碍标签；没另给提示时也是悬停提示
    var help: String?
    var lit = false                             // 生效中（筛选开着、已钉住、排版展开着）
    var size: CGFloat = 13                      // 图标的点数
    var width: CGFloat = 26                     // 点击区域
    var height: CGFloat = 26
    var box: CGFloat?                           // 悬停 / 生效时浮出的淡底（正方形边长）；不给 = 铺满点击区域
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .environment(\.locale, Locale(identifier: "en"))     // 有些图标会跟着系统语言变成汉字（「排版」会变成「格式」两个字），固定用拉丁字形
                .font(.system(size: size))
                .frame(width: width, height: height)
                .background {
                    RoundedRectangle(cornerRadius: 7).fill(lit || hovering ? Ink.lift : .clear)
                        .frame(width: box ?? width, height: box ?? height)
                }
                .foregroundStyle(lit || hovering ? HierarchicalShapeStyle.primary : .secondary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help ?? name)
        .accessibilityLabel(name)
    }
}

enum Key {
    static let enter: Set<UInt16> = [36, 76]
    static let tab: UInt16 = 48
    static let space: UInt16 = 49
    static let delete: UInt16 = 51
    static let escape: UInt16 = 53
    static let c: UInt16 = 8
    static let a: UInt16 = 0
    static let x: UInt16 = 7
    static let v: UInt16 = 9
    static let z: UInt16 = 6
    static let f: UInt16 = 3
    static let e: UInt16 = 14
    static let down: UInt16 = 125
    static let up: UInt16 = 126
    static let left: UInt16 = 123
    static let right: UInt16 = 124
    static let home: UInt16 = 115
    static let end: UInt16 = 119
}

extension View {
    /// 系统玻璃底，蒙一层纸色。输入条和浮窗用同一个底，质感一致；不蒙的话垫在深色窗口上会发黑，字读不清。
    func glass(radius: CGFloat) -> some View { modifier(Glass(radius: radius)) }

    /// 在这块地方按住就能拖着整个窗口挪（1.5.1 输入条、1.5.2 浮窗）。窗口自带的「拖背景就挪」对 SwiftUI 内容不起作用（真鼠标实测），
    /// 所以由内容自己发起。shape 铺满的地方都算能抓；里面的按钮、输入框、自带点击手势的东西先接走按下，不受影响。
    func dragsWindow<S: Shape>(_ shape: S = Rectangle()) -> some View {
        contentShape(shape).gesture(WindowDragGesture())
    }

    /// 悬浮卡片的底、描边、圆角、阴影：快捷键卡片和浮窗顶栏的分组、筛选卡片同一个质感，只在这里定义。
    func popCard() -> some View {
        background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Ink.hairline) }
            .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
    }

    /// 只画在外侧的一圈阴影，形状永远和卡片一致。
    /// 窗口阴影是按内容轮廓算一次就缓存的，卡片变高变矮时会留下错位的旧轮廓；
    /// 普通的 shadow 又会透过半透明的玻璃把卡片里面也染黑。所以自己画：先画出阴影，再把卡片所在的那块挖掉。
    func outerShadow(radius: CGFloat) -> some View {
        background {
            RoundedRectangle(cornerRadius: radius)
                .fill(.black)
                .shadow(color: .black.opacity(0.32), radius: 14, y: 6)
                .mask {
                    Rectangle().padding(-40)
                        .overlay { RoundedRectangle(cornerRadius: radius).blendMode(.destinationOut) }
                        .compositingGroup()
                }
        }
    }
}

extension Text {
    /// 只渲染行内 Markdown（粗体、斜体、删除线、代码、链接），换行原样保留。
    /// decorated = 这是「我的话」：再把 ==高亮== 画上底色、#标签 上色。摘录是别人的原文，不做这层。
    init(markdown: String, decorated: Bool = false) {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        var text = (try? AttributedString(markdown: markdown, options: options)) ?? AttributedString(markdown)
        if decorated { Decoration.apply(to: &text) }
        self.init(text)
    }
}

enum Decoration {
    private static let highlight = try! NSRegularExpression(pattern: #"==([^=\n]+)=="#)

    /// 卡片里可点的东西用自己的网址表示：点标签 = 按它筛，点引用 = 跳到那一条。由 Model.open 接住。
    static func link(_ kind: String, _ value: String) -> URL? {
        URL(string: "flodea://\(kind)/\(value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? value)")
    }

    static func apply(to text: inout AttributedString) {
        // 引用另一条：[[条目名|显示的字]] 显示成「↗ 显示的字」
        for reference in Markup.references(in: plain(text)).reversed() {
            guard let outer = range(reference.range, in: text) else { continue }
            var body = AttributedString("↗ " + reference.alias)
            body.link = link("note", reference.id)
            body.foregroundColor = Ink.tint
            text.replaceSubrange(outer, with: body)
        }
        // 高亮：从后往前处理，前面的位置不会因为删掉标记而错位
        for match in highlight.matches(in: plain(text), range: whole(text)).reversed() {
            guard let outer = range(match.range, in: text), let inner = range(match.range(at: 1), in: text) else { continue }
            var body = AttributedString(text[inner])
            body.backgroundColor = Color.yellow.opacity(0.38)
            text.replaceSubrange(outer, with: body)
        }
        for tag in Tags.ranges(in: plain(text)) {
            guard let range = range(tag, in: text) else { continue }
            text[range].link = link("tag", String(String(text[range].characters).dropFirst()))
            text[range].foregroundColor = Ink.tint
        }
    }

    private static func plain(_ text: AttributedString) -> String { String(text.characters) }
    private static func whole(_ text: AttributedString) -> NSRange {
        let string = plain(text)
        return NSRange(string.startIndex..., in: string)
    }
    private static func range(_ ns: NSRange, in text: AttributedString) -> Range<AttributedString.Index>? {
        let string = plain(text)
        guard let r = Range(ns, in: string) else { return nil }
        let from = string.distance(from: string.startIndex, to: r.lowerBound)
        let count = string.distance(from: r.lowerBound, to: r.upperBound)
        let start = text.index(text.startIndex, offsetByCharacters: from)
        return start..<text.index(start, offsetByCharacters: count)
    }
}

/// 一排放不下就换行的排布。筛选按钮用它：全部看得见，不用横着滑。
struct Flow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, width: proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, point) in zip(subviews, arrange(subviews, width: bounds.width).points) {
            subview.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], size: CGSize) {
        var points: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += row + spacing; row = 0 }     // 这一行放不下：另起一行
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            row = max(row, size.height)
            widest = max(widest, x - spacing)
        }
        return (points, CGSize(width: widest, height: y + row))
    }
}

/// 最多显示 limit 行的文字，并报告「是不是被截断了」。外面据此决定给不给「展开」。
/// 做法：背后藏一份不限行数的同样文字，量两者的高度，不一样就是截断了。
struct ClampedText: View {
    let text: Text
    let limit: Int?                             // nil = 全部显示
    @Binding var cut: Bool
    @State private var full: CGFloat = 0
    @State private var shown: CGFloat = 0

    var body: some View {
        text.lineLimit(limit)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { shown = $0; judge() }
            .background(alignment: .topLeading) {
                text.lineLimit(nil).fixedSize(horizontal: false, vertical: true).hidden()
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { full = $0; judge() }
            }
    }

    private func judge() {
        let now = limit != nil && full > shown + 1
        if now != cut { cut = now }
    }
}


// MARK: - 设置窗口和首次引导共用

/// 本程序的应用图标：系统从应用包里的 Assets.car 按当前外观画好的那张（正式版纸底、开发版和预览深松绿底）。
/// 没装进应用包的调试程序拿到的是系统的通用图标。图标四周自带系统留的边，看起来比 size 小一圈。
struct AppIcon: View {
    var size: CGFloat

    var body: some View {
        Image(nsImage: NSApp.applicationIconImage)
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// 设置窗口和首次引导用的窗：和输入条、浮窗同一种玻璃底，但它是用户主动打开的，会把本程序带到前台、能接键盘
/// （录快捷键、选文件夹都要）。预览模式下同样一律不接键盘。窗口自己不投阴影，卡片用 outerShadow 自己画。
/// 设置和引导摆在哪：整个窗口（连同给阴影留的透明边）落在一块屏幕的可见范围里（系统已扣掉菜单栏和程序坞）。
/// 放得下就在正中略偏上；放不下的那一边贴着可见范围的边，多出来的高度交给内容在窗口里滚（内容按 maxSize 收住自己）。
enum Placement {
    static let lift: CGFloat = 40                       // 比正中高一点，眼睛先落的地方

    static func frame(size: NSSize, in visible: NSRect) -> NSRect {
        let width = min(size.width, visible.width), height = min(size.height, visible.height)
        let x = min(max(visible.midX - width / 2, visible.minX), visible.maxX - width)
        let y = min(max(visible.midY - height / 2 + lift, visible.minY), visible.maxY - height)
        return NSRect(x: x, y: y, width: width, height: height)
    }

    /// 鼠标所在那块屏幕的可见范围；鼠标不在任何屏幕上（刚拔掉外接屏）就用主屏。
    static func screenUnderMouse() -> NSRect {
        let mouse = NSEvent.mouseLocation
        return (NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main)?.visibleFrame ?? .zero
    }
}

final class GlassWindow: NSWindow {
    var onKey: (NSEvent) -> Bool = { _ in false }
    /// 告诉内容这块屏幕最多给多大（整个窗口，含阴影留白）。内容据此收住高度、放不下就在里面滚。
    var fit: (NSSize) -> Void = { _ in }
    private var screens: NSObjectProtocol?

    init(size: NSSize) {
        super.init(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovableByWindowBackground = true          // 内容是 SwiftUI 时这一条不起作用（1.5.1 真鼠标实测输入条拖不动）：由卡片自己发起拖动（dragsWindow）
        isReleasedWhenClosed = false
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        // 开着的时候拔掉外接屏、换分辨率：重新摆进窗口所在（没有就鼠标所在）那块屏幕
        screens = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.isVisible else { return }
            self.place(in: self.screen?.visibleFrame ?? Placement.screenUnderMouse())
        }
    }

    override var canBecomeKey: Bool { !KeyPanel.inert }
    override var canBecomeMain: Bool { !KeyPanel.inert }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, onKey(event) { return }
        super.sendEvent(event)
    }

    /// 摆到鼠标所在屏幕（visible 给了就摆进这一块，预览和单测用），完整可见。preview = true 时不切前台。
    func present(preview: Bool, in visible: NSRect? = nil) {
        place(in: visible ?? Placement.screenUnderMouse())
        if preview { orderFrontRegardless(); return }
        NSApp.activate()
        makeKeyAndOrderFront(nil)
    }

    /// 先让内容按这块屏幕收住大小，再摆位置。不摆到屏幕上也能调（单测）。
    func place(in visible: NSRect) {
        fit(visible.size)
        // 大小直接问内容要：窗口跟着 SwiftUI 改大小是过一会儿才发生的，这时读 frame 还是旧的（实测摆位置用了旧大小）
        let size = contentView?.fittingSize ?? frame.size
        setFrame(Placement.frame(size: size, in: visible), display: isVisible)
    }
}

/// 有字的按钮。平时是淡底的胶囊，悬停加深一档；solid = 墨色实心（一处只放一个，就是「下一步 / 完成」这种主动作）。
struct InkButtonStyle: ButtonStyle {
    var solid = false

    func makeBody(configuration: Configuration) -> some View {
        InkButtonBody(configuration: configuration, solid: solid)
    }

    private struct InkButtonBody: View {
        let configuration: Configuration
        let solid: Bool
        @State private var hovering = false
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            configuration.label
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .padding(.horizontal, 12).frame(height: 26)
                .foregroundStyle(solid ? AnyShapeStyle(Ink.paper) : AnyShapeStyle(.primary))
                .background(fill, in: Capsule())
                .opacity(enabled ? 1 : 0.4)
                .contentShape(Capsule())
                .onHover { hovering = $0 }
        }

        private var fill: Color {
            let lit = hovering || configuration.isPressed
            return solid ? Color.primary.opacity(lit ? 0.75 : 0.88) : (lit ? Ink.lift : Ink.veil)
        }
    }
}

/// 开关：墨色，不用系统的彩色开关。开着是深色的槽，关着是淡底。
struct InkSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 10) {
                configuration.label
                Spacer(minLength: 8)
                Capsule()
                    .fill(configuration.isOn ? Color.primary.opacity(0.78) : Ink.lift)
                    .overlay { if !configuration.isOn { Capsule().strokeBorder(Ink.hairline) } }   // 关着时描一圈：深色底上淡底几乎看不见
                    .frame(width: 32, height: 19)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill(Ink.paper).padding(2.5)
                            .overlay { Circle().strokeBorder(Ink.hairline).padding(2.5) }
                    }
                    .animation(.easeOut(duration: 0.12), value: configuration.isOn)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn ? t("开", "On") : t("关", "Off"))
    }
}

/// 做完一件事的一句回执。成了用绿勾（绿色只给回执），没成用墨色的叹号。浮窗、设置、引导共用。
struct Receipt: View {
    /// 这一句是什么语气，一种一个图标。绿色只留给「做成了」（见 Ink）；别的一律墨色，不然「已取消」「没做成」也像做成了。
    enum Tone: Equatable {
        case done           // 做成了：绿勾
        case failed         // 没做成（缺权限、快捷键占不上、没内容……）：感叹号
        case busy           // 正在做（贴到前台的过程中）：三个点
        case ready          // 备好了、在等你（贴到前台已备好）：剪贴板
        case undone         // 取消了、作废了，东西回到原来的样子：往回的箭头

        var symbol: String {
            switch self {
            case .done: "checkmark.circle.fill"
            case .failed: "exclamationmark.circle.fill"
            case .busy: "ellipsis.circle.fill"
            case .ready: "doc.on.clipboard.fill"
            case .undone: "arrow.uturn.backward.circle.fill"
            }
        }
    }

    let message: String
    var tone: Tone = .done

    init(message: String, tone: Tone = .done) {
        self.message = message
        self.tone = tone
    }

    /// 设置和引导用：只分做没做成。
    init(message: String, failed: Bool) {
        self.init(message: message, tone: failed ? .failed : .done)
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: tone.symbol)
                .foregroundStyle(tone == .done ? AnyShapeStyle(Color.green) : AnyShapeStyle(.secondary))
            Text(message).lineLimit(2)
        }
        .font(.system(size: 11.5, weight: .medium))
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.2), radius: 8, y: 3)
        .transition(.opacity)
        .allowsHitTesting(false)
        .accessibilityLabel(message)
    }
}

/// 快捷键的键帽：一个淡底圆角块里写着组合。
struct Keycap: View {
    let label: String
    var size: CGFloat = 12

    var body: some View {
        Text(label)
            .font(.system(size: size, weight: .medium)).monospacedDigit()
            .padding(.horizontal, size * 0.7).padding(.vertical, size * 0.3)
            .background(Ink.veil, in: RoundedRectangle(cornerRadius: size * 0.5))
            .overlay { RoundedRectangle(cornerRadius: size * 0.5).strokeBorder(Ink.hairline) }
    }
}
