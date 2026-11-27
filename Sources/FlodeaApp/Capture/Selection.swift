// [INPUT]: FlodeaCore.HTMLToMarkdown / Source；系统剪贴板与辅助功能接口
// [OUTPUT]: Selection.grab（取前台 App 的选中文字，恢复剪贴板；没选中被复制的整行不当摘录）· pageURL（来源网址只留 http / https / file）· WholeLine（判断这一次是不是没选中时复制的整行，纯函数；VS Code 一系的标记两个方向都照办）· markdown(on:)（剪贴板内容转 Markdown，抓取和粘贴共用）· frontSource（来源 App 与窗口标题）· Log（写这一份自己的日志）
// [POS]: FlodeaApp/Capture 的抓取环节；格式转换在 FlodeaCore，这里只管和系统打交道
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import FlodeaCore

struct Grabbed {
    var markdown: String
    var url: String
}

enum Selection {
    private static let chromiumURL = NSPasteboard.PasteboardType("org.chromium.source-url")

    /// 前台 App 的名字和当前窗口标题。浮窗不抢前台，所以前台始终是用户正在用的那个 App。
    static func frontSource() -> Source {
        guard let app = NSWorkspace.shared.frontmostApplication else { return Source() }
        var window: CFTypeRef?
        var title: CFTypeRef?
        let element = AXUIElementCreateApplication(app.processIdentifier)
        if AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &window) == .success,
           let window, CFGetTypeID(window) == AXUIElementGetTypeID() {
            AXUIElementCopyAttributeValue(window as! AXUIElement, kAXTitleAttribute as CFString, &title)
        }
        return Source(app: app.localizedName ?? "", title: (title as? String) ?? "")
    }

    /// 合成一次 ⌘C，剪贴板变了就是有选区；读完把剪贴板恢复原样。没有选区回调 nil。
    /// 有些编辑器（VS Code、Cursor、Ghostex 的输入框）没选中时按 ⌘C 会复制光标所在的整行，由 WholeLine 认出来，也回调 nil。
    /// 快捷键带着 Shift，要等手松开再发，否则前台 App 收到的是 ⇧⌘C。最多等一秒。
    static func grab(_ done: @escaping (Grabbed?) -> Void) {
        wait(until: { CGEventSource.flagsState(.combinedSessionState).isDisjoint(with: held) }, tries: 50) { _ in
            copyAndRead(done)
        }
    }

    private static let held: CGEventFlags = [.maskShift, .maskCommand, .maskAlternate, .maskControl]

    private static func copyAndRead(_ done: @escaping (Grabbed?) -> Void) {
        let board = NSPasteboard.general
        let saved = snapshot(board)
        let before = board.changeCount
        let reported = reportedSelection()                  // 先问，⌘C 之后有的 App 会动选区
        postCopy()
        wait(until: { board.changeCount != before }, tries: 15) { changed in
            guard changed else { Log.write("抓取：剪贴板未变化，视为没有选区"); done(nil); return }
            let text = (markdown(on: board) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let url = pageURL(board.string(forType: chromiumURL) ?? "")
            let raw = board.string(forType: .string) ?? ""
            let types = board.types ?? []
            let reason = WholeLine.reason(plain: raw, types: types.map(\.rawValue),
                                          custom: board.data(forType: WholeLine.customData), selected: reported)
            Log.write("抓取：类型 \(types.map(\.rawValue)) · 得到 \(text.count) 字 · 原文 \(raw.split(separator: "\n", omittingEmptySubsequences: false).count) 行 · 末尾\(raw.last?.isNewline == true ? "有" : "无")换行 · 前台报的选区 \(reported.map { "\($0) 字" } ?? "问不到") · \(reason.map { "不当摘录：\($0.rawValue)" } ?? "当摘录")")
            restore(board, saved)
            done(text.isEmpty || reason != nil ? nil : Grabbed(markdown: text, url: url))
        }
    }

    /// 摘录的来源网址只记网页和本地文件（http、https、file）。Chromium 系的程序都会写 source-url，
    /// VS Code、Cursor 这类编辑器写的是它自己的界面文件（vscode-file://…/workbench.html），对用户没有意义，不记。
    static func pageURL(_ raw: String) -> String {
        let scheme = URL(string: raw)?.scheme?.lowercased() ?? ""
        return ["http", "https", "file"].contains(scheme) ? raw : ""
    }

    /// 发 ⌘C 之前，前台 App 自己说选中了几个字；问不到（没有焦点元素、不报选区、超时）是 nil。
    /// 只读，不改前台 App 的任何属性：给 Electron 程序打开辅助功能（AXManualAccessibility）能看到更多，
    /// 但 VS Code 会因此切进读屏模式，用户的编辑器跟着变样，不做。
    private static func reportedSelection() -> Int? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.2)        // 卡住的 App 不拖住输入条
        var focused: CFTypeRef?
        var range: CFTypeRef?
        var value = CFRange()
        guard AXUIElementCopyAttributeValue(element, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let field = focused as! AXUIElement
        AXUIElementSetMessagingTimeout(field, 0.2)
        guard AXUIElementCopyAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, &range) == .success,
              let range, CFGetTypeID(range) == AXValueGetTypeID(),
              AXValueGetValue(range as! AXValue, .cfRange, &value) else { return nil }
        return value.length
    }

    /// 剪贴板里的内容转成 Markdown：网页的 HTML、原生 App 的 RTF 都认，纯文字原样。抓取和粘贴共用。
    static func markdown(on board: NSPasteboard) -> String? {
        let plain = board.string(forType: .string)
        guard let rich = board.string(forType: .html) ?? richTextAsHTML(board) else { return plain }
        let converted = HTMLToMarkdown.convert(rich)
        // 转换结果比纯文本短一半以上，说明结构没认出来，退回纯文本保证一字不丢
        return converted.count * 2 >= (plain ?? "").count ? converted : plain
    }

    /// 原生 App（文本编辑、备忘录、邮件…）复制出来的是 RTF 而不是 HTML：先转成 HTML，再走同一条转换。
    private static func richTextAsHTML(_ board: NSPasteboard) -> String? {
        guard let data = board.data(forType: .rtf),
              let rich = NSAttributedString(rtf: data, documentAttributes: nil),
              let html = try? rich.data(from: NSRange(location: 0, length: rich.length),
                                        documentAttributes: [.documentType: NSAttributedString.DocumentType.html]) else { return nil }
        return String(data: html, encoding: .utf8)
    }

    private static func postCopy() {
        let source = CGEventSource(stateID: .privateState)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: 8, keyDown: down)     // 8 = C
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }
    }

    private static func wait(until ready: @escaping () -> Bool, tries: Int, _ done: @escaping (Bool) -> Void) {
        if ready() { done(true); return }
        guard tries > 0 else { done(false); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { wait(until: ready, tries: tries - 1, done) }
    }

    private static func snapshot(_ board: NSPasteboard) -> [[NSPasteboard.PasteboardType: Data]] {
        (board.pasteboardItems ?? []).map { item in
            Dictionary(uniqueKeysWithValues: item.types.compactMap { type in item.data(forType: type).map { (type, $0) } })
        }
    }

    private static func restore(_ board: NSPasteboard, _ saved: [[NSPasteboard.PasteboardType: Data]]) {
        board.clearContents()
        let items = saved.map { entry -> NSPasteboardItem in
            let item = NSPasteboardItem()
            entry.forEach { item.setData($1, forType: $0) }
            return item
        }
        if !items.isEmpty { board.writeObjects(items) }
    }
}

/// 剪贴板变了以后判断：这一次是不是「没选中，前台 App 把光标所在的整行复制了」。纯函数，单测直接喂。
/// 宁可漏抓一行真选中的，也不把没选中的整行塞给用户：拿不准就不当摘录，输入条照常打开、是空的。
enum WholeLine {
    enum Reason: String {
        case editorSays = "编辑器标明这是没选中时复制的整行"
        case lineShape = "只有纯文字、正好一行带换行，前台 App 又没报选区"
    }

    /// Chromium 系（VS Code、Cursor 等 Electron 程序和浏览器）把网页自定义的剪贴板类型打包放在这一项里。
    static let customData = NSPasteboard.PasteboardType("org.chromium.web-custom-data")
    /// 有格式的内容只有真选中才会有（浏览器选一段带 HTML，原生 App 带 RTF）；没选中复制整行的编辑器只给纯文字。
    private static let rich: Set<String> = ["public.html", "public.rtf", "public.rtfd", "com.apple.flat-rtfd", "com.apple.webarchive"]
    /// VS Code 和它的分支复制时都写 `vscode-editor-data`，里面这一项说这次复制是不是没选中（JSON.stringify，没有空格）。
    private static let marker = #""isFromEmptySelection":"#

    /// 依次：编辑器自己标明了，照它说的办（没选中 → 不当，选中了 → 当）；前台报了有选区 → 当；纯文字正好一行带换行 → 不当；其余 → 当。
    /// 标明选中了就不再看形状：VS Code 复制时不带 HTML、辅助功能也报不出选区（1.4.2 实测报 0），
    /// 真选中一整行连换行的样子和没选中时一模一样，只有这个标记分得开（1.4.3 以前会漏抓）。
    static func reason(plain: String, types: [String], custom: Data?, selected: Int?) -> Reason? {
        if let custom, let empty = editorMark(custom) { return empty ? .editorSays : nil }
        if (selected ?? 0) > 0 { return nil }
        return types.contains(where: rich.contains) || !oneLine(plain) ? nil : .lineShape
    }

    /// 编辑器的标记：true = 没选中时复制的，false = 选中了，nil = 没有这个标记（不是 VS Code 一系，或认不出）。
    /// Chromium 里字符串是 UTF-16 存的；按字节找，不管外面怎么打包。UTF-8 也认，万一哪一版直接存原文。
    static func editorMark(_ data: Data) -> Bool? {
        for value in [true, false] {
            let phrase = marker + String(value)
            if [phrase.data(using: .utf16LittleEndian), phrase.data(using: .utf8)].contains(where: { $0.map { data.range(of: $0) != nil } ?? false }) {
                return value
            }
        }
        return nil
    }

    /// 正好一行、末尾一个换行（\n 或 \r\n）：编辑器整行复制的样子。
    static func oneLine(_ text: String) -> Bool {
        guard text.last?.isNewline == true else { return false }
        let body = text.dropLast()
        return !body.isEmpty && !body.contains(where: \.isNewline)
    }
}

/// 运行记录：~/Library/Logs/Flodea.log（开发版是 Flodea Dev.log，位置由 Config 定），排查抓取问题用。
enum Log {
    private static let url = Config.logFile()
    private static let stamp: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "MM-dd HH:mm:ss.SSS"; return f
    }()

    static func write(_ message: String) {
        let line = Data("\(stamp.string(from: Date())) \(message)\n".utf8)
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile(); handle.write(line); try? handle.close()
        } else {
            try? line.write(to: url)
        }
    }
}
