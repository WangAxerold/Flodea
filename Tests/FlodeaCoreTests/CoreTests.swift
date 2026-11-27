// [INPUT]: FlodeaCore 全部公开接口
// [OUTPUT]: 快检：文件格式往返（含修改时间、归档时间只在有值时写 · 老条目照常读写、一字不差）· 目录仓库（含改内容才记修改时间 · 归档文件不搬）· 复制格式 · HTML→Markdown · 换行规则
// [POS]: FlodeaCore 的回归测试；改读写格式后必跑
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import Foundation
import Testing
@testable import FlodeaCore

private func tempStore() -> NoteStore {
    NoteStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("flodea-test-\(UUID().uuidString)"), language: .zh)      // 断言里写的是中文目录名
}

@Suite struct CodecTests {
    let created = NoteID.stamp.date(from: "2026-11-13 15:30:12")!

    @Test func 摘录加我的话_往返不变() {
        let note = Note(id: "20261113-153012-000", thing: "读书笔记", created: created,
                        excerpt: "Use **TOML** as the default.\n\n- a\n- b", words: "这条可以当选题 #选题",
                        source: Source(app: "Claude", title: "配置: 格式对比", url: "https://a.b/c"))
        let text = NoteCodec.encode(note)
        #expect(text.contains("> Use **TOML** as the default.\n>\n> - a"))
        #expect(NoteCodec.decode(text, id: note.id, thing: note.thing) == note)
    }

    @Test func 只有想法_没有摘录() {
        let note = Note(id: "x", thing: "未分组", created: created, words: "多行\n想法")
        let back = NoteCodec.decode(NoteCodec.encode(note), id: "x", thing: "未分组")
        #expect(back == note)
        #expect(!back.isExcerpt)
    }

    @Test func 我的话以引用符开头_不会被读成摘录() {
        let note = Note(id: "x", thing: "未分组", created: created, words: "> 这是我自己写的引用")
        let back = NoteCodec.decode(NoteCodec.encode(note), id: "x", thing: "未分组")
        #expect(back.excerpt.isEmpty)
        #expect(back.words == note.words)
    }

    @Test func 勾掉的时间往返() {
        var note = Note(id: "x", thing: "未分组", created: created, words: "a")
        note.done = NoteID.stamp.date(from: "2026-11-14 09:00:00")
        #expect(NoteCodec.decode(NoteCodec.encode(note), id: "x", thing: "未分组").done == note.done)
    }

    @Test func 修改时间和归档时间往返_只在有值时才写那一行() {
        var note = Note(id: "x", thing: "未分组", created: created, words: "a")
        note.edited = NoteID.stamp.date(from: "2026-11-15 10:00:00")
        note.archived = NoteID.stamp.date(from: "2026-11-16 11:00:00")
        let text = NoteCodec.encode(note)
        #expect(text.contains("\nedited: 2026-11-15 10:00:00\n") && text.contains("\narchived: 2026-11-16 11:00:00\n"))
        #expect(NoteCodec.decode(text, id: "x", thing: "未分组") == note)
        #expect(!NoteCodec.encode(Note(id: "x", thing: "未分组", created: created, words: "a")).contains("edited"))
    }

    @Test func 老条目没有新的两行_照常读_写回去一字不差() {
        let old = "---\ncreated: 2026-11-13 15:30:12\ndone:\napp: Claude\n---\n\n> 摘录\n\n我的话 #选题\n"
        let note = NoteCodec.decode(old, id: "20261113-153012-000", thing: "未分组")
        #expect(note.edited == nil && note.archived == nil && note.time == note.created)
        #expect(NoteCodec.encode(note) == old)
    }

    @Test func 别人手写的文件也能读() {
        let back = NoteCodec.decode("没有 frontmatter 的一句话", id: "20261113-153012-000", thing: "未分组")
        #expect(back.words == "没有 frontmatter 的一句话")
        #expect(back.created == NoteID.file.date(from: "20261113-153012-000"))
    }

    @Test func 标签提取() {
        #expect(Tags.extract(from: "想法 #选题 和 #产品思路，重复 #选题") == ["选题", "产品思路"])
        #expect(Tags.extract(from: "issue #123 和网址 https://a.b/c#top 不算") == [])
    }
}

@Suite struct StoreTests {
    @Test func 新增_列出_新的在前() throws {
        let store = tempStore()
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        try store.add(thing: "读书笔记", words: "旧", now: base)
        try store.add(thing: "读书笔记", words: "新", now: base.addingTimeInterval(5))
        #expect(store.notes(in: "读书笔记").map(\.words) == ["新", "旧"])
        #expect(store.things() == ["未分组", "读书笔记"])
    }

    @Test func 选事的顺序_最近记过的在前_空的事也都在() throws {
        let store = tempStore()
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        for thing in ["旅行", "生活", "AI 工具", "App 设计"] { try store.createThing(thing) }
        try store.add(thing: "生活", words: "前天", now: base)
        try store.add(thing: "未分组", words: "昨天", now: base.addingTimeInterval(86_400))
        try store.add(thing: "App 设计", words: "刚才", now: base.addingTimeInterval(200_000))
        let recent = store.recentThings()
        #expect(Array(recent.prefix(3)) == ["App 设计", "未分组", "生活"])
        #expect(Set(recent) == Set(store.things()) && recent.count == 5)         // 一件不落
    }

    @Test func 同一毫秒两条_不互相覆盖() throws {
        let store = tempStore()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        try store.add(thing: "a", words: "1", now: now)
        try store.add(thing: "a", words: "2", now: now)
        #expect(store.notes(in: "a").count == 2)
    }

    @Test func 移动到另一件事() throws {
        let store = tempStore()
        let note = try store.add(thing: "未分组", words: "x")
        let moved = try store.move(note, to: "周报")
        #expect(store.notes(in: "未分组").isEmpty)
        #expect(store.notes(in: "周报").map(\.id) == [moved.id])
    }

    @Test func 事的名字不能逃出数据目录() throws {
        let store = tempStore()
        let note = try store.add(thing: "../外面/x", words: "x")
        #expect(store.url(of: note).path.hasPrefix(store.root.path))
    }

    @Test func 勾掉再取消_回到没用过_内容不变() throws {
        let store = tempStore()
        let note = try store.add(thing: "a", excerpt: "摘录 **原文**", words: "我的话 #标签", source: Source(app: "Terminal", title: "notes - zsh"))
        try store.update(note) { $0.done = Date() }
        #expect(store.notes(in: "a").first?.isDone == true)
        try store.update(store.notes(in: "a")[0]) { $0.done = nil }
        let back = store.notes(in: "a")[0]
        #expect(!back.isDone)
        #expect(back.excerpt == note.excerpt && back.words == note.words && back.source == note.source)
    }

    @Test func 改内容才记修改时间_勾掉换事归档都不算() throws {
        let store = tempStore()
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let note = try store.add(thing: "a", words: "原话 #旧", now: t0)
        try store.update(note) { $0.done = Date() }                           // 勾掉
        try store.update(store.notes(in: "a")[0]) { $0.done = nil }           // 取消勾掉
        let moved = try store.move(store.notes(in: "a")[0], to: "b")          // 换一件事
        try store.archive(moved, true)
        try store.archive(store.notes(in: "b")[0], false)                     // 归档又放回
        #expect(store.notes(in: "b")[0].edited == nil)
        try store.edit(store.notes(in: "b")[0], now: t0.addingTimeInterval(60)) { $0.words = "原话 #旧" }   // 字没变：不算改
        #expect(store.notes(in: "b")[0].edited == nil)
        let t1 = t0.addingTimeInterval(3600)
        try store.edit(store.notes(in: "b")[0], now: t1) { $0.words = "原话 #新" }       // 标签变了
        #expect(store.notes(in: "b")[0].edited.map { Int($0.timeIntervalSince1970) } == Int(t1.timeIntervalSince1970))
        #expect(store.notes(in: "b")[0].time > store.notes(in: "b")[0].created)
        try store.edit(store.notes(in: "b")[0], now: t1.addingTimeInterval(60)) { $0.words += " ![](../_附件/x-1.png)" }   // 加了一张图
        #expect(store.notes(in: "b")[0].edited.map { Int($0.timeIntervalSince1970) } == Int(t1.timeIntervalSince1970) + 60)
        try store.update(store.notes(in: "b")[0]) { $0.done = Date() }        // 之后再勾掉：修改时间不动
        #expect(store.notes(in: "b")[0].edited.map { Int($0.timeIntervalSince1970) } == Int(t1.timeIntervalSince1970) + 60)
    }

    @Test func 归档_文件不搬图不动_再归档时间不变_放回那一行就没了() throws {
        let store = tempStore()
        let note = try store.add(thing: "a", words: "带图")
        let link = try store.saveAttachment(Data([1, 2, 3]), ext: "png", for: note)
        try store.update(note) { $0.words = "带图 ![](\(link))" }
        let before = store.url(of: note)
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        try store.archive(store.notes(in: "a")[0], true, now: t0)
        try store.archive(store.notes(in: "a")[0], true, now: t0.addingTimeInterval(99))
        let shelved = store.notes(in: "a")[0]
        #expect(shelved.isArchived && store.url(of: shelved) == before)
        #expect(shelved.archived.map { Int($0.timeIntervalSince1970) } == Int(t0.timeIntervalSince1970))
        #expect(FileManager.default.fileExists(atPath: store.attachmentURL(link, of: shelved).path))
        try store.archive(shelved, false)
        #expect(!(try String(contentsOf: before, encoding: .utf8)).contains("archived"))
    }

    @Test func 勾掉后仍在原地() throws {
        let store = tempStore()
        var note = try store.add(thing: "a", words: "x")
        note.done = Date()
        try store.save(note)
        #expect(store.notes(in: "a").first?.isDone == true)
    }
}

@Suite struct CopyTests {
    let now = Date()

    @Test func 编号列表_续行缩进() {
        let notes = [Note(id: "1", thing: "a", created: now, words: "How should migrations work?"),
                     Note(id: "2", thing: "a", created: now, excerpt: "原文", words: "我的话")]
        #expect(CopyFormat.list(notes) == "1. How should migrations work?\n2. > 原文\n\n   我的话")
    }

    @Test func 复制_图片在原位_每条从图1数起_编号列表的续行照样缩进() {
        let a = Note(id: "a", thing: "t", created: now, words: "前 ![](../_附件/a-1.png) 后")
        let b = Note(id: "b", thing: "t", created: now, words: "第一行\n![](../_附件/b-1.png)\n![](../_附件/b-2.png)")
        let resolve: (Note, String) -> String = { _, link in "/d/" + (link as NSString).lastPathComponent }
        #expect(CopyFormat.plain([a, b], language: .zh, resolve: resolve)
                == "前 ![图 1](/d/a-1.png) 后\n\n第一行\n![图 1](/d/b-1.png)\n![图 2](/d/b-2.png)")
        #expect(CopyFormat.list([a, b], language: .zh, resolve: resolve)
                == "1. 前 ![图 1](/d/a-1.png) 后\n2. 第一行\n   ![图 1](/d/b-1.png)\n   ![图 2](/d/b-2.png)")
    }

    @Test func 复制_Ghostex的写法_图在原位写成Image井号N_路径有空格包尖括号() {
        let a = Note(id: "a", thing: "t", created: now, words: "前 ![](../_附件/a-1.png) 后 ![](../_附件/a-2.png)")
        let resolve: (Note, String) -> String = { _, link in "/d d/" + (link as NSString).lastPathComponent }
        #expect(CopyFormat.plain([a], style: .ghostex, resolve: resolve) == "前 [Image #1](</d d/a-1.png>) 后 [Image #2](</d d/a-2.png>)")
        #expect(CopyFormat.list([a], style: .ghostex, resolve: resolve).hasPrefix("1. 前 [Image #1]("))
        #expect(CopyFormat.text(a, language: .zh) { "/x/" + ($0 as NSString).lastPathComponent } == "前 ![图 1](/x/a-1.png) 后 ![图 2](/x/a-2.png)")     // 命令行的写法不变
    }

    @Test func 复制的HTML_字转义_图按原位内嵌_读不到的图写成图N() {
        let a = Note(id: "a", thing: "t", created: now, excerpt: "<原文>", words: "看 ![](x.png) 和 ![](missing.png) 完")
        let html = CopyFormat.html([a], asList: false, language: .zh) { _, link in link == "x.png" ? (Data([1, 2, 3]), "image/png") : nil }
        #expect(html.contains("&gt; &lt;原文&gt;"))
        #expect(html.contains("看 <img src=\"data:image/png;base64,AQID\" alt=\"图 1\""))
        #expect(html.contains("和 图 2 完"))
        #expect(html.contains("<br>"))
    }

    @Test func 贴到前台_拆成字和图_字里留图N_文件名同一个编号() {
        let a = Note(id: "a", thing: "t", created: now, excerpt: "原文", words: "前 ![](../_附件/a-1.png) 中 ![](../_附件/a-2.jpg) 后")
        let resolve: (Note, String) -> String = { _, link in "/d/" + (link as NSString).lastPathComponent }
        #expect(CopyFormat.pasteSteps([a], language: .zh, resolve: resolve) == [
            .text("> 原文\n\n前 [图 1]"), .image(path: "/d/a-1.png", name: "图 1.png"),
            .text(" 中 [图 2]"), .image(path: "/d/a-2.jpg", name: "图 2.jpg"), .text(" 后"),
        ])
        #expect(CopyFormat.pasteSteps([a], language: .en, resolve: resolve)[1] == .image(path: "/d/a-1.png", name: "Image 1.png"))
        #expect(CopyFormat.pasteSteps([a], language: .en, resolve: resolve)[0] == .text("> 原文\n\n前 [Image 1]"))
    }

    @Test func 贴到前台_多条之间空一行_编号连着数_没图的就是一段字_空条目跳过() {
        let a = Note(id: "a", thing: "t", created: now, words: "甲 ![](../_附件/a-1.png)")
        let b = Note(id: "b", thing: "t", created: now, words: "")
        let c = Note(id: "c", thing: "t", created: now, words: "![](../_附件/c-1.png)![](../_附件/c-2.png)乙")
        let d = Note(id: "d", thing: "t", created: now, words: "只有字")
        let steps = CopyFormat.pasteSteps([a, b, c, d], language: .zh) { _, link in "/d/" + (link as NSString).lastPathComponent }
        #expect(steps == [
            .text("甲 [图 1]"), .image(path: "/d/a-1.png", name: "图 1.png"),
            .text("\n\n[图 2]"), .image(path: "/d/c-1.png", name: "图 2.png"),
            .text("[图 3]"), .image(path: "/d/c-2.png", name: "图 3.png"),
            .text("乙\n\n只有字"),
        ])
        #expect(CopyFormat.pasteSteps([d]) { _, l in l } == [.text("只有字")])
        #expect(CopyFormat.pasteSteps([b]) { _, l in l }.isEmpty)
    }

    @Test func 复制_老条目的图在最后_照旧在最后() {
        let old = Note(id: "o", thing: "t", created: now, words: Markup.compose(text: "一段话", images: ["../_附件/o-1.png"]))
        #expect(CopyFormat.text(old, language: .en) { "/d/" + ($0 as NSString).lastPathComponent } == "一段话\n\n![Image 1](/d/o-1.png)")
    }

    @Test func 只有想法时复制出来就是原话() {
        #expect(CopyFormat.plain([Note(id: "1", thing: "a", created: now, words: "直接当 prompt")]) == "直接当 prompt")
    }
}

@Suite struct HTMLTests {
    @Test func 粗体斜体代码链接() {
        let html = #"<meta charset='utf-8'><p>Use <strong>TOML as the default </strong>format, <em>backed</em> by <code>tool.toml</code> and <a href="https://a.b">a schema</a>.</p>"#
        #expect(HTMLToMarkdown.convert(html)
            == "Use **TOML as the default** format, *backed* by `tool.toml` and [a schema](https://a.b).")
    }

    @Test func 段落和列表() {
        let html = "<p>Three things:</p><ol><li>A <code>version</code> field</li><li>A command</li></ol><p>End &amp; done</p>"
        #expect(HTMLToMarkdown.convert(html) == "Three things:\n\n1. A `version` field\n2. A command\n\nEnd & done")
    }

    @Test func 样式写在span上的粗体() {
        let html = #"<span style="font-weight: 700;">Negation.</span><span> The moment</span>"#
        #expect(HTMLToMarkdown.convert(html) == "**Negation.** The moment")
    }

    @Test func 代码块原样保留() {
        let html = "<p>Run:</p><pre><code>tool config check\n  --strict</code></pre>"
        #expect(HTMLToMarkdown.convert(html) == "Run:\n\n```\ntool config check\n  --strict\n```")
    }

    @Test func 空标签和样式块不留痕迹() {
        let html = "<style>p{color:red}</style><b></b><p>正文<!-- 注释 --></p><a href='#'></a>"
        #expect(HTMLToMarkdown.convert(html) == "正文")
    }

    @Test func 中文不加多余空格() {
        #expect(HTMLToMarkdown.convert("<p>这是<strong>重点</strong>内容</p>") == "这是**重点**内容")
    }
}

@Suite struct TypingTests {
    @Test func 普通一行_普通换行() {
        #expect(Typing.newline(after: "一句话") == .plain)
        #expect(Typing.newline(after: "") == .plain)
        #expect(Typing.newline(after: "-不是列表") == .plain)
    }

    @Test func 列表和引用_续上同样的标记() {
        #expect(Typing.newline(after: "- 苹果") == .continueWith("- "))
        #expect(Typing.newline(after: "* 苹果") == .continueWith("* "))
        #expect(Typing.newline(after: "> 引用一句") == .continueWith("> "))
        #expect(Typing.newline(after: "  - 缩进的") == .continueWith("  - "))
    }

    @Test func 编号_自动加一() {
        #expect(Typing.newline(after: "1. 第一") == .continueWith("2. "))
        #expect(Typing.newline(after: "9) 第九") == .continueWith("10) "))
        #expect(Typing.newline(after: "2026 年的事") == .plain)
    }

    @Test func 待办_新一项默认没勾() {
        #expect(Typing.newline(after: "- [x] 做完的") == .continueWith("- [ ] "))
        #expect(Typing.newline(after: "- [ ] 没做的") == .continueWith("- [ ] "))
    }

    @Test func 空的列表项_结束列表() {
        #expect(Typing.newline(after: "- ") == .endList(remove: 2))
        #expect(Typing.newline(after: "  3. ") == .endList(remove: 5))
        #expect(Typing.newline(after: "- [ ] ") == .endList(remove: 6))
    }

    @Test func 列表按钮_多行一起变_再按变回() {
        #expect(Typing.toggleList(["甲", "乙"], ordered: false) == ["- 甲", "- 乙"])
        #expect(Typing.toggleList(["- 甲", "- 乙"], ordered: false) == ["甲", "乙"])
        #expect(Typing.toggleList(["甲", "乙"], ordered: true) == ["1. 甲", "2. 乙"])
        #expect(Typing.toggleList(["1. 甲", "2. 乙"], ordered: true) == ["甲", "乙"])
    }

    @Test func 列表按钮_两种列表之间直接换_空行不动_缩进保留() {
        #expect(Typing.toggleList(["- 甲", "- 乙"], ordered: true) == ["1. 甲", "2. 乙"])
        #expect(Typing.toggleList(["甲", "", "乙"], ordered: true) == ["1. 甲", "", "2. 乙"])
        #expect(Typing.toggleList(["  甲"], ordered: false) == ["  - 甲"])
        #expect(Typing.toggleList([""], ordered: false) == ["- "])
    }

    @Test func 加粗_选中的包上_再按去掉_没选中插一对() {
        let wrap = Typing.toggleWrap(in: "这是重点", selection: NSRange(location: 2, length: 2), marker: "**")
        #expect(wrap == Typing.Edit(replace: NSRange(location: 2, length: 2), with: "**重点**", select: NSRange(location: 4, length: 2)))
        let unwrap = Typing.toggleWrap(in: "这是**重点**", selection: NSRange(location: 4, length: 2), marker: "**")
        #expect(unwrap == Typing.Edit(replace: NSRange(location: 2, length: 6), with: "重点", select: NSRange(location: 2, length: 2)))
        let empty = Typing.toggleWrap(in: "ab", selection: NSRange(location: 1, length: 0), marker: "`")
        #expect(empty == Typing.Edit(replace: NSRange(location: 1, length: 0), with: "``", select: NSRange(location: 2, length: 0)))
    }

    @Test func 斜体不会拆掉粗体的半边() {
        let edit = Typing.toggleWrap(in: "**重点**", selection: NSRange(location: 2, length: 2), marker: "*")
        #expect(edit.with == "*重点*")
    }

    @Test func 正在打标签时认得出前缀() {
        #expect(Typing.tagPrefix(before: "想法 #选") == "选")
        #expect(Typing.tagPrefix(before: "#") == "")
        #expect(Typing.tagPrefix(before: "第一行\n接着 #产品") == "产品")
        #expect(Typing.tagPrefix(before: "网址 a.b/c#top") == nil)
        #expect(Typing.tagPrefix(before: "#选题 之后") == nil)
    }
}

