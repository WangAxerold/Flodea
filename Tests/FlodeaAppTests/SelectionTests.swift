// [INPUT]: FlodeaApp 的 WholeLine（纯函数，不碰剪贴板、不发按键）
// [OUTPUT]: 「没选中时被复制的整行」怎么认的回归测试：VS Code 一系的标记照办（没选中 → 不当 · 选中了 → 当，剪贴板类型照实测）· 前台报了选区就信 · 纯文字正好一行带换行不当摘录 · 带格式的、多行的、不带换行的照常当摘录（含已知认不出来的那一类）· 来源网址只记 http / https / file
// [POS]: 抓取判定的快检；真按键下各家 App 放进剪贴板的到底是什么、辅助功能报不报选区，要真实按键实测
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import Foundation
import Testing
@testable import FlodeaApp

/// 按 Chromium 的打包方式（base::Pickle）摆一份自定义剪贴板数据：
/// 4 字节总长 + 4 字节项数，每项是「类型」「内容」两个 UTF-16 字符串，各带 4 字节长度、补齐到 4 字节。
private func chromiumCustomData(_ entries: [(String, String)]) -> Data {
    var body = Data()
    func u32(_ n: Int) { withUnsafeBytes(of: UInt32(n).littleEndian) { body.append(contentsOf: $0) } }
    func string16(_ s: String) {
        let units = Array(s.utf16)
        u32(units.count)
        units.forEach { unit in withUnsafeBytes(of: unit.littleEndian) { body.append(contentsOf: $0) } }
        if body.count % 4 != 0 { body.append(contentsOf: [UInt8](repeating: 0, count: 4 - body.count % 4)) }
    }
    u32(entries.count)
    entries.forEach { string16($0.0); string16($0.1) }
    var data = Data()
    withUnsafeBytes(of: UInt32(body.count).littleEndian) { data.append(contentsOf: $0) }
    return data + body
}

private func vscode(empty: Bool) -> Data {
    chromiumCustomData([("vscode-editor-data", #"{"version":1,"id":"a1b2","isFromEmptySelection":\#(empty),"isBlock":false,"multicursorText":null,"mode":"markdown"}"#)])
}

private let plainOnly = ["public.utf8-plain-text", "NSStringPboardType"]
/// VS Code 1.145.2 和 Cursor 3.23.12 真按 ⌘C 时剪贴板上的类型（1.4.2 实测日志原样）：没有 HTML，选中了和没选中都是这五种
private let editorTypes = ["public.utf8-plain-text", "NSStringPboardType",
                           "org.chromium.internal.source-rfh-token", "org.chromium.web-custom-data", "org.chromium.source-url"]
/// Chrome 里选一段网页时的类型（带 HTML）
private let chromiumTypes = ["public.html", "Apple HTML pasteboard type", "public.utf8-plain-text", "NSStringPboardType",
                             "org.chromium.internal.source-rfh-token", "org.chromium.web-custom-data", "org.chromium.source-url"]

@Test func vscodeMarksEmptySelection() {
    // VS Code 没选中时复制整行（实测：前台报的选区 0 字）
    #expect(WholeLine.reason(plain: "alpha line one\n", types: editorTypes, custom: vscode(empty: true), selected: 0) == .editorSays)
    // 文件最后一行没有换行：VS Code 复制时自己补上换行，形状认不出也没关系，标记照样认
    #expect(WholeLine.reason(plain: "let x = 1", types: editorTypes, custom: vscode(empty: true), selected: nil) == .editorSays)
    // 别的编辑器里带了语法高亮的 HTML 也一样
    #expect(WholeLine.reason(plain: "| 1114 | 决定 25 |\n", types: chromiumTypes, custom: vscode(empty: true), selected: nil) == .editorSays)
    // 标记来自这一次复制本身，比辅助功能报的选区更可信
    #expect(WholeLine.reason(plain: "let x = 1\n", types: editorTypes, custom: vscode(empty: true), selected: 9) == .editorSays)
}

@Test func vscodeRealSelectionIsKept() {
    // 在 VS Code 里真选中了一整行连换行：没有 HTML、辅助功能报 0，样子和没选中时一样；标记说选中了，就当摘录（1.4.3 以前漏抓）
    #expect(WholeLine.reason(plain: "let x = 1\n", types: editorTypes, custom: vscode(empty: false), selected: 0) == nil)
    #expect(WholeLine.reason(plain: "let x = 1\n", types: editorTypes, custom: vscode(empty: false), selected: nil) == nil)
    // 选中半行（实测「alpha」）
    #expect(WholeLine.reason(plain: "alpha", types: editorTypes, custom: vscode(empty: false), selected: 0) == nil)
    #expect(WholeLine.editorMark(vscode(empty: false)) == false)
    #expect(WholeLine.editorMark(vscode(empty: true)) == true)
}

@Test func markerAlsoReadAsUTF8() {
    let raw = Data(#"{"version":1,"isFromEmptySelection":true}"#.utf8)
    #expect(WholeLine.reason(plain: "a\n", types: chromiumTypes, custom: raw, selected: nil) == .editorSays)
    // 别的网页写的自定义数据里没有这一句：不受影响
    let other = chromiumCustomData([("text/x-moz-url", "https://example.com")])
    #expect(WholeLine.reason(plain: "一句话", types: chromiumTypes, custom: other, selected: nil) == nil)
    // 长度不齐的数据不出错
    #expect(WholeLine.reason(plain: "一句话", types: chromiumTypes, custom: Data([1, 2, 3]), selected: nil) == nil)
    // 有自定义数据、但没有 VS Code 的标记：照后面的规则走（纯文字一行带换行 → 不当）
    #expect(WholeLine.reason(plain: "一句话\n", types: plainOnly, custom: other, selected: nil) == .lineShape)
    #expect(WholeLine.editorMark(other) == nil)
}

@Test func onlyPageAndFileURLsAreKept() {
    // 网页和本地文件的地址照记
    #expect(Selection.pageURL("https://example.com/a?b=1") == "https://example.com/a?b=1")
    #expect(Selection.pageURL("http://localhost:8080/") == "http://localhost:8080/")
    #expect(Selection.pageURL("file:///private/tmp/e2e-sample.html") == "file:///private/tmp/e2e-sample.html")
    // VS Code / Cursor 写的是它自己的界面文件（1.4.2 实测原样），不记
    #expect(Selection.pageURL("vscode-file://vscode-app/Applications/Visual%20Studio%20Code.app/Contents/Resources/app/out/vs/code/electron-browser/workbench/workbench.html") == "")
    #expect(Selection.pageURL("chrome://settings/") == "")
    #expect(Selection.pageURL("") == "")
}

@Test func plainSingleLineWithNewlineIsDropped() {
    // Ghostex 的输入框：只给纯文字、一行带换行、辅助功能里看不到输入框
    let line = "我提出这个问题要的不仅仅是修复这次问题。\n"
    #expect(WholeLine.reason(plain: line, types: plainOnly, custom: nil, selected: nil) == .lineShape)
    #expect(WholeLine.reason(plain: line, types: plainOnly, custom: nil, selected: 0) == .lineShape)
    #expect(WholeLine.reason(plain: "一行\r\n", types: plainOnly, custom: nil, selected: nil) == .lineShape)
    // 前台 App 自己报了有选区：相信它，照常当摘录
    #expect(WholeLine.reason(plain: line, types: plainOnly, custom: nil, selected: line.count) == nil)
}

@Test func otherShapesAreKept() {
    // 两行以上、不带换行的一行、带格式的一行：都当摘录
    #expect(WholeLine.reason(plain: "第一行\n第二行\n", types: plainOnly, custom: nil, selected: nil) == nil)
    #expect(WholeLine.reason(plain: "第一行\n第二行", types: plainOnly, custom: nil, selected: nil) == nil)
    #expect(WholeLine.reason(plain: "一句话", types: plainOnly, custom: nil, selected: nil) == nil)
    #expect(WholeLine.reason(plain: "网页里三击选中的一段\n", types: ["public.html", "public.utf8-plain-text"], custom: nil, selected: nil) == nil)
    #expect(WholeLine.reason(plain: "文本编辑里选中的一行\n", types: ["public.rtf", "public.utf8-plain-text"], custom: nil, selected: nil) == nil)
    // 已知认不出来的一类：CodeMirror 6 系（Obsidian 等）没选中时复制的整行只有纯文字、末尾不带换行，
    // 和真选中一句话长得一样，这里照常当摘录（宁可放过，不把真选中的一句话都拦下）
    #expect(WholeLine.reason(plain: "Obsidian 里光标所在的那一行", types: plainOnly, custom: nil, selected: nil) == nil)
}

@Test func oneLineShape() {
    #expect(WholeLine.oneLine("a\n"))
    #expect(WholeLine.oneLine("a\r\n"))
    #expect(!WholeLine.oneLine("a"))
    #expect(!WholeLine.oneLine("\n"))
    #expect(!WholeLine.oneLine("a\n\n"))
    #expect(!WholeLine.oneLine("a\nb\n"))
    #expect(!WholeLine.oneLine(""))
}
