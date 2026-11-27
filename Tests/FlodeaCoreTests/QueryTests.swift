// [INPUT]: FlodeaCore 的 Query / Markup / NoteStore 的图片存取 / Typing.mentionPrefix
// [OUTPUT]: 快检：默认不分组新的在前 · 筛选的每个条件与组合 · 四种分组 · 排序 · 改过的按修改时间（排序、按日期分组、按时间筛）· 用过的排到最后开 / 关 · 已归档不进平时的列表和搜索 · 清除筛选留着分组排序 · 图片与引用的读写 · 图片随条目进废纸篓
// [POS]: FlodeaCore 的回归测试之二（检索与内嵌物）；文件格式等在 CoreTests
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import Foundation
import Testing
@testable import FlodeaCore

private let calendar = Calendar(identifier: .gregorian)
private let now = NoteID.stamp.date(from: "2026-11-14 12:00:00")!
private func note(_ id: String, _ thing: String, _ words: String, excerpt: String = "", done: Bool = false) -> Note {
    Note(id: id, thing: thing, created: NoteID.file.date(from: id)!, done: done ? now : nil, excerpt: excerpt, words: words)
}
private let notes = [
    note("20261114-090000-000", "读书笔记", "今天的想法 #选题"),
    note("20261113-200000-000", "读书笔记", "昨天的想法 #选题 #产品", done: true),
    note("20261110-100000-000", "周报", "四天前", excerpt: "一段摘录"),
    note("20261101-100000-000", "周报", "两周前 ![](../_附件/20261101-100000-000-1.png)"),
    note("20260901-100000-000", "未分组", "很久以前 #产品"),
]
private func ids(_ sections: [NoteGroup]) -> [[String]] { sections.map { ($0.open + $0.done).map { String($0.id.prefix(8)) } } }

@Suite struct QueryFilterTests {
    @Test func 默认_不分组_新的在前_用过的排到最后() {
        #expect(Query().grouping == .none && Query().sort == .newest)
        let sections = Query().sections(of: notes, now: now, calendar: calendar)
        #expect(sections.map(\.heading) == [.none])
        #expect(sections[0].open.map { String($0.id.prefix(8)) } == ["20261114", "20261110", "20261101", "20260901"])
        #expect(sections[0].done.map { String($0.id.prefix(8)) } == ["20261113"])      // 已用的收在这一段最后
    }

    @Test func 按事分组_每组各自的已用在各组最后() {
        var q = Query(); q.grouping = .thing
        let sections = q.sections(of: notes, now: now, calendar: calendar)
        #expect(sections.map(\.heading) == [.thing("读书笔记"), .thing("周报"), .thing("未分组")])
        #expect(sections[0].open.map(\.words) == ["今天的想法 #选题"])
        #expect(sections[0].done.count == 1 && sections[1].done.isEmpty)
    }

    @Test func 用过的排到最后关掉_已用的留在按时间排的原位() {
        let sections = Query().sections(of: notes, sinkUsed: false, now: now, calendar: calendar)
        #expect(sections[0].done.isEmpty)
        #expect(sections[0].open.map { String($0.id.prefix(8)) } == ["20261114", "20261113", "20261110", "20261101", "20260901"])
        var q = Query(); q.grouping = .day      // 每种分组下都一样：关掉就不收
        #expect(q.sections(of: notes, sinkUsed: false, now: now, calendar: calendar).allSatisfy { $0.done.isEmpty })
        q.grouping = .tag
        #expect(q.sections(of: notes, sinkUsed: true, now: now, calendar: calendar).first { $0.heading == .tag("产品") }?.done.count == 1)
    }

    @Test func 按事_按标签_按类型() {
        var q = Query(); q.things = ["周报"]
        #expect(ids(q.sections(of: notes, now: now, calendar: calendar)) == [["20261110", "20261101"]])
        q = Query(); q.tags = ["产品"]
        #expect(q.sections(of: notes, now: now, calendar: calendar).flatMap { $0.open + $0.done }.count == 2)
        q = Query(); q.kind = .excerpt
        #expect(ids(q.sections(of: notes, now: now, calendar: calendar)) == [["20261110"]])
        q.kind = .idea
        #expect(q.sections(of: notes, now: now, calendar: calendar).flatMap { $0.open + $0.done }.count == 4)
        q.kind = .image
        #expect(ids(q.sections(of: notes, now: now, calendar: calendar)) == [["20261101"]])
    }

    @Test func 按时间() {
        var q = Query(); q.period = .today
        #expect(ids(q.sections(of: notes, now: now, calendar: calendar)) == [["20261114"]])
        q.period = .week
        #expect(q.sections(of: notes, now: now, calendar: calendar).flatMap { $0.open + $0.done }.count == 3)
        q.period = .month
        #expect(q.sections(of: notes, now: now, calendar: calendar).flatMap { $0.open + $0.done }.count == 4)
    }

    @Test func 按状态_只看没用过的不带已用_只看已用的直接摆出来() {
        var q = Query(); q.status = .open
        let open = q.sections(of: notes, now: now, calendar: calendar)
        #expect(open.allSatisfy { $0.done.isEmpty })
        #expect(open.flatMap(\.open).count == 4)
        q.status = .done
        let done = q.sections(of: notes, now: now, calendar: calendar)
        #expect(done.count == 1 && done[0].open.count == 1 && done[0].done.isEmpty)
    }

    @Test func 几个条件一起用_取交集() {
        var q = Query(); q.things = ["读书笔记"]; q.tags = ["选题"]; q.status = .open; q.period = .week
        #expect(ids(q.sections(of: notes, now: now, calendar: calendar)) == [["20261114"]])
        #expect(q.activeFilters == 4)
        q.text = "不存在的字"
        #expect(q.sections(of: notes, now: now, calendar: calendar).isEmpty)
    }

    @Test func 已归档的_平时的列表搜索和每种状态都不含_只在已归档里出现() {
        var shelved = notes
        shelved[0].archived = now                                  // 「今天的想法」归档了
        shelved[1].archived = now                                  // 一条已用的也归档了
        for status in [Query.Status.any, .open, .done] {
            var q = Query(); q.status = status
            #expect(!q.sections(of: shelved, now: now, calendar: calendar).flatMap { $0.open + $0.done }.contains { $0.isArchived })
        }
        var q = Query(); q.text = "今天的想法"
        #expect(q.sections(of: shelved, now: now, calendar: calendar).isEmpty)          // 搜不到
        q.status = .archived
        #expect(ids(q.sections(of: shelved, now: now, calendar: calendar)) == [["20261114"]])
        q = Query(); q.status = .archived
        let archived = q.sections(of: shelved, now: now, calendar: calendar)
        #expect(archived.flatMap(\.open).count == 2 && archived.allSatisfy { $0.done.isEmpty })    // 已归档里不再分已用
        #expect(q.activeFilters == 1)                               // 角上的数字标出：现在看的是已归档
    }

    @Test func 清除筛选_分组排序留着() {
        var q = Query(); q.grouping = .day; q.sort = .oldest; q.things = ["周报"]; q.status = .archived; q.text = "字"
        let plain = q.keepingLayout
        #expect(plain.grouping == .day && plain.sort == .oldest && plain.activeFilters == 0 && plain.text.isEmpty)
    }
}

@Suite struct QueryGroupingTests {
    @Test func 旧的在前_条目和段的先后都反过来() {
        var q = Query(); q.sort = .oldest; q.grouping = .thing
        let sections = q.sections(of: notes, now: now, calendar: calendar)
        #expect(sections.map(\.heading) == [.thing("未分组"), .thing("周报"), .thing("读书笔记")])
        #expect(ids(sections)[1] == ["20261101", "20261110"])
    }

    @Test func 改过的按修改时间排_没改过的按记下的时间() {
        var edited = notes
        edited[4].edited = NoteID.stamp.date(from: "2026-11-14 11:00:00")!       // 九月记的、今天 11 点改过：比今天 9 点记的还新
        var q = Query(); q.grouping = .none
        #expect(q.sections(of: edited, now: now, calendar: calendar)[0].open.map { String($0.id.prefix(8)) }
                == ["20260901", "20261114", "20261110", "20261101"])
        q.sort = .oldest
        #expect(q.sections(of: edited, now: now, calendar: calendar)[0].open.first.map { String($0.id.prefix(8)) } == "20261101")
        q = Query(); q.grouping = .day                          // 按日期分组用同一个时间：落进「今天」
        #expect(q.sections(of: edited, now: now, calendar: calendar)[0].open.map { String($0.id.prefix(8)) } == ["20260901", "20261114"])
        q = Query(); q.period = .today                          // 按时间筛也用它
        #expect(q.sections(of: edited, now: now, calendar: calendar).flatMap(\.open).count == 2)
        q = Query(); q.grouping = .thing                        // 刚改过的那件事排到前面
        #expect(q.sections(of: edited, now: now, calendar: calendar).map(\.heading).prefix(2) == [.thing("未分组"), .thing("读书笔记")])
    }

    @Test func 按日期分组_一条只进一段() {
        var q = Query(); q.grouping = .day
        let sections = q.sections(of: notes, now: now, calendar: calendar)
        #expect(sections.map(\.heading) == Heading.Day.allCases.map(Heading.day))
        #expect(sections.map { $0.open.count + $0.done.count } == [1, 1, 1, 1, 1])
    }

    @Test func 按标签分组_带两个标签的两段都出现_没标签的归到最后() {
        var q = Query(); q.grouping = .tag
        let sections = q.sections(of: notes, now: now, calendar: calendar)
        #expect(sections.map(\.heading) == [.tag("产品"), .tag("选题"), .untagged])     // 条数多的在前，一样多按名字
        #expect(sections.map { $0.open.count + $0.done.count } == [2, 2, 2])
    }

    @Test func 不分组_一条时间线() {
        var q = Query(); q.grouping = .none
        let sections = q.sections(of: notes, now: now, calendar: calendar)
        #expect(sections.count == 1 && sections[0].heading == .none)
        #expect(sections[0].open.count == 4 && sections[0].done.count == 1)
    }

    @Test func 存下来再读回_一模一样() throws {
        var q = Query(); q.things = ["周报"]; q.kind = .excerpt; q.grouping = .day; q.sort = .oldest; q.status = .archived
        #expect(try JSONDecoder().decode(Query.self, from: JSONEncoder().encode(q)) == q)
        // 旧版存下来的（分组是 thing）照样读得回来
        let old = #"{"kind":"any","period":"any","things":[],"text":"","tags":[],"status":"any","grouping":"thing","sort":"newest"}"#
        #expect(try JSONDecoder().decode(Query.self, from: Data(old.utf8)).grouping == .thing)
    }
}

@Suite struct MarkupTests {
    @Test func 图片_读出来_去掉后不留空行() {
        let words = "一段话\n\n![](../_附件/a-1.png)\n\n![截图](../_附件/a-2.png)"
        #expect(Markup.images(in: words) == ["../_附件/a-1.png", "../_附件/a-2.png"])
        #expect(Markup.strippingImages(words) == "一段话")
        #expect(Markup.compose(text: "一段话", images: ["../_附件/a-1.png"]) == "一段话\n\n![](../_附件/a-1.png)")
        #expect(Markup.compose(text: "", images: ["x.png"]) == "![](x.png)")
    }

    @Test func 图片夹在文字中间_前后文字都留着() {
        #expect(Markup.strippingImages("上\n\n![](x.png)\n\n下") == "上\n\n下")
    }

    @Test func 正文拆成文字和图_按原来的先后() {
        #expect(Markup.pieces(in: "前 ![](a.png)中![](b.png)") == [.text("前 "), .image("a.png"), .text("中"), .image("b.png")])
        #expect(Markup.pieces(in: "![](a.png)") == [.image("a.png")])
        #expect(Markup.pieces(in: "没有图") == [.text("没有图")])
    }

    @Test func 交给AI时_图片留在原位_写成带编号的完整路径() {
        let words = "窄屏上挤成两行 ![](../_附件/a-1.png) 设计稿 ![](../_附件/a-2.png) 改完：![](../_附件/a-3.png)"
        let zh = Markup.labelingImages(in: words, language: .zh) { "/abs/" + ($0 as NSString).lastPathComponent }
        #expect(zh == "窄屏上挤成两行 ![图 1](/abs/a-1.png) 设计稿 ![图 2](/abs/a-2.png) 改完：![图 3](/abs/a-3.png)")
        let en = Markup.labelingImages(in: words, language: .en) { "/abs/" + ($0 as NSString).lastPathComponent }
        #expect(en.hasPrefix("窄屏上挤成两行 ![Image 1](/abs/a-1.png)"))
        // 路径里有空格（开发版的数据目录在 Application Support 下）：用尖括号包起来，Markdown 才认得出整条
        let spaced = Markup.labelingImages(in: "看 ![](x.png)", language: .zh) { _ in "/Users/a/Library/Application Support/x.png" }
        #expect(spaced == "看 ![图 1](</Users/a/Library/Application Support/x.png>)")
    }

    @Test func 交给AI时_图片换成完整路径() {
        let out = Markup.mappingImages(in: "看图 ![](../_附件/a-1.png) 和 ![](b.png)") { "/abs/" + ($0 as NSString).lastPathComponent }
        #expect(out == "看图 ![](/abs/a-1.png) 和 ![](/abs/b.png)")
    }

    @Test func 引用_写出来再读回() {
        let target = note("20261113-153012-481", "读书笔记", "读书会第一次加一个 #选题 投票，看大家最想先读哪本")
        let link = Markup.reference(to: target)
        #expect(link == "[[20261113-153012-481|读书会第一次加一个 选题 投票，看大…]]")
        let found = Markup.references(in: "接着 \(link) 往下想")
        #expect(found.map(\.id) == ["20261113-153012-481"])
        #expect(found[0].alias == "读书会第一次加一个 选题 投票，看大…")
        #expect(note("20261114-000000-000", "a", "见 \(link)").references == ["20261113-153012-481"])
    }

    @Test func 引用一条本身带引用的条目_显示的字里不露出条目名() {
        let inner = note("20261114-000000-000", "a", "接着 [[20261113-153012-481|读书会第一次]] 往下想")
        #expect(Markup.alias(for: inner) == "接着 读书会第一次 往下想")
    }

    @Test func 普通的双中括号不算引用() {
        #expect(Markup.references(in: "数组 [[1,2],[3]] 和 [[随便写的]]").isEmpty)
    }

    @Test func 正在打艾特时认得出_邮箱不算() {
        #expect(Typing.mentionPrefix(before: "接着 @读书会") == "读书会")
        #expect(Typing.mentionPrefix(before: "@") == "")
        #expect(Typing.mentionPrefix(before: "发到 a@b.com") == nil)
        #expect(Typing.mentionPrefix(before: "@读书会 之后") == nil)
    }
}

@Suite struct AttachmentTests {
    private func store() -> NoteStore {
        NoteStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("flodea-test-\(UUID().uuidString)"), language: .zh)
    }

    @Test func 存图_链接能找回文件_附件目录不算一件事() throws {
        let store = store()
        let note = try store.add(thing: "读书笔记", words: "带图")
        let link = try store.saveAttachment(Data([1, 2, 3]), ext: "PNG", for: note)
        #expect(link == "../_附件/\(note.id)-1.png")
        #expect(try Data(contentsOf: store.attachmentURL(link, of: note)) == Data([1, 2, 3]))
        #expect(try store.saveAttachment(Data([4]), ext: "png", for: note) == "../_附件/\(note.id)-2.png")
        #expect(store.things() == ["未分组", "读书笔记"])
    }

    @Test func 条目换一件事_图片链接不用改() throws {
        let store = store()
        var note = try store.add(thing: "未分组", words: "x")
        let link = try store.saveAttachment(Data([9]), ext: "png", for: note)
        note = try store.update(note) { $0.words = Markup.compose(text: "x", images: [link]) }
        let moved = try store.move(note, to: "周报")
        #expect(try Data(contentsOf: store.attachmentURL(moved.images[0], of: moved)) == Data([9]))
    }

    @Test func 删条目_它的图片一起进废纸篓_别人的图片不动() throws {
        let store = store()
        var a = try store.add(thing: "a", words: "甲", now: Date(timeIntervalSince1970: 1_800_000_000))
        let b = try store.add(thing: "a", words: "乙", now: Date(timeIntervalSince1970: 1_800_000_100))
        let mine = try store.saveAttachment(Data([1]), ext: "png", for: a)
        let theirs = try store.saveAttachment(Data([2]), ext: "png", for: b)
        a = try store.update(a) { $0.words = Markup.compose(text: "甲", images: [mine, theirs]) }   // 甲还引用了乙的图
        try store.trash(a)
        #expect(!FileManager.default.fileExists(atPath: store.attachmentURL(mine, of: a).path))
        #expect(FileManager.default.fileExists(atPath: store.attachmentURL(theirs, of: b).path))
    }

    @Test func 下划线开头的名字不能当一件事() throws {
        let store = store()
        let note = try store.add(thing: "_附件", words: "x")
        #expect(note.thing == "未分组")
    }
}
