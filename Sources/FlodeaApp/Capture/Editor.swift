// [INPUT]: FlodeaCore.Typing（换行、列表、成对标记、标签与 @ 前缀的规则）· Tags · Markup · Selection.markdown（剪贴板转 Markdown）
// [OUTPUT]: Editor（SwiftUI 里用的多行编辑器；改完字后单独一次上样式，不动光标；onCommandKey：输入法放行的按键变成编辑命令前先问外面）· EditorTextView（点回来的第一下〔1.10.1：acceptsFirstMouse + claimClick，输入条不是键盘窗口时先拿回键盘、把光标放到点的地方〕· 占位字 · 排版命令〔Format：加粗 斜体 删除线 代码 高亮 列表 编号〕· 标签与引用的补全 · 粘贴〔剪贴板可注入〕和拖入图片 · 图片在文字里〔1.6.0：PictureAttachment 字符，load / markdown 和正文互转，插在光标处、删、重编号、悬停；剪切粘贴拖动带着图走〕）· Styler（边打边上样式）· Suggest / Picture
// [POS]: FlodeaApp/Capture 的文字输入。按键分工：换行与排版归这里，记下 / 换事 / 关闭归 CaptureBar（选事时的按键先过输入法，再经 onCommandKey 交回 CaptureBar），全选粘贴撤销归 KeyPanel
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import Carbon.HIToolbox
import FlodeaCore
import SwiftUI
import UniformTypeIdentifiers

/// 光标所在的位置正在打什么，需要给候选：标签，还是 @ 另一条。带着已经打出的那部分。
enum Suggest: Equatable {
    case tag(String)
    case mention(String)
}

/// 一张要附上的图：原始数据 + 扩展名。
struct Picture {
    let data: Data
    let ext: String

    /// 剪贴板或拖进来的东西里有没有图。图片文件直接读；纯图像数据（比如截图）转成 PNG。
    /// 同时带着文字的不算图（有些程序复制文字时会顺带一张预览图）。
    static func read(from board: NSPasteboard) -> [Picture] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true,
                                                             .urlReadingContentsConformToTypes: [UTType.image.identifier]]
        let files = board.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
        if !files.isEmpty {
            return files.compactMap { url in (try? Data(contentsOf: url)).map { Picture(data: $0, ext: url.pathExtension.isEmpty ? "png" : url.pathExtension) } }
        }
        guard (board.string(forType: .string) ?? "").isEmpty else { return [] }
        if let png = board.data(forType: .png) { return [Picture(data: png, ext: "png")] }
        if let tiff = board.data(forType: .tiff), let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            return [Picture(data: png, ext: "png")]
        }
        return []
    }
}

struct Editor: NSViewRepresentable {
    @Binding var text: String
    @Binding var height: CGFloat
    let focus: Int                                  // 变了 = 请接管键盘，光标放到末尾
    let onReady: (EditorTextView) -> Void           // 把编辑器交给外面，工具栏按钮好调它
    var placeholder = ""
    let onSuggest: (Suggest?) -> Void               // 光标正在一个 #词 或 @词 后面时，报出已打的前缀
    var onPictures: ([Picture]) -> Void = { _ in }  // 粘贴或拖进来了图片
    /// 输入法放过来的按键要变成编辑命令（插入 Tab、换行、移动光标、取消）前先问外面：返回 true = 外面处理了，编辑器不执行。
    /// 选事就靠它：按键先经过输入法（看得到完整的 ⇧Tab，不会当成单按 Shift），再回到选事。
    var onCommandKey: (NSEvent) -> Bool = { _ in false }
    /// 图片（1.6.0）：正文里的 `![](链接)` 在输入框里画成编号胶囊。image 按链接给缩略图；hovered 是鼠标停着的那张（胶囊和缩略图一起亮）。
    var image: (String) -> NSImage? = { _ in nil }
    var hovered: String?
    var onHover: (String?) -> Void = { _ in }

    static let maxLines: CGFloat = 8

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder

        let view = EditorTextView()
        view.delegate = context.coordinator
        view.layoutManager?.delegate = context.coordinator
        view.font = Styler.font
        view.textColor = .labelColor
        view.insertionPointColor = Ink.nsTint          // 光标和选中的底色跟着强调色走，不用系统蓝
        view.selectedTextAttributes = [.backgroundColor: Ink.nsWash]
        view.drawsBackground = false
        view.isRichText = false                     // 只收纯文字，格式一律以 Markdown 标记表达
        view.importsGraphics = false
        view.allowsUndo = true
        view.usesFontPanel = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.isVerticallyResizable = true
        view.autoresizingMask = [.width]
        // 系统的「智能」替换会改掉引号、连字符、拼写，写 prompt 和代码时不能要
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isAutomaticLinkDetectionEnabled = false
        view.isAutomaticDataDetectionEnabled = false
        view.isContinuousSpellCheckingEnabled = false
        view.isGrammarCheckingEnabled = false
        view.smartInsertDeleteEnabled = false
        scroll.documentView = view
        context.coordinator.view = view
        onReady(view)
        view.watchInputSource()
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? EditorTextView else { return }
        context.coordinator.parent = self
        view.placeholder = placeholder
        view.onPictures = onPictures
        view.image = image
        view.onHover = onHover
        view.hovered = hovered
        // 只有「外面」换了内容（切到选事、恢复草稿、开始修改）才往编辑器里写。
        // 不能拿编辑器当前的字去比：输入法组字期间，拼音已经在编辑器里、但还没上屏，
        // 外面的值还是旧的，一比就会把正在拼的字冲掉（中文打不出来就是这个原因）。
        context.coordinator.pull(text, into: view)
        if context.coordinator.focus != focus {
            context.coordinator.focus = focus
            DispatchQueue.main.async {
                view.window?.makeFirstResponder(view)
                view.caretToEnd()
            }
        }
        context.coordinator.measure(view)
    }

    final class Coordinator: NSObject, NSTextViewDelegate, NSLayoutManagerDelegate {
        var parent: Editor
        var focus = -1
        var synced = ""                             // 编辑器和外面最后一次对齐时的内容
        weak var view: EditorTextView?

        init(_ parent: Editor) { self.parent = parent }

        /// 外面的内容变了才写进编辑器；输入法组字期间一律不写。返回是否写了。
        @discardableResult
        func pull(_ text: String, into view: EditorTextView) -> Bool {
            guard text != synced, !view.hasMarkedText() else { return false }
            synced = text
            view.load(text)
            view.caretToEnd()
            view.restartInput()
            return true
        }

        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? EditorTextView else { return }
            Self.restyle(view)
            view.refreshChips()                     // 图的编号按位置重排
            synced = view.markdown                  // 外面拿到的是正文：图写回 `![](链接)`
            parent.text = synced
            measure(view)
        }

        /// 系统把按键换成编辑命令时先问代理。命令本身不看，看触发它的那个按键：
        /// 选事一直按键码走（⇧↓ 和 ↓ 一样），这样和以前在窗口那一层接的时候一个样。
        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            guard let key = (textView as? EditorTextView)?.lastKey else { return false }
            return parent.onCommandKey(key)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let view = notification.object as? EditorTextView, !view.hasMarkedText() else { return }   // 组字期间不打扰输入法
            view.typingAttributes = Styler.base      // 新打的字从普通样式开始，不继承旁边的粗体
            let head = (view.string as NSString).substring(to: view.selectedRange().location)
            let typing = view.selectedRange().length == 0
            let suggest = !typing ? nil : Typing.tagPrefix(before: head).map(Suggest.tag) ?? Typing.mentionPrefix(before: head).map(Suggest.mention)
            DispatchQueue.main.async { self.parent.onSuggest(suggest) }
        }

        /// 字一变就重新上样式：粗体显示成粗体、标签变色……只动外观，不动文字。
        /// 在这次改字做完之后、单独作为一次「只改样式」的编辑来做：
        /// - 不能放进 willProcessEditing：那里给整段换样式，会把这次编辑的范围撑到全文末尾，
        ///   系统按撑大的范围摆光标，在中间打的字一上屏光标就跳到最后（1.4.1 修的就是这个）。
        /// - 也不能放进 didProcessEditing：系统给中文换上能显示的字体那一步在它前面，会被覆盖，中文画不出来。
        /// 单独一次编辑既不改字也不动光标，系统照常在这次编辑里给中文补字体。
        /// 组字期间不动样式，输入法给拼音加的下划线要留着；字上屏时会再来一次。
        static func restyle(_ view: NSTextView) {
            guard !view.hasMarkedText(), let storage = view.textStorage else { return }
            storage.beginEditing()
            Styler.apply(to: storage)
            storage.endEditing()
        }

        /// 排版一变就重算高度。拼音组字时文字不算「改了」，但可能已经折到下一行，
        /// 只在字上屏时才算高度的话，输入框不长高、上一行被顶出视野，候选框也留在原处。
        func layoutManager(_ layoutManager: NSLayoutManager, didCompleteLayoutFor textContainer: NSTextContainer?, atEnd: Bool) {
            guard atEnd, let view else { return }
            measure(view)
        }

        /// 跟着内容长高，超过上限后在里面滚动。
        func measure(_ view: NSTextView) {
            guard let wanted = Self.height(for: view), abs(parent.height - wanted) > 0.5 else { return }
            DispatchQueue.main.async {
                self.parent.height = wanted
                DispatchQueue.main.async {                      // 等界面按新高度摆好
                    view.scrollRangeToVisible(view.selectedRange())
                    view.inputContext?.invalidateCharacterCoordinates()     // 让输入法重新问一次候选框该放哪
                }
            }
        }

        /// 内容需要的高度：至少一行，最多 maxLines 行。
        static func height(for view: NSTextView) -> CGFloat? {
            guard let container = view.textContainer, let layout = view.layoutManager else { return nil }
            layout.ensureLayout(for: container)
            let line = layout.defaultLineHeight(for: Styler.font)
            return min(max(layout.usedRect(for: container).height, line), line * Editor.maxLines)
        }
    }
}

final class EditorTextView: NSTextView {
    var onPictures: ([Picture]) -> Void = { _ in }
    var image: (String) -> NSImage? = { _ in nil }
    var onHover: (String?) -> Void = { _ in }
    var hovered: String? { didSet { if hovered != oldValue { refreshChips() } } }
    var board = NSPasteboard.general                // 粘贴从哪儿取；单测换成自己的，不碰系统剪贴板

    /// 最近一次按下的键。系统把它换成编辑命令时（见 Coordinator 的 doCommandBy）据此知道是哪个键；
    /// 输入法可能晚一点才把键放回来，所以不在 keyDown 结束时清掉。
    private(set) var lastKey: NSEvent?

    override func keyDown(with event: NSEvent) {
        lastKey = event
        super.keyDown(with: event)
    }

    /// 输入条不是键盘窗口时（点过别的 App 回来、输入条因为有没存的字留着），第一下点击也要把光标放到点的地方（1.10.1）。
    /// 系统的做法：窗口不是键盘窗口时，编辑器把这一下当成「只是点回来」，选区原样不动，光标停在上次打字的地方，
    /// 看起来就是「点了第 4 行开头，光标跳回第 3 行第 2 个字后面」。输入条不激活本程序，点一下窗口也不会自己变成键盘窗口。
    /// 所以先接下这一下、把键盘拿回来、光标放到点的地方，再交给系统照常处理（拖选、双击选词照旧）。按着修饰键的点击（⇧ 扩选、⌃ 右键菜单）不动。
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        claimClick(event)
        super.mouseDown(with: event)
    }

    /// 窗口不是键盘窗口时的那一下：把键盘拿回来、光标放到点的地方，返回 true；别的点击不插手（单测直接调它，不走系统的按住跟踪）。
    @discardableResult
    func claimClick(_ event: NSEvent) -> Bool {
        guard let window, !window.isKeyWindow, event.modifierFlags.intersection([.shift, .command, .control, .option]).isEmpty else { return false }
        window.makeKey()
        setSelectedRange(NSRange(location: characterIndexForInsertion(at: convert(event.locationInWindow, from: nil)), length: 0))
        return true
    }

    /// 外面整段换掉内容之后请输入法从头接的次数（单测数它）。
    private(set) var inputRestarts = 0

    /// 请输入法把这个框当成新的，从头接一次（停用再启用输入框的上下文，输入法开一次新的会话）。两种时候做：
    /// - 输入框有键盘时系统换了输入法（inputSourceChanged）：输入条开着时切到搜狗，搜狗有时只接上一半，之后打的拼音由它直接上屏成字母，
    ///   一直到下一次重开会话（30c / 30e，1.9.0 实测：出错的每一次，这个程序都只收到一次「换了输入法」、后面再没有；从头接一次就好）。
    /// - 外面整段换掉了框里的字（进出选事、恢复草稿、开始修改、选定一件事，pull）：内容换了就是另一个框，顺手也让没接好的会话重来。
    /// 键盘不在这个框时不碰输入法；组字期间不做（会冲掉拼音）。
    func restartInput() {
        inputRestarts += 1
        guard let context = inputContext, NSTextInputContext.current === context else { return }
        context.deactivate(); context.activate()                    // 输入框的上下文先停用再启用，输入法开一次新的会话
    }

    /// 系统换输入法的监听（输入框建好时装上，一个框一个）。
    nonisolated(unsafe) private var sourceWatch: NSObjectProtocol?
    private var pendingRestart: DispatchWorkItem?

    func watchInputSource() {
        guard sourceWatch == nil else { return }
        sourceWatch = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.inputSourceChanged() }
        }
    }

    deinit {
        if let sourceWatch { DistributedNotificationCenter.default().removeObserver(sourceWatch) }
    }

    /// 系统换了输入法：等它安顿一下（新输入法的会话要一点时间建起来），没在组字就请输入法从头接一次。连着换几次只做最后一次。
    func inputSourceChanged(after delay: TimeInterval = 0.3) {
        pendingRestart?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.hasMarkedText() else { return }
            self.restartInput()
        }
        pendingRestart = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    func caretToEnd() {
        setSelectedRange(NSRange(location: (string as NSString).length, length: 0))
    }

    // MARK: - 占位字
    // 由输入框自己画，而不是在界面上叠一层：框里只要有字就不画，
    // 输入法还在拼的拼音也算字，所以不会和拼音叠在一起。

    var placeholder = "" { didSet { if placeholder != oldValue { needsDisplay = true } } }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty, !placeholder.isEmpty else { return }
        let origin = NSPoint(x: textContainerInset.width + (textContainer?.lineFragmentPadding ?? 0), y: textContainerInset.height)
        // 系统的三级灰在浅色底上淡得几乎看不见（截图实测），这里自己定深浅
        (placeholder as NSString).draw(at: origin, withAttributes: [.font: Styler.font, .foregroundColor: NSColor.labelColor.withAlphaComponent(0.36)])
    }

    override func didChangeText() {
        super.didChangeText()
        needsDisplay = true                         // 从空到有字、从有字到空，都要整块重画，占位字才会消失 / 出现
    }

    override func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        super.setMarkedText(string, selectedRange: selectedRange, replacementRange: replacementRange)
        needsDisplay = true
    }

    override func unmarkText() {
        super.unmarkText()
        needsDisplay = true
    }

    // MARK: - 图片：粘贴、拖入

    override var acceptableDragTypes: [NSPasteboard.PasteboardType] { super.acceptableDragTypes + [.fileURL, .png, .tiff] }

    /// 拖进来的图插在松手的位置（不是原来光标的位置）。
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let pictures = Picture.read(from: sender.draggingPasteboard)
        guard pictures.isEmpty else {
            setSelectedRange(NSRange(location: characterIndexForInsertion(at: convert(sender.draggingLocation, from: nil)), length: 0))
            onPictures(pictures)
            return true
        }
        return super.performDragOperation(sender)
    }

    // MARK: - 图片在文字里（1.6.0）
    // 一张图 = 文字里的一个字符（PictureAttachment），所以光标停不进去、退格一次整个删掉、撤回能回来、能和文字一起剪切粘贴挪位置。
    // 外面只认正文（Markdown）：markdown 把每张图写回 `![](链接)`，load 反过来。位置就是它在正文里的位置，不另记。

    private var whole: NSRange { NSRange(location: 0, length: textStorage?.length ?? 0) }

    /// 把正文摆进输入框：文字照写，每个 `![](链接)` 换成一个编号胶囊。
    func load(_ markdown: String) {
        textStorage?.setAttributedString(attributed(markdown, keepUnknownFresh: true))
        Editor.Coordinator.restyle(self)
        refreshChips()
    }

    private func attributed(_ markdown: String, keepUnknownFresh: Bool) -> NSAttributedString {
        let out = NSMutableAttributedString()
        for piece in Markup.pieces(in: markdown) {
            switch piece {
            case .text(let part): out.append(NSAttributedString(string: part, attributes: Styler.base))
            case .image(let link):
                let thumb = image(link)
                if FreshLink.isFresh(link), thumb == nil, !keepUnknownFresh { continue }      // 粘过来的是别处已经没有的新图：不留一个空胶囊
                out.append(chip(link, thumb: thumb))
            }
        }
        return out
    }

    private func chip(_ link: String, thumb: NSImage?) -> NSAttributedString {
        let piece = NSMutableAttributedString(attachment: PictureAttachment(link: link, thumb: thumb))
        piece.addAttributes(Styler.base, range: NSRange(location: 0, length: piece.length))
        return piece
    }

    /// 正文：图写回 `![](链接)`。没带图的「对象替换符」（别处粘来的空壳）丢掉。
    var markdown: String { markdown(in: whole) }

    func markdown(in range: NSRange) -> String {
        guard let storage = textStorage, range.length > 0 else { return "" }
        let text = storage.string as NSString
        var out = ""
        storage.enumerateAttribute(.attachment, in: range) { value, run, _ in
            if let picture = value as? PictureAttachment {
                out += String(repeating: Markup.imageLine(picture.link), count: run.length)
            } else {
                out += text.substring(with: run).replacingOccurrences(of: "\u{FFFC}", with: "")
            }
        }
        return out
    }

    /// 输入框里的图，按先后。
    var pictureLinks: [String] {
        var links: [String] = []
        textStorage?.enumerateAttribute(.attachment, in: whole) { value, _, _ in
            if let picture = value as? PictureAttachment { links.append(picture.link) }
        }
        return links
    }

    /// 编号按位置重排、悬停的那张亮起来；只重画变了的胶囊。
    func refreshChips() {
        guard let storage = textStorage else { return }
        var number = 0
        storage.enumerateAttribute(.attachment, in: whole) { value, run, _ in
            guard let picture = value as? PictureAttachment else { return }
            number += 1
            let lit = picture.link == hovered
            if picture.chip.thumb == nil { picture.chip.thumb = image(picture.link) }
            guard picture.chip.number != number || picture.chip.lit != lit else { return }
            let widthChanges = picture.chip.number != number
            picture.chip.number = number
            picture.chip.lit = lit
            if widthChanges { layoutManager?.invalidateLayout(forCharacterRange: run, actualCharacterRange: nil) }
            layoutManager?.invalidateDisplay(forCharacterRange: run)
        }
    }

    /// 在光标处插图（替换选中的字），一次多张按顺序连着插，光标停在最后一张后面。能撤回。
    func insertPictures(_ links: [String]) {
        let range = selectedRange()
        let piece = NSMutableAttributedString()
        links.forEach { piece.append(chip($0, thumb: image($0))) }
        replace(range, with: piece)
    }

    /// 拿掉一张图（缩略图上的叉）：和在字里删掉它的胶囊是同一件事，能撤回。
    func removePicture(_ link: String) {
        var found: NSRange?
        textStorage?.enumerateAttribute(.attachment, in: whole) { value, run, stop in
            if (value as? PictureAttachment)?.link == link { found = run; stop.pointee = true }
        }
        if let found { replace(found, with: NSAttributedString()) }
    }

    /// 改字都走这里：先问能不能改（撤回就是在这一步记下的），改完通知一声，外面跟着更新。光标停在新内容后面。
    private func replace(_ range: NSRange, with piece: NSAttributedString) {
        guard shouldChangeText(in: range, replacementString: piece.string) else { return }
        textStorage?.replaceCharacters(in: range, with: piece)
        didChangeText()
        setSelectedRange(NSRange(location: range.location + piece.length, length: 0))
    }

    /// 排版命令、列表这类「整段换掉」的改法拿的是纯文字，里面的图只剩一个对象替换符：
    /// 换的时候把原来那几张图按顺序放回去，图不会被排版命令弄丢。输入法上屏的字里不会有这个符，照常走系统的路。
    override func insertText(_ string: Any, replacementRange: NSRange) {
        guard let plain = string as? String, plain.contains("\u{FFFC}") else {
            super.insertText(string, replacementRange: replacementRange)
            return
        }
        let range = replacementRange.location == NSNotFound ? selectedRange() : replacementRange
        var pool: [PictureAttachment] = []
        textStorage?.enumerateAttribute(.attachment, in: range) { value, _, _ in
            if let picture = value as? PictureAttachment { pool.append(picture) }
        }
        let piece = NSMutableAttributedString(string: plain, attributes: Styler.base)
        let chars = plain as NSString
        for index in 0..<chars.length where chars.character(at: index) == 0xFFFC && !pool.isEmpty {
            piece.addAttribute(.attachment, value: pool.removeFirst(), range: NSRange(location: index, length: 1))
        }
        replace(range, with: piece)
    }

    // MARK: 剪切、复制、粘贴、拖着挪：图跟着字走

    /// 本程序自己的剪贴板类型：一段正文（图写成 `![](链接)`）。在输入框里剪切粘贴、拖着挪时用它，图原样回来。
    static let fragment = NSPasteboard.PasteboardType("com.axe.flodea.fragment")

    override var writablePasteboardTypes: [NSPasteboard.PasteboardType] { [Self.fragment, .string] }
    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] { [Self.fragment] + super.readablePasteboardTypes }

    override func writeSelection(to pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        let range = selectedRange()
        guard range.length > 0 else { return false }
        switch type {
        case Self.fragment: return pboard.setString(markdown(in: range), forType: Self.fragment)
        case .string:                                           // 贴到别的程序：只给文字（还没存的图在别处打不开）
            return pboard.setString(Markup.pieces(in: markdown(in: range)).map { if case .text(let part) = $0 { part } else { "" } }.joined(), forType: .string)
        default: return super.writeSelection(to: pboard, type: type)
        }
    }

    override func readSelection(from pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        guard type == Self.fragment, let fragment = pboard.string(forType: Self.fragment) else { return super.readSelection(from: pboard, type: type) }
        replace(selectedRange(), with: attributed(fragment, keepUnknownFresh: false))
        return true
    }

    // MARK: 悬停：鼠标停在胶囊上，它和下面对应的缩略图一起亮

    private var hoverArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if hoverArea == nil {
            let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
            addTrackingArea(area)
            hoverArea = area
        }
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        onHover(pictureLink(at: convert(event.locationInWindow, from: nil)))
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onHover(nil)
    }

    /// 某一点上是不是一张图的胶囊。
    func pictureLink(at point: NSPoint) -> String? {
        guard let layout = layoutManager, let container = textContainer, let storage = textStorage, storage.length > 0 else { return nil }
        let p = NSPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
        let glyph = layout.glyphIndex(for: p, in: container, fractionOfDistanceThroughGlyph: nil)
        guard layout.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container).contains(p) else { return nil }
        let index = layout.characterIndexForGlyph(at: glyph)
        guard index < storage.length else { return nil }
        return (storage.attribute(.attachment, at: index, effectiveRange: nil) as? PictureAttachment)?.link
    }

    // MARK: - 换行与粘贴

    /// 换行：列表、引用、编号、待办自动续上；空项再换行就结束列表。
    override func insertNewline(_ sender: Any?) {
        let text = string as NSString
        let caret = selectedRange().location
        let lineStart = text.lineRange(for: NSRange(location: caret, length: 0)).location
        let head = text.substring(with: NSRange(location: lineStart, length: caret - lineStart))
        switch Typing.newline(after: head) {
        case .plain: insertText("\n", replacementRange: selectedRange())
        case .continueWith(let prefix): insertText("\n" + prefix, replacementRange: selectedRange())
        case .endList(let remove): insertText("", replacementRange: NSRange(location: caret - remove, length: remove))
        }
    }

    /// ⌥↩ 和 ⇧↩ 一样，都是换行。
    override func insertNewlineIgnoringFieldEditor(_ sender: Any?) { insertNewline(sender) }

    /// 粘贴：输入框里剪下的一段（连图）原样回来；图片插在光标处；带格式的内容转成 Markdown；纯文字原样。
    override func paste(_ sender: Any?) {
        if board.availableType(from: [Self.fragment]) != nil { _ = readSelection(from: board, type: Self.fragment); return }
        let pictures = Picture.read(from: board)
        guard pictures.isEmpty else { onPictures(pictures); return }
        guard let text = Selection.markdown(on: board), !text.isEmpty else { return }
        insertText(text, replacementRange: selectedRange())
    }

    // MARK: - 排版命令（工具栏按钮和快捷键共用）

    enum Format: CaseIterable {
        case bold, italic, strike, code, highlight, bullets, numbers

        var marker: String? {
            switch self {
            case .bold: return "**"
            case .italic: return "*"
            case .strike: return "~~"
            case .code: return "`"
            case .highlight: return "=="
            case .bullets, .numbers: return nil
            }
        }

        /// 快捷键：⌘B · ⌘I · ⇧⌘X · ⌘E · ⌃⌘H · ⇧⌘8 · ⇧⌘7
        /// 高亮不用惯例的 ⇧⌘H：实测它在本机被别的程序全局占用，送不到这里（⇧⌘C 同理）。
        var key: (code: UInt16, flags: NSEvent.ModifierFlags) {
            switch self {
            case .bold: return (11, .command)
            case .italic: return (34, .command)
            case .strike: return (7, [.command, .shift])
            case .code: return (14, .command)
            case .highlight: return (4, [.command, .control])
            case .bullets: return (28, [.command, .shift])
            case .numbers: return (26, [.command, .shift])
            }
        }
    }

    func apply(_ format: Format) {
        if let marker = format.marker {
            let edit = Typing.toggleWrap(in: string, selection: selectedRange(), marker: marker)
            insertText(edit.with, replacementRange: edit.replace)
            setSelectedRange(edit.select)
        } else {
            toggleList(ordered: format == .numbers)
        }
    }

    /// 按下的是不是某个排版快捷键；是就执行。
    func format(code: UInt16, flags: NSEvent.ModifierFlags) -> Bool {
        guard let format = Format.allCases.first(where: { $0.key.code == code && $0.key.flags == flags }) else { return false }
        apply(format)
        return true
    }

    private func toggleList(ordered: Bool) {
        let text = string as NSString
        var lines = text.lineRange(for: selectedRange())
        if lines.length > 0, text.substring(with: lines).hasSuffix("\n") { lines.length -= 1 }     // 不带走末尾的换行
        let changed = Typing.toggleList(text.substring(with: lines).components(separatedBy: "\n"), ordered: ordered)
            .joined(separator: "\n")
        insertText(changed, replacementRange: lines)
        setSelectedRange(NSRange(location: lines.location + (changed as NSString).length, length: 0))
    }

    // MARK: - 标签

    /// 工具栏的 # 按钮：插入一个 #，前面不是空白就补一个空格。
    func insertTag() {
        let caret = selectedRange().location
        let needsSpace = caret > 0 && !(string as NSString).substring(with: NSRange(location: caret - 1, length: 1))
            .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        insertText((needsSpace ? " #" : "#"), replacementRange: selectedRange())
    }

    /// 选了一个已有的标签：把已经打出的 #前缀 换成完整的 #标签，后面带一个空格。
    func acceptTag(_ tag: String, replacing prefix: String) {
        replaceTyped(prefix, with: "#\(tag) ")
    }

    /// 工具栏的 @ 按钮：插入一个 @，随后列出可引用的条目。
    func insertMention() {
        let caret = selectedRange().location
        let needsSpace = caret > 0 && !(string as NSString).substring(with: NSRange(location: caret - 1, length: 1))
            .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        insertText((needsSpace ? " @" : "@"), replacementRange: selectedRange())
    }

    /// 选了要引用的那一条：把已经打出的 @前缀 换成指向它的链接。
    func acceptReference(_ link: String, replacing prefix: String) {
        replaceTyped(prefix, with: link + " ")
    }

    /// 把光标前「一个触发符 + 已打的前缀」换成补全的结果。
    private func replaceTyped(_ prefix: String, with completion: String) {
        let caret = selectedRange().location
        let typed = (prefix as NSString).length + 1
        guard caret >= typed else { return }
        insertText(completion, replacementRange: NSRange(location: caret - typed, length: typed))
    }
}

/// 边打边上样式。只改外观（字体、颜色、底色），文字和标记原样留着，存下来的仍是纯 Markdown。
enum Styler {
    static let font = NSFont.systemFont(ofSize: 15)
    static let base: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.labelColor]

    private static let dim = NSColor.tertiaryLabelColor
    private static func regex(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: .anchorsMatchLines)
    }
    /// (样式, 标记长度, 内文属性)。标记本身一律变淡。
    private static let inline: [(NSRegularExpression, Int, [NSAttributedString.Key: Any])] = [
        (regex(#"\*\*[^*\n]+\*\*"#), 2, [.font: NSFont.boldSystemFont(ofSize: 15)]),
        (regex(#"(?<![*\w])\*[^*\n]+\*(?![*\w])"#), 1, [.obliqueness: 0.18]),
        (regex(#"~~[^~\n]+~~"#), 2, [.strikethroughStyle: NSUnderlineStyle.single.rawValue]),
        (regex(#"`[^`\n]+`"#), 1, [.font: NSFont.monospacedSystemFont(ofSize: 13.5, weight: .regular),
                                   .backgroundColor: NSColor.quaternaryLabelColor]),
        (regex(#"==[^=\n]+=="#), 2, [.backgroundColor: NSColor.systemYellow.withAlphaComponent(0.38)]),
    ]
    private static let listMarker = regex(#"^[ \t]*(?:- \[[ x]\]|[-*+>]|\d+[.)])(?= )"#)

    static func apply(to storage: NSTextStorage) {
        let text = storage.string
        let whole = NSRange(location: 0, length: storage.length)
        var pictures: [(NSRange, Any)] = []                 // 图（编号胶囊）是挂在字符上的附件：重设样式前记下，设完放回
        storage.enumerateAttribute(.attachment, in: whole) { value, run, _ in if let value { pictures.append((run, value)) } }
        storage.setAttributes(base, range: whole)
        for (run, value) in pictures { storage.addAttribute(.attachment, value: value, range: run) }
        for (pattern, size, attributes) in inline {
            for match in pattern.matches(in: text, range: whole) {
                let range = match.range
                storage.addAttributes(attributes, range: NSRange(location: range.location + size, length: range.length - size * 2))
                storage.addAttribute(.foregroundColor, value: dim, range: NSRange(location: range.location, length: size))
                storage.addAttribute(.foregroundColor, value: dim, range: NSRange(location: NSMaxRange(range) - size, length: size))
            }
        }
        for range in Tags.ranges(in: text) {
            storage.addAttribute(.foregroundColor, value: Ink.nsTint, range: range)
        }
        // 引用另一条：条目名和括号变淡，显示的字上色
        for reference in Markup.references(in: text) {
            storage.addAttribute(.foregroundColor, value: dim, range: reference.range)
            let shown = (reference.alias as NSString).length
            if shown + 2 <= reference.range.length, (text as NSString).substring(with: reference.range).contains("|") {
                storage.addAttribute(.foregroundColor, value: Ink.nsTint,
                                     range: NSRange(location: NSMaxRange(reference.range) - 2 - shown, length: shown))
            }
        }
        for match in listMarker.matches(in: text, range: whole) {
            storage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: match.range)
        }
    }
}
