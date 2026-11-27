// [INPUT]: FlodeaApp 的 Model / SavedView / Picture / EditorTextView；临时数据目录与单独的偏好域
// [OUTPUT]: 浮窗状态的回归测试：顶栏的分组、筛选悬浮卡片（同一时间只开一张 · Esc 先收卡片 · 卡片里方向键和回车 · 收起时按钮上的痕迹什么时候亮 · 事能多选 · 固定入口在筛选卡片里；1.8.0 第二轮）· 用过的排到最后（勾掉立刻收到组尾 · 设置关掉留原位 · 每组各自的已用 · 选中顺到下一条 · ⌘Z 撤回）· 默认不分组新的在前、升级时切一次 · 归档与放回（平时的列表搜索计数不含 · ⌘E · 引用到已归档的）· 浮窗列表有焦点时的按键（带 Shift 的经接键框、过输入法，别的照旧在窗口那一层；用真的 FloatPanel，窗口不摆出来）· 到开头 / 到末尾（JumpTests：落点 · 已用收着时展开 · 分组只展开最后一组 · Home End 只滚 · 搜索框里不接 · 胶囊什么时候出现）· 筛选后的可见顺序 · 固定入口 · 点标签与点引用 · 复制时图在原位写成 Ghostex 的写法、有图时同一项叠一份内嵌图的 HTML · 图片读取 · 引用补全 · 未分组按界面语言显示、目录名不变；断言中文字的测试固定中文（Lang.shared = .zh），不随跑测试的机器变；另给本目标的测试提供 scratchSuite / scratchDefaults（偏好域落在临时目录，不进 ~/Library/Preferences）
// [POS]: 不开窗口就能验证浮窗的逻辑；筛选规则本身在 FlodeaCoreTests/QueryTests
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import FlodeaCore
import Testing
@testable import FlodeaApp

@MainActor
private func makeModel() throws -> Model {
    Lang.shared.language = .zh                          // 下面断言了中文的字：固定语言，不随跑测试那台机器的系统语言变
    let store = NoteStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("flodea-model-\(UUID().uuidString)"), language: .zh)
    let base = Date(timeIntervalSince1970: 1_800_000_000)
    try store.add(thing: "读书笔记", words: "甲 #选题", now: base)
    try store.add(thing: "读书笔记", words: "乙 #选题 #产品", now: base.addingTimeInterval(10))
    try store.add(thing: "周报", excerpt: "摘录", words: "丙", now: base.addingTimeInterval(20))
    return Model(store: store, defaults: scratchDefaults(), board: testBoard)
}
/// 单测用的偏好域：域名取临时目录里的一个路径，偏好文件就落在那里，不进用户的 ~/Library/Preferences。
/// （按名字建的域即使 removePersistentDomain 也会在 ~/Library/Preferences 留下一个空的 plist。）
func scratchSuite() -> String {
    FileManager.default.temporaryDirectory.appendingPathComponent("flodea-test-\(UUID().uuidString)").path
}
func scratchDefaults(_ suite: String = scratchSuite()) -> UserDefaults { UserDefaults(suiteName: suite)! }
/// 测试用自己的剪贴板，不动系统的。
private let testBoard = NSPasteboard(name: NSPasteboard.Name("flodea-test-copy"))

@MainActor @Suite struct ModelFilterTests {
    @Test func 默认_不分组_新的在前() throws {
        let model = try makeModel()
        #expect(model.sections.map(\.heading) == [.none])
        #expect(model.visible.map(\.words) == ["丙", "乙 #选题 #产品", "甲 #选题"])
    }

    @Test func 按标签分组时_同一条在可见顺序里只算一次_方向键不会绕圈() throws {
        let model = try makeModel()
        model.filter.grouping = .tag
        #expect(model.sections.map(\.heading) == [.tag("选题"), .tag("产品"), .untagged])
        #expect(model.visible.count == 3)
        for _ in 0..<5 { model.step(1) }
        #expect(model.selection == [model.visible.last!.key])       // 走得到最后一条
    }

    @Test func 点标签_按它筛_再点一次取消() throws {
        let model = try makeModel()
        model.open(Decoration.link("tag", "产品")!)
        #expect(model.filter.tags == ["产品"])
        #expect(model.visible.map(\.words) == ["乙 #选题 #产品"])
        #expect(model.popover == nil)                               // 不再展开一排把列表往下推：筛选按钮上的痕迹跟着亮（1.8.0 第二轮）
        model.open(Decoration.link("tag", "产品")!)
        #expect(model.filter.tags.isEmpty)
    }

    @Test func 点引用_清掉会把它筛掉的条件_选中并滚到那一条() throws {
        let model = try makeModel()
        let target = model.notes.first { $0.words == "甲 #选题" }!
        model.filter.things = ["周报"]
        model.filter.text = "不相干"
        model.open(Decoration.link("note", target.id)!)
        #expect(model.filter.things.isEmpty && model.filter.text.isEmpty)
        #expect(model.selection == [target.key])
        #expect(model.scrollTarget == target.key)
    }

    @Test func 固定入口_存下_点一下回到那组条件_搜索的字不进入口() throws {
        let model = try makeModel()
        model.filter.things = ["读书笔记"]; model.filter.status = .open; model.filter.text = "临时搜的"
        model.saveView(named: "读书待办")
        #expect(model.views.map(\.name) == ["读书待办"])
        #expect(model.views[0].query.text.isEmpty)
        model.filter = Query()
        #expect(!model.isCurrent(model.views[0]))
        model.filter = model.views[0].query
        #expect(model.isCurrent(model.views[0]))
        #expect(model.visible.map(\.thing) == ["读书笔记", "读书笔记"])
        model.deleteView(model.views[0])
        #expect(model.views.isEmpty)
    }

    @Test func 筛选条件和入口_重开后还在() throws {
        let store = NoteStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("flodea-model-\(UUID().uuidString)"), language: .zh)
        let suite = scratchSuite()
        let first = Model(store: store, defaults: scratchDefaults(suite))
        first.filter.grouping = .day; first.filter.kind = .excerpt; first.filter.text = "不该被记住"
        first.saveView(named: "摘录")
        let second = Model(store: store, defaults: scratchDefaults(suite))
        #expect(second.filter.grouping == .day && second.filter.kind == .excerpt)
        #expect(second.filter.text.isEmpty)
        #expect(second.views.map(\.name) == ["摘录"])
    }

    /// 1.6.1：复制时图在原位写成 Ghostex 的写法；有图时同一项里叠一份图按原位内嵌的 HTML；没图只放纯文字。
    /// 几种复制挤在一个测试里：它们共用一个注入的剪贴板（不碰系统剪贴板），分开写会互相覆盖。
    @Test func 复制给AI_图在原位写成Ghostex的写法_有图时叠一份内嵌图的HTML() throws {
        let model = try makeModel()
        var note = model.notes.first { $0.words == "丙" }!
        let png = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1, pixelsHigh: 1, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                   isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!.representation(using: .png, properties: [:])!
        let one = try model.store.saveAttachment(png, ext: "png", for: note)
        let two = try model.store.saveAttachment(png, ext: "png", for: note)
        note = try model.store.update(note) { $0.words = "前 ![](\(one)) 中 ![](\(two)) 后" }
        model.reload()
        let dir = "\(model.store.root.path)/_附件/\(note.id)"

        model.copy([note], asList: false)
        #expect(testBoard.pasteboardItems?.count == 1)                       // 纯文字和 HTML 在同一项里（分成两项，网页只拿得到其中一样）
        #expect(testBoard.string(forType: .string) == "> 摘录\n\n前 [Image #1](\(dir)-1.png) 中 [Image #2](\(dir)-2.png) 后")
        let html = testBoard.string(forType: .html) ?? ""
        let first = html.range(of: "data:image/png;base64,\(png.base64EncodedString())")
        #expect(first != nil)
        #expect(html.components(separatedBy: "<img ").count - 1 == 2)        // 两张图都内嵌了
        #expect(html.range(of: "前")!.lowerBound < first!.lowerBound && first!.lowerBound < html.range(of: "中")!.lowerBound)   // 第一张在「前」和「中」之间
        #expect(html.contains("&gt; 摘录"))                                  // 字照样转义

        model.copy([note], asList: true)                                    // 编号列表同样处理
        #expect(testBoard.string(forType: .string)?.hasPrefix("1. > 摘录\n\n   前 [Image #1](") == true)
        #expect(testBoard.string(forType: .html)?.contains("<img ") == true)

        let plain = model.notes.first { $0.words == "甲 #选题" }!
        model.copy([plain], asList: false)                                  // 没图：只放纯文字，和以前一样
        #expect(testBoard.string(forType: .string) == "甲 #选题")
        #expect(testBoard.string(forType: .html) == nil)
    }
}

/// 1.8.0：用过的排到最后 · 默认值与升级时切一次 · 归档。
@MainActor @Suite struct ModelUsedAndArchiveTests {
    private func words(_ notes: [Note]) -> [String] { notes.map { String($0.words.prefix(1)) } }

    @Test func 勾掉_立刻排到这一组最后_说一声去了哪儿() throws {
        let model = try makeModel()
        let 丙 = model.notes.first { $0.words == "丙" }!
        model.toggleDone([丙])
        #expect(words(model.sections[0].open) == ["乙", "甲"])
        #expect(words(model.sections[0].done) == ["丙"])
        #expect(!model.visible.contains { $0.words == "丙" })      // 「已用」折叠着
        #expect(model.toast?.contains("排到了这一组最后") == true)
        #expect(model.landed == ["all"])                           // 收进去的那一段「已用」亮一下
        model.toggleDone(model.sections[0].done)                   // 在最后那一段里再勾一次：回到原位
        #expect(words(model.sections[0].open) == ["丙", "乙", "甲"] && model.sections[0].done.isEmpty)
    }

    @Test func 设置关掉_勾掉的留在按时间排的原位() throws {
        let model = try makeModel()
        model.sinksUsed = false
        model.toggleDone([model.notes.first { $0.words == "丙" }!])
        #expect(words(model.sections[0].open) == ["丙", "乙", "甲"] && model.sections[0].done.isEmpty)
        #expect(model.toast == nil)                                // 没离开原位，不用说
    }

    /// 37e 的单测版：浮窗开着、勾掉的已经收进「已用」，设置里一关它立刻回到按时间排的原位，再开又收回去（设置经 onSinksUsed 改的就是这一项）。
    @Test func 已经收进已用的_设置一关立刻回原位_再开又收回() throws {
        let model = try makeModel()
        model.toggleDone([model.notes.first { $0.words == "丙" }!])
        #expect(words(model.sections[0].done) == ["丙"])
        model.sinksUsed = false
        #expect(words(model.sections[0].open) == ["丙", "乙", "甲"] && model.sections[0].done.isEmpty)
        #expect(model.visible.contains { $0.words == "丙" })
        model.sinksUsed = true
        #expect(words(model.sections[0].open) == ["乙", "甲"] && words(model.sections[0].done) == ["丙"])
    }

    @Test func 按事分组_各组的已用在各组最后() throws {
        let model = try makeModel()
        model.filter.grouping = .thing
        model.toggleDone([model.notes.first { $0.words == "乙 #选题 #产品" }!])
        let reading = try #require(model.sections.first { $0.heading == .thing("读书笔记") })
        #expect(words(reading.open) == ["甲"] && words(reading.done) == ["乙"])
        #expect(model.sections.first { $0.heading == .thing("周报") }?.done.isEmpty == true)
    }

    @Test func 设置的开关_重开后还在_默认开() throws {
        let suite = scratchSuite()
        let store = NoteStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("flodea-model-\(UUID().uuidString)"), language: .zh)
        #expect(Model(store: store, defaults: scratchDefaults(suite)).sinksUsed)
        Model(store: store, defaults: scratchDefaults(suite)).sinksUsed = false
        #expect(!Model(store: store, defaults: scratchDefaults(suite)).sinksUsed)
    }

    @Test func 装过旧版的_升级时分组排序切到新默认一次_之后选什么记什么_固定入口不动() throws {
        let suite = scratchSuite()
        let defaults = scratchDefaults(suite)
        let old = #"{"kind":"excerpt","period":"any","things":[],"text":"","tags":[],"status":"any","grouping":"thing","sort":"oldest"}"#
        defaults.set(Data(old.utf8), forKey: "filter")
        var view = Query(); view.grouping = .thing
        defaults.set(try JSONEncoder().encode([SavedView(name: "按事看", query: view)]), forKey: "views")
        let store = NoteStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("flodea-model-\(UUID().uuidString)"), language: .zh)
        let first = Model(store: store, defaults: scratchDefaults(suite))
        #expect(first.filter.grouping == .none && first.filter.sort == .newest)
        #expect(first.filter.kind == .excerpt)                     // 别的筛选条件不动
        #expect(first.views.first?.query.grouping == .thing)        // 固定入口里存的不动
        #expect(Model(store: store, defaults: scratchDefaults(suite)).filter.grouping == .none)     // 切过的存下来了
        first.filter.grouping = .thing                              // 之后自己选回按事
        #expect(Model(store: store, defaults: scratchDefaults(suite)).filter.grouping == .thing)    // 只切那一次
    }

    @Test func 归档_平时的列表搜索计数都不含_在已归档里放回_文件不搬() throws {
        let model = try makeModel()
        let 丙 = model.notes.first { $0.words == "丙" }!
        let file = model.store.url(of: 丙)
        model.archive([丙])
        #expect(!model.visible.contains { $0.words == "丙" })
        #expect(model.sections.flatMap { $0.open + $0.done }.count == 2)          // 计数不含它
        model.filter.text = "丙"
        #expect(model.sections.isEmpty)                                           // 搜不到
        #expect(model.toast?.contains("状态 › 已归档") == true)                    // 回执带上怎么找回来
        #expect(FileManager.default.fileExists(atPath: file.path))                // 文件留在原处
        model.filter.text = ""
        model.filter.status = .archived
        #expect(model.visible.map(\.words) == ["丙"])
        #expect(model.actions(for: model.visible[0]).compactMap { $0 }.map(\.title).contains("放回（⌘E）"))
        model.archive([model.visible[0]])                                         // 放回
        #expect(model.visible.isEmpty)
        model.filter.status = .any
        #expect(model.visible.map(\.words) == ["丙", "乙 #选题 #产品", "甲 #选题"])
    }

    @Test func 右键菜单里有归档() throws {
        let model = try makeModel()
        let titles = model.actions(for: model.visible[0]).compactMap { $0 }.map(\.title)
        #expect(titles.contains("归档（⌘E）") && titles.contains("勾掉"))
    }

    @Test func 点引用到一条已归档的_切到已归档里找它() throws {
        let model = try makeModel()
        let 甲 = model.notes.first { $0.words == "甲 #选题" }!
        model.archive([甲])
        model.open(Decoration.link("note", 甲.id)!)
        #expect(model.filter.status == .archived && model.selection == [甲.key])
    }

    @Test func 撤回只管最近一步() throws {
        let model = try makeModel()
        model.toggleDone([model.notes.first { $0.words == "丙" }!])
        model.archive([model.notes.first { $0.words == "甲 #选题" }!])
        #expect(model.undo())                                       // 撤回的是归档
        #expect(model.notes.first { $0.words == "甲 #选题" }?.isArchived == false)
        #expect(model.notes.first { $0.words == "丙" }?.isDone == true)
        #expect(!model.undo())
    }
}

@MainActor @Suite struct InboxNameTests {
    @Test func 未分组按界面语言写_目录名不跟着变() throws {
        Lang.shared.language = .zh
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("flodea-inbox-\(UUID().uuidString)")
        let model = Model(store: NoteStore(root: root, language: .en), defaults: scratchDefaults(), board: testBoard)   // 英文时建的数据目录
        #expect(model.things == ["Inbox"])                                       // 磁盘上叫 Inbox
        #expect(model.shown("Inbox") == "未分组")                                // 中文界面上写「未分组」
        #expect(model.shown("周报") == "周报")
        #expect(model.lastThing == "Inbox")
    }
}

@MainActor @Suite struct ModelInteractionTests {
    @Test func 展开全文_切换_也能明确展开或收起() throws {
        let model = try makeModel()
        let note = model.visible[0]
        #expect(!model.isUnfolded(note))
        model.unfold([note])
        #expect(model.isUnfolded(note))
        model.unfold([note])
        #expect(!model.isUnfolded(note))
        model.selection = [note.key]
        model.unfold(nil, true); model.unfold(nil, true)          // 键盘 →：对选中的，按两次还是展开
        #expect(model.isUnfolded(note))
        model.unfold(nil, false)                                   // 键盘 ←
        #expect(!model.isUnfolded(note))
    }

    @Test func 全选_选中当前看得见的全部() throws {
        let model = try makeModel()
        model.filter.things = ["读书笔记"]
        model.selectAll()
        #expect(model.chosen.map(\.thing) == ["读书笔记", "读书笔记"])
    }

    @Test func 删除选中的_进废纸篓_并给一句回执() throws {
        let model = try makeModel()
        model.selection = [model.visible[0].key, model.visible[1].key]
        model.trash()
        #expect(model.notes.count == 1)
        #expect(model.toast == "已移到废纸篓 · 2 条，可在废纸篓里放回")
        #expect(model.selection.isEmpty)
    }

    @Test func 什么都没选时按删除_什么都不发生() throws {
        let model = try makeModel()
        model.trash()
        #expect(model.notes.count == 3 && model.toast == nil)
    }

    @Test func 复制_给一句回执_说清复制了几条和哪种格式() throws {
        let model = try makeModel()
        model.selectAll()
        model.copy(asList: false)
        #expect(model.toast == "已复制 3 条")
        model.copy(asList: true)
        #expect(model.toast == "已复制成编号列表 · 3 条")
        #expect(testBoard.string(forType: .string)?.hasPrefix("1. ") == true)
    }

    @Test func 写了字或改了字算有没存的内容_没动不算() {
        #expect(CaptureState.hasUnsaved("改过", baseline: "原来"))
        #expect(!CaptureState.hasUnsaved("原来 ", baseline: "原来"))
    }
}

@MainActor @Suite struct PictureTests {
    private func board() -> NSPasteboard { NSPasteboard(name: NSPasteboard.Name("flodea-test-\(UUID().uuidString)")) }
    private var png: Data {
        let image = NSImage(size: NSSize(width: 4, height: 4))
        image.lockFocus(); NSColor.red.setFill(); NSRect(x: 0, y: 0, width: 4, height: 4).fill(); image.unlockFocus()
        return NSBitmapImageRep(data: image.tiffRepresentation!)!.representation(using: .png, properties: [:])!
    }

    @Test func 剪贴板里只有图_读成一张PNG() {
        let board = board()
        board.clearContents()
        board.setData(png, forType: .png)
        let pictures = Picture.read(from: board)
        #expect(pictures.count == 1 && pictures[0].ext == "png" && NSImage(data: pictures[0].data) != nil)
    }

    @Test func 截图那种TIFF_转成PNG() {
        let board = board()
        board.clearContents()
        board.setData(NSImage(data: png)!.tiffRepresentation!, forType: .tiff)
        #expect(Picture.read(from: board).first?.ext == "png")
    }

    @Test func 带着文字的不算图() {
        let board = board()
        board.clearContents()
        board.setString("一段文字", forType: .string)
        board.setData(png, forType: .png)
        #expect(Picture.read(from: board).isEmpty)
    }

    @Test func 图片文件_按原格式读进来() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("flodea-\(UUID().uuidString).png")
        try png.write(to: file)
        let board = board()
        board.clearContents()
        board.writeObjects([file as NSURL])
        let pictures = Picture.read(from: board)
        #expect(pictures.count == 1 && pictures[0].data == png)
    }
}

@MainActor @Suite struct ReferenceInputTests {
    @Test func 选了要引用的条目_把艾特前缀换成链接() {
        let view = EditorTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 100))
        view.insertText("接着 @读书会", replacementRange: NSRange(location: NSNotFound, length: 0))
        view.acceptReference("[[20261113-153012-481|读书会第一次]]", replacing: "读书会")
        #expect(view.string == "接着 [[20261113-153012-481|读书会第一次]] ")
    }

    @Test func 工具栏的艾特_前面不是空白就补空格() {
        let view = EditorTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 100))
        view.insertText("想法", replacementRange: NSRange(location: NSNotFound, length: 0))
        view.insertMention()
        #expect(view.string == "想法 @")
        #expect(Typing.mentionPrefix(before: view.string) == "")
    }
}

/// 浮窗列表有焦点时的按键（1.4.4）：带 Shift 的键（⇧↓ ⇧↑ 连选）先经过接键框、过输入法，再交回浮窗原来的处理；
/// 别的键照旧由窗口那一层先处理。1.4.3 实测：浮窗里按一次 ⇧↓，搜狗只看到 Shift 按下松开，切成了英文。
/// 这里驱动的是真的浮窗（临时数据、单独的偏好域、自己的剪贴板），窗口不摆出来；真实输入法那一段要真按键实测。
@MainActor @Suite struct PanelKeyTests {
    private func make() throws -> (FloatPanel, Model) {
        let model = try makeModel()
        let float = FloatPanel(model: model, remembersFrame: false)
        float.panel.focusList()
        return (float, model)
    }
    private func key(_ code: UInt16, _ characters: String, _ flags: NSEvent.ModifierFlags = []) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                         characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!
    }
    private func arrow(_ code: UInt16, _ function: Int, _ flags: NSEvent.ModifierFlags = []) -> NSEvent {
        key(code, String(UnicodeScalar(UInt32(function))!.description), flags.union([.function, .numericPad]))
    }
    private var down: NSEvent { arrow(Key.down, NSDownArrowFunctionKey) }
    private var shiftDown: NSEvent { arrow(Key.down, NSDownArrowFunctionKey, .shift) }
    private var shiftUp: NSEvent { arrow(Key.up, NSUpArrowFunctionKey, .shift) }

    @Test func OptionReturn贴到前台_交给选中的条目_没选中说一句() throws {
        let (float, model) = try make()
        var pasted: [String] = []
        model.onPasteToFront = { pasted = $0.map(\.words) }
        float.panel.sendEvent(key(36, "\r", .option))           // 没选中：不贴，说一句
        #expect(pasted.isEmpty)
        #expect(model.toast?.contains("没有可贴的内容") == true)
        #expect(model.toastTone == .failed)                      // 没做成：不是「做成了」的绿勾（1.7.2）
        float.panel.sendEvent(down)
        float.panel.sendEvent(key(36, "\r", .option))           // ⌥↩：选中的那条交给贴到前台
        #expect(pasted == ["丙"])
        #expect(float.sink.lastKey == nil)                       // 不经接键框（不带 Shift），窗口那一层直接接
    }

    @Test func 列表有焦点时_第一响应者是接键框_不算在打字() throws {
        let (float, _) = try make()
        #expect(float.panel.firstResponder === float.sink)
        #expect(!float.panel.isTyping)
    }

    @Test func ShiftDown连选_经接键框过输入法_结果和以前一样() throws {
        let (float, model) = try make()
        float.panel.sendEvent(down)                              // ↓ 不带 Shift：照旧在窗口那一层
        #expect(model.chosen.map(\.words) == ["丙"])
        #expect(float.sink.lastKey == nil)
        float.panel.sendEvent(shiftDown)                         // ⇧↓：交给接键框，输入法看得到完整的按键
        #expect(float.sink.lastKey?.keyCode == Key.down)
        #expect(model.chosen.map(\.words) == ["丙", "乙 #选题 #产品"])
        float.panel.sendEvent(shiftDown)
        #expect(model.chosen.count == 3)
        float.panel.sendEvent(shiftUp)
        #expect(model.chosen.count == 2)
        #expect(float.sink.string.isEmpty)                        // 接键框不留字
        #expect(float.panel.firstResponder === float.sink)
    }

    @Test func 不带Shift的键_照旧在窗口那一层_空格勾掉_复制_全选() throws {
        let (float, model) = try make()
        float.panel.sendEvent(down)
        float.panel.sendEvent(key(Key.space, " "))
        #expect(model.notes.first { $0.words == "丙" }?.isDone == true)
        #expect(model.chosen.map(\.words) == ["乙 #选题 #产品"])         // 勾掉的收进「已用」，选中顺到下一条
        float.panel.sendEvent(key(Key.z, "z", .command))           // ⌘Z：撤回，丙回来并重新选中
        #expect(model.notes.first { $0.words == "丙" }?.isDone == false)
        #expect(model.chosen.map(\.words) == ["丙"])
        float.panel.sendEvent(key(Key.a, "a", .command))          // ⌘A：浮窗的全选，不是接键框的全选
        #expect(model.chosen.count == 3)
        float.panel.sendEvent(key(Key.c, "c", .command))          // ⌘C：浮窗的复制
        #expect(NSPasteboard(name: NSPasteboard.Name("flodea-test-copy")).string(forType: .string)?.contains("丙") == true)
        float.panel.sendEvent(key(Key.c, "c", [.command, .option]))
        #expect(NSPasteboard(name: NSPasteboard.Name("flodea-test-copy")).string(forType: .string)?.hasPrefix("1. ") == true)
        #expect(float.sink.lastKey == nil)                        // 这些键一个都没经过接键框
    }

    @Test func CommandE归档选中的_CommandZ放回_没有可撤回的就不接() throws {
        let (float, model) = try make()
        #expect(!model.undo())                                     // 还没做过什么：⌘Z 不接，交还给窗口
        float.panel.sendEvent(down)
        float.panel.sendEvent(key(Key.e, "e", .command))
        #expect(model.notes.first { $0.words == "丙" }?.isArchived == true)
        #expect(!model.visible.contains { $0.words == "丙" })
        float.panel.sendEvent(key(Key.z, "z", .command))
        #expect(model.notes.first { $0.words == "丙" }?.isArchived == false)
        #expect(float.sink.lastKey == nil)
    }

    @Test func 带Shift的字母_不往哪里打字_选中不变() throws {
        let (float, model) = try make()
        float.panel.sendEvent(down)
        float.panel.sendEvent(key(0, "A", .shift))
        #expect(float.sink.string.isEmpty)
        #expect(model.chosen.map(\.words) == ["丙"])
    }

    @Test func 带Shift的命令键_照旧在窗口那一层() {
        #expect(KeySink.wants(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .shift, timestamp: 0, windowNumber: 0, context: nil,
                                               characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: Key.down)!))
        for flags: NSEvent.ModifierFlags in [[], [.command, .shift], [.control, .shift], .command, .option] {
            #expect(!KeySink.wants(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                                                    characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: Key.down)!))
        }
    }

    @Test func 卡片开着时_方向键在卡片里走_回车选_Esc只收卡片_再按才收浮窗() throws {
        let (float, model) = try make()
        KeyPanel.offstage = true                                    // 窗口不真摆出来，只记「显示着」
        float.panel.makeKeyAndOrderFront(nil)
        model.toggle(.layout)
        float.panel.sendEvent(down)                                 // 第一下落在卡片的第一项，不动列表的选中
        #expect(model.choiceCursor == "grouping:none")
        #expect(model.selection.isEmpty)
        float.panel.sendEvent(down)
        float.panel.sendEvent(key(36, "\r"))                        // ↩ 选它：分组立刻换成按事
        #expect(model.filter.grouping == .thing)
        #expect(model.popover == .layout)                          // 选完卡片留着：还能接着换排序
        model.toggle(.filter)
        float.panel.sendEvent(key(Key.space, " "))                  // 空格：还没走到哪一项时什么都不选，也不勾掉列表里的条目
        #expect(model.notes.allSatisfy { !$0.isDone })
        float.panel.sendEvent(key(Key.escape, "\u{1b}"))            // Esc：先收卡片，浮窗留着
        #expect(model.popover == nil)
        #expect(float.panel.isVisible)
        float.panel.sendEvent(key(Key.escape, "\u{1b}"))            // 再按才收浮窗
        #expect(!float.panel.isVisible)
        #expect(float.sink.lastKey == nil)
    }

    @Test func 浮窗收起时卡片一起收() throws {
        let (float, model) = try make()
        model.toggle(.filter)
        float.hide()
        #expect(model.popover == nil)
    }

    @Test func 在搜索框里打字时_带Shift的键归搜索框_Esc_回到列表() throws {
        let (float, _) = try make()
        let search = NSTextView(frame: NSRect(x: 0, y: 0, width: 100, height: 20))   // 代替搜索框：真的输入框
        float.panel.contentView?.addSubview(search)
        float.panel.makeFirstResponder(search)
        #expect(float.panel.isTyping)
        float.panel.sendEvent(key(0, "A", .shift))
        #expect(search.string == "A")                             // 字进了搜索框
        #expect(float.sink.lastKey == nil)
        float.panel.sendEvent(key(Key.escape, "\u{1b}"))
        #expect(float.panel.firstResponder === float.sink)        // Esc 退出搜索框，键盘回到列表的接键框
    }
}

/// 顶栏的分组、筛选两张悬浮卡片（1.8.0 第二轮）：和长什么样无关的行为。卡片里有什么在 Model.choices(for:)。
@MainActor @Suite struct PopoverTests {
    private func choice(_ model: Model, _ id: String) -> Choice {
        model.choices(for: model.popover ?? .filter).flatMap(\.choices).first { $0.id == id }!
    }

    @Test func 两张卡片同一时间只开一张_点另一个换过去_再点一次收起() throws {
        let model = try makeModel()
        #expect(model.popover == nil)
        model.toggle(.layout)
        #expect(model.popover == .layout)
        model.toggle(.filter)
        #expect(model.popover == .filter)
        model.toggle(.filter)
        #expect(model.popover == nil)
    }

    @Test func 收起时按钮上的痕迹_分组排序不是默认才亮_筛选按生效的条件数_搜索不算() throws {
        let model = try makeModel()
        #expect(!model.layoutChanged && model.filter.activeFilters == 0)
        model.filter.text = "甲"
        #expect(model.filter.activeFilters == 0)                    // 搜索不算：搜索框里本来就看得见
        model.filter.grouping = .thing
        #expect(model.layoutChanged)
        model.filter.grouping = .none
        #expect(!model.layoutChanged)
        model.filter.sort = .oldest
        #expect(model.layoutChanged)
        model.filter.status = .archived
        model.filter.tags = ["选题"]
        #expect(model.filter.activeFilters == 2)
        model.filter = model.filter.keepingLayout                   // 清除：筛选的痕迹灭，分组排序的留着
        #expect(model.filter.activeFilters == 0 && model.layoutChanged)
    }

    @Test func 筛选卡片_事和标签能连着选几项_全部是一个都不选_卡片留着() throws {
        let model = try makeModel()
        model.toggle(.filter)
        #expect(model.choices(for: .filter).map(\.id) == ["status", "period", "kind", "thing", "tag"])
        model.pick(choice(model, "thing:周报"))
        model.pick(choice(model, "thing:读书笔记"))
        #expect(model.filter.things == ["周报", "读书笔记"])
        #expect(!choice(model, "thing:*").on)
        #expect(model.popover == .filter)
        model.pick(choice(model, "thing:周报"))                     // 再点一次去掉
        #expect(model.filter.things == ["读书笔记"])
        model.pick(choice(model, "thing:*"))
        #expect(model.filter.things.isEmpty && choice(model, "thing:*").on)
        model.pick(choice(model, "status:archived"))
        #expect(model.filter.status == .archived && choice(model, "status:archived").on)
    }

    @Test func 分组卡片_单选立刻生效_方向键走到头不绕圈() throws {
        let model = try makeModel()
        model.toggle(.layout)
        #expect(model.choices(for: .layout).flatMap(\.choices).map(\.id)
                == ["grouping:none", "grouping:thing", "grouping:day", "grouping:tag", "sort:newest", "sort:oldest"])
        model.pick(choice(model, "sort:oldest"))
        #expect(model.filter.sort == .oldest)
        #expect(model.popover == .layout && model.choiceCursor == "sort:oldest")   // 选完卡片留着，键盘停在刚选的那项
        model.moveCursor(1)
        #expect(model.choiceCursor == "sort:oldest")                // 到头停住
        model.toggle(.layout)                                       // 再点按钮收起
        #expect(model.popover == nil)
        model.toggle(.layout)
        model.moveCursor(-1)                                        // 重新打开没走过：往上第一下落在最后一项
        #expect(model.choiceCursor == "sort:oldest")
        model.toggle(.filter)
        #expect(model.choiceCursor == nil)                          // 换一张卡片：键盘从头开始
    }

    @Test func 固定入口在筛选卡片里_点了就到_能删() throws {
        let model = try makeModel()
        model.filter.tags = ["产品"]
        model.saveView(named: "产品")
        model.filter = Query()
        model.toggle(.filter)
        #expect(model.choices(for: .filter).last?.id == "view")
        let entry = model.choices(for: .filter).last!.choices[0]
        model.pick(entry)
        #expect(model.filter.tags == ["产品"])
        #expect(choice(model, entry.id).on)
        entry.remove?()
        #expect(model.views.isEmpty && !model.choices(for: .filter).contains { $0.id == "view" })
    }
}

/// 一下到开头、一下到末尾（Jump.swift）：落在哪、「已用」收着时怎么办、什么时候该浮出胶囊。和长什么样无关。
/// 用真的浮窗送按键（窗口不摆出来）；滚动本身是 SwiftUI 接 scrollRequest 做的，这里只核对请求和选中。
@MainActor @Suite struct JumpTests {
    private func make() throws -> (FloatPanel, Model) {
        let model = try makeModel()
        let float = FloatPanel(model: model, remembersFrame: false)
        float.panel.focusList()
        return (float, model)
    }
    private func key(_ code: UInt16, _ flags: NSEvent.ModifierFlags = []) -> NSEvent {
        let function = [Key.down: NSDownArrowFunctionKey, Key.up: NSUpArrowFunctionKey, Key.home: NSHomeFunctionKey, Key.end: NSEndFunctionKey][code]!
        let text = String(UnicodeScalar(UInt32(function))!.description)
        return NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags.union(.function), timestamp: 0, windowNumber: 0, context: nil,
                                characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!
    }
    private func used(_ model: Model, _ words: String) {
        model.toggleDone([model.notes.first { $0.words == words }!])       // 勾掉：收进段底折叠着的「已用」
        model.selection = []
    }

    @Test func CommandDown到末尾_已用收着就展开_选中落在真正的最后一条() throws {
        let (float, model) = try make()
        used(model, "甲 #选题")
        #expect(!model.showsDone(model.sections[0]))
        float.panel.sendEvent(key(Key.down, .command))
        #expect(model.showsDone(model.sections[0]))                    // 到末尾是为了看用过的：顺手展开
        #expect(model.chosen.map(\.words) == ["甲 #选题"])
        #expect(model.scrollRequest == .edge(.bottom))
        float.panel.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                                               characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: Key.space)!)   // 接着按空格处理的是落下的那条
        #expect(model.notes.first { $0.words == "甲 #选题" }?.isDone == false)
    }

    @Test func CommandUp到开头_选中落在第一条() throws {
        let (float, model) = try make()
        float.panel.sendEvent(key(Key.down, .command))
        float.panel.sendEvent(key(Key.up, .command))
        #expect(model.chosen.map(\.words) == ["丙"])
        #expect(model.scrollRequest == .edge(.top))
        #expect(float.sink.lastKey == nil)                              // 带 ⌘ 的不经接键框
    }

    @Test func 分了组_末尾是最后一组的最后一条_只展开最后一组的已用() throws {
        let (float, model) = try make()
        model.filter.grouping = .thing
        used(model, "丙"); used(model, "甲 #选题")
        let groups = model.sections
        #expect(groups.map(\.done.count) == [1, 1])
        float.panel.sendEvent(key(Key.down, .command))
        #expect(!model.showsDone(groups[0]) && model.showsDone(groups[1]))
        #expect(model.chosen == [groups[1].done.last!])
    }

    @Test func ShiftCommandDown从起点连选到末尾() throws {
        let (float, model) = try make()
        float.panel.sendEvent(key(Key.down))                            // 选中第一条，起点在这
        float.panel.sendEvent(key(Key.down, [.command, .shift]))
        #expect(model.chosen.count == 3)
    }

    @Test func Home_End只滚_选中不动_End也展开已用() throws {
        let (float, model) = try make()
        used(model, "甲 #选题")
        float.panel.sendEvent(key(Key.down))
        let before = model.selection
        float.panel.sendEvent(key(Key.end))
        #expect(model.selection == before)
        #expect(model.scrollRequest == .edge(.bottom))
        #expect(model.showsDone(model.sections[0]))
        float.panel.sendEvent(key(Key.home))
        #expect(model.selection == before && model.scrollRequest == .edge(.top))
    }

    @Test func 在搜索框里_CommandUpDown留给搜索框() throws {
        let (float, model) = try make()
        let search = NSTextView(frame: NSRect(x: 0, y: 0, width: 100, height: 20))
        float.panel.contentView?.addSubview(search)
        float.panel.makeFirstResponder(search)
        float.panel.sendEvent(key(Key.down, .command))
        #expect(model.scrollRequest == nil && model.selection.isEmpty)   // 列表不动：⌘↑ ⌘↓ 在输入框里是光标到头到尾
    }

    @Test func 没有条目时什么都不做() throws {
        let model = try makeModel()
        model.filter.text = "不会有这条"
        model.jump(.bottom, select: true)
        #expect(model.scrollRequest == nil && model.selection.isEmpty)
    }

    @Test func 胶囊_到了哪头不给哪头_一屏放得下什么都不给() {
        #expect(ScrollSpot.of(offset: 0, content: 400, container: 500) == .fits)
        #expect(ScrollSpot.of(offset: 0, content: 502, container: 500) == .fits)      // 差几点不算放不下
        #expect(ScrollSpot.of(offset: 0, content: 900, container: 500) == .top)
        #expect(ScrollSpot.of(offset: 200, content: 900, container: 500) == .middle)
        #expect(ScrollSpot.of(offset: 398, content: 900, container: 500) == .bottom)
        #expect(ScrollSpot.fits.offers.isEmpty)
        #expect(ScrollSpot.top.offers == [.bottom])
        #expect(ScrollSpot.bottom.offers == [.top])
        #expect(ScrollSpot.middle.offers == [.top, .bottom])
    }
}
