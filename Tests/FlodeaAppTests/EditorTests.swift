// [INPUT]: FlodeaApp 的 Editor / EditorTextView（不开窗口，直接驱动编辑器对象）
// [OUTPUT]: 编辑器的回归测试：点回来的第一下（1.10.1：不是键盘窗口时先拿回键盘、光标落在点的地方，claimClick）· 在中间打字 / 删字 / 粘贴 / 拼音上屏光标留在原处 · 输入法组字期间内容不被冲掉 · 外面换内容能写进来 · 排版命令（加粗、删除线）· 排版快捷键不撞 · 卡片上的删除线 · 列表续行 · 标签补全 · 选事的起始高亮（只筛到正在用的那件时不落到新建）· 选事的按键（窗口那一层一个都不接 · 经输入框的命令回调走到选事：← → Tab ⇧Tab ↑ ↓ ⇧↓ 回车 Esc · 打字照常筛 · 不选事时命令照常执行；用真的 CaptureBar 和临时数据）
// [POS]: 不占键盘鼠标就能验证编辑器逻辑；真实输入法的整条链路另由 scripts/e2e.sh 覆盖
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import FlodeaCore
import SwiftUI
import Testing
@testable import FlodeaApp

@MainActor
private func make() -> (EditorTextView, Editor.Coordinator) {
    let view = EditorTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 120))
    view.isRichText = false
    view.allowsUndo = true
    let editor = Editor(text: .constant(""), height: .constant(20), focus: 0, onReady: { _ in }, onSuggest: { _ in })
    let coordinator = Editor.Coordinator(editor)
    coordinator.view = view
    view.delegate = coordinator
    view.layoutManager?.delegate = coordinator
    return (view, coordinator)
}
private let nowhere = NSRange(location: NSNotFound, length: 0)

@MainActor @Suite struct EditorInputMethodTests {
    @Test func 组字期间_外面的旧值不会冲掉正在拼的字() {
        let (view, coordinator) = make()
        view.setMarkedText("nihao", selectedRange: NSRange(location: 5, length: 0), replacementRange: nowhere)
        #expect(view.hasMarkedText())
        // 这一刻外面的值还是空的（拼音没上屏，不算内容）。0.2.0 最初在这里把编辑器重置成空，中文因此打不出来。
        #expect(!coordinator.pull("", into: view))
        #expect(view.string == "nihao")
        #expect(view.hasMarkedText())
    }

    @Test func 选字上屏后_内容留在编辑器里() {
        let (view, coordinator) = make()
        view.setMarkedText("nihao", selectedRange: NSRange(location: 5, length: 0), replacementRange: nowhere)
        view.insertText("你好", replacementRange: view.markedRange())
        #expect(!view.hasMarkedText())
        #expect(view.string == "你好")
        coordinator.synced = view.string                    // textDidChange 做的事
        #expect(!coordinator.pull("你好", into: view))        // 外面和里面一致：不动
        #expect(view.string == "你好")
    }

    @Test func 连续拼两个词_前一个不丢() {
        let (view, coordinator) = make()
        for (pinyin, word) in [("nihao", "你好"), ("shijie", "世界")] {
            view.setMarkedText(pinyin, selectedRange: NSRange(location: pinyin.count, length: 0), replacementRange: nowhere)
            coordinator.pull(coordinator.synced, into: view)      // 组字期间界面刷新
            view.insertText(word, replacementRange: view.markedRange())
            coordinator.synced = view.string
        }
        #expect(view.string == "你好世界")
    }

    @Test func 组字期间不重排样式_上屏后中文仍有可显示的字体() {
        let (view, _) = make()
        view.setMarkedText("zhong", selectedRange: NSRange(location: 5, length: 0), replacementRange: nowhere)
        view.insertText("**中文**", replacementRange: view.markedRange())
        let font = view.textStorage?.attribute(.font, at: 2, effectiveRange: nil) as? NSFont
        #expect(font != nil)
        #expect(font.map { CTFontGetGlyphWithName($0, "uni4E2D" as CFString) != 0 || $0.coveredCharacterSet.contains("中".unicodeScalars.first!) } == true)
    }
}

@MainActor @Suite struct EditorSyncTests {
    @Test func 外面换了内容_写进编辑器_光标到末尾() {
        let (view, coordinator) = make()
        #expect(coordinator.pull("恢复的草稿", into: view))
        #expect(view.string == "恢复的草稿")
        #expect(view.selectedRange() == NSRange(location: 5, length: 0))
    }

    /// 30e：输入条开着时切到搜狗，搜狗有时只接上一半；切完再按 Tab 进选事，框里的字被从外面整个换掉，这时请输入法从头接一次，会话就重建好了。
    /// 外面每换一次内容就请一次；没换、组字期间都不请（组字期间换了会冲掉拼音）。
    @Test func 外面换了内容_请输入法从头接一次_没变和组字期间不请() {
        let (view, coordinator) = make()
        #expect(coordinator.pull("实验B1", into: view))
        #expect(view.inputRestarts == 1)
        #expect(coordinator.pull("", into: view))                 // 进选事：换成筛选的字
        #expect(view.inputRestarts == 2)
        #expect(!coordinator.pull("", into: view))
        #expect(view.inputRestarts == 2)
        view.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0), replacementRange: nowhere)
        #expect(!coordinator.pull("实验B1", into: view))
        #expect(view.inputRestarts == 2)
    }

    /// 30c / 30e：输入条开着时切到搜狗，搜狗有时只接上一半，拼音直接上屏成字母。系统换了输入法就等一下请输入法从头接一次；
    /// 连着换几次只做一次；组字期间不做。
    @Test func 系统换了输入法_等一下请输入法从头接一次_连换只做一次_组字时不做() async throws {
        let (view, _) = make()
        view.inputSourceChanged(after: 0.05)
        view.inputSourceChanged(after: 0.05)
        try await Task.sleep(for: .milliseconds(300))
        #expect(view.inputRestarts == 1)
        view.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0), replacementRange: nowhere)
        view.inputSourceChanged(after: 0.05)
        try await Task.sleep(for: .milliseconds(300))
        #expect(view.inputRestarts == 1)
    }

    @Test func 外面没变_不重写_光标不动() {
        let (view, coordinator) = make()
        coordinator.pull("一二三", into: view)
        view.setSelectedRange(NSRange(location: 1, length: 0))
        #expect(!coordinator.pull("一二三", into: view))
        #expect(view.selectedRange() == NSRange(location: 1, length: 0))
    }
}

/// 输入条不是键盘窗口时的第一下点击（1.10.1）：点过别的 App 再回来点输入框，光标要落在点的地方。
/// 实测（开发版、真鼠标、日志）：窗口不是键盘窗口时，系统的编辑器把这一下当成「只是点回来」，选区原样不动；输入条不激活本程序，点一下也不会自己变成键盘窗口。
/// 单测不走系统的按住跟踪（在单测里调编辑器的 mouseDown，测试进程会在测试结束后直接退出、不报结果，实测），
/// 只调 mouseDown 第一步的 claimClick；窗口用替身：报「不是键盘窗口」，被要求变成键盘窗口时只记一笔、不真拿键盘。
private final class StandInWindow: NSWindow {
    var key = false
    var askedForKey = 0
    override var isKeyWindow: Bool { key }
    override func makeKey() { askedForKey += 1 }          // 不真拿键盘：单测跑在有人正在用的桌面上
}

@MainActor @Suite struct EditorFirstClickTests {
    /// 和报的现象同一个形状：三行字、末尾换行（第 4 行是空行），光标停在第 3 行第 2 个字后面。
    private func rig() -> (EditorTextView, StandInWindow) {
        let window = StandInWindow(contentRect: NSRect(x: -4000, y: -4000, width: 386, height: 72), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let view = EditorTextView(frame: NSRect(x: 0, y: 0, width: 386, height: 72))
        view.font = Styler.font
        view.isRichText = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        window.contentView = view
        window.makeFirstResponder(view)
        view.load("早上整理 1 h\n读书 AB 写作心得 1 h\n画图练习 3 h\n")
        view.setSelectedRange(NSRange(location: 26, length: 0))
        return (view, window)
    }

    /// 第 n 行（0 起）开头的一下按下。
    private func press(_ view: EditorTextView, line: Int, flags: NSEvent.ModifierFlags = []) -> NSEvent {
        let height = view.layoutManager?.defaultLineHeight(for: Styler.font) ?? 18
        let at = view.convert(NSPoint(x: 2, y: height * (CGFloat(line) + 0.5)), to: nil)
        return NSEvent.mouseEvent(with: .leftMouseDown, location: at, modifierFlags: flags, timestamp: 0,
                                  windowNumber: view.window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    @Test func 不是键盘窗口时_第一下就把键盘拿回来_光标落在点的地方() {
        let (view, window) = rig()
        #expect(view.acceptsFirstMouse(for: nil))              // 窗口不是键盘窗口时也把这一下交给编辑器
        #expect(view.claimClick(press(view, line: 3)))          // 第 4 行：末尾的空行
        #expect(window.askedForKey == 1)
        #expect(view.selectedRange() == NSRange(location: 33, length: 0))
        #expect(view.claimClick(press(view, line: 1)))          // 有字的一行也一样
        #expect(view.selectedRange() == NSRange(location: 9, length: 0))
    }

    @Test func 已经是键盘窗口_或按着修饰键_不插手() {
        let (view, window) = rig()
        window.key = true
        #expect(!view.claimClick(press(view, line: 3)))         // 平常的点击全交给系统
        window.key = false
        #expect(!view.claimClick(press(view, line: 1, flags: .shift)))     // ⇧ 点是扩选
        #expect(!view.claimClick(press(view, line: 1, flags: .control)))   // ⌃ 点是右键菜单
        #expect(window.askedForKey == 0)
        #expect(view.selectedRange() == NSRange(location: 26, length: 0))
    }
}

@MainActor @Suite struct EditorCommandTests {
    @Test func 加粗选中的字_再按去掉() {
        let (view, _) = make()
        view.insertText("这是重点", replacementRange: nowhere)
        view.setSelectedRange(NSRange(location: 2, length: 2))
        view.apply(.bold)
        #expect(view.string == "这是**重点**")
        view.apply(.bold)
        #expect(view.string == "这是重点")
    }

    @Test func 删除线_按快捷键套上_再按去掉_没选中插一对() {
        let (view, _) = make()
        view.insertText("这是旧的", replacementRange: nowhere)
        view.setSelectedRange(NSRange(location: 2, length: 2))
        #expect(view.format(code: 7, flags: [.command, .shift]))             // ⇧⌘X
        #expect(view.string == "这是~~旧的~~")
        #expect(view.format(code: 7, flags: [.command, .shift]))
        #expect(view.string == "这是旧的")
        #expect(!view.format(code: 7, flags: .command))                      // ⌘X 还是剪切
        view.caretToEnd()
        view.apply(.strike)
        #expect(view.string == "这是旧的~~~~")
        #expect(view.selectedRange() == NSRange(location: 6, length: 0))
    }

    @Test func 删除线_只划中间的字_和加粗叠用_跨行不划() {
        let (view, _) = make()
        view.insertText("**重~~价格~~点** ~~甲\n乙~~", replacementRange: nowhere)
        let struck: (Int) -> Bool = { (view.textStorage?.attribute(.strikethroughStyle, at: $0, effectiveRange: nil) as? Int ?? 0) != 0 }
        #expect((0..<(view.string as NSString).length).filter(struck) == [5, 6])          // 只有「价格」，标记和别的字都不划
        let font = view.textStorage?.attribute(.font, at: 5, effectiveRange: nil) as? NSFont
        #expect(font?.fontDescriptor.symbolicTraits.contains(.bold) == true)              // 划掉的字照样是粗的
    }

    @Test func 排版快捷键互不相同_也不占全局快捷键() {
        let keys = EditorTextView.Format.allCases.map { "\($0.key.code)-\($0.key.flags.rawValue)" }
        #expect(Set(keys).count == keys.count)
        let taken = [Flavor.release, .dev, .trial].flatMap { flavor in HotKeySlot.allCases.map { $0.standard(flavor).label } }
        #expect(!taken.contains("⇧⌘X"))
    }

    @MainActor @Test func 卡片上删除线画成划掉的_不露出标记() throws {
        let draw: (String) throws -> NSBitmapImageRep = { words in
            let renderer = ImageRenderer(content: cardText(words, font: 13, thumb: { _ in nil }, lit: nil).font(.system(size: 13)).strikethrough(false))
            return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        }
        let (plain, struck) = (try draw("划掉"), try draw("~~划掉~~"))
        #expect(plain.pixelsWide > 10 && plain.pixelsWide == struck.pixelsWide)           // 一样宽 = 波浪号没画出来
        #expect(plain.tiffRepresentation != struck.tiffRepresentation)                    // 多了一道线
    }

    @Test func 换行续列表_空项结束() {
        let (view, _) = make()
        view.insertText("- 苹果", replacementRange: nowhere)
        view.insertNewline(nil)
        view.insertText("香蕉", replacementRange: nowhere)
        view.insertNewline(nil)
        view.insertNewline(nil)
        view.insertText("结束", replacementRange: nowhere)
        #expect(view.string == "- 苹果\n- 香蕉\n结束")
    }

    @Test func 多行变编号列表() {
        let (view, _) = make()
        view.insertText("甲\n乙", replacementRange: nowhere)
        view.selectAll(nil)
        view.apply(.numbers)
        #expect(view.string == "1. 甲\n2. 乙")
    }

    @Test func 标签补全_把已打的前缀换成完整标签() {
        let (view, _) = make()
        view.insertText("想法 #选", replacementRange: nowhere)
        view.acceptTag("选题", replacing: "选")
        #expect(view.string == "想法 #选题 ")
    }

    @Test func 工具栏的井号_前面不是空白就补空格() {
        let (view, _) = make()
        view.insertText("想法", replacementRange: nowhere)
        view.insertTag()
        #expect(view.string == "想法 #")
    }
}

@MainActor @Suite struct EditorHeightTests {
    /// 一行大约能放多少个「字」：先量出来，免得写死。
    private func fill(_ view: EditorTextView) -> String {
        var text = ""
        let one = Editor.Coordinator.height(for: view) ?? 0
        while (Editor.Coordinator.height(for: view) ?? 0) <= one + 1, text.count < 400 {
            text += "字"
            view.string = text
        }
        return String(text.dropLast())                 // 恰好还在第一行
    }

    @Test func 拼音组字折到第二行_输入框需要的高度立刻变成两行() {
        let (view, _) = make()
        view.font = Styler.font
        view.textContainer?.widthTracksTextView = true
        view.string = fill(view)
        let oneLine = Editor.Coordinator.height(for: view) ?? 0
        view.caretToEnd()
        view.setMarkedText("dongdong", selectedRange: NSRange(location: 8, length: 0), replacementRange: nowhere)
        let composing = Editor.Coordinator.height(for: view) ?? 0
        #expect(view.hasMarkedText())
        #expect(composing > oneLine * 1.5)              // 组字期间就已经算出两行，不用等字上屏
    }

    @Test func 高度有上限_超过后不再长() {
        let (view, _) = make()
        view.font = Styler.font
        view.string = Array(repeating: "一行", count: 30).joined(separator: "\n")
        let line = view.layoutManager?.defaultLineHeight(for: Styler.font) ?? 0
        #expect(abs((Editor.Coordinator.height(for: view) ?? 0) - line * Editor.maxLines) < 0.5)
    }
}

@Suite struct ClickAwayTests {
    @Test func 写了字再点别处_算有没存的内容_输入条留着() {
        #expect(CaptureState.hasUnsaved("写到一半", baseline: ""))
        #expect(CaptureState.hasUnsaved("ds", baseline: ""))                 // 拼音还在组字也算
        #expect(CaptureState.hasUnsaved("原文 加了几个字", baseline: "原文"))
    }

    @Test func 没写字或没改动_点别处就收起() {
        #expect(!CaptureState.hasUnsaved("", baseline: ""))
        #expect(!CaptureState.hasUnsaved("  \n", baseline: ""))
        #expect(!CaptureState.hasUnsaved("原文\n", baseline: "原文"))
    }
}

@MainActor @Suite struct ThingChoiceTests {
    private func state(using thing: String) -> CaptureState {
        let state = CaptureState()
        state.things = ["App 设计", "未分组", "生活", "旅行", "周报", "读书笔记", "健身计划", "写作", "AI 工具", "Flodea", "读书笔记Draft"]
        state.thing = thing
        return state
    }

    @Test func 选事_全部都在_正在用的排第一_其余保持最近的先后() {
        let names = state(using: "旅行").options.map(\.name)
        #expect(names.count == 11)                                             // 0.5.0 以前只摆得出前 7 件
        #expect(Array(names.prefix(4)) == ["旅行", "App 设计", "未分组", "生活"])
    }

    @Test func 选事_打字筛选_没有的名字末尾给新建() {
        let s = state(using: "旅行")
        s.query = "读书"
        #expect(s.options.map(\.name) == ["读书笔记", "读书笔记Draft", "读书"])   // 筛到两件，也可以就叫「读书」新建一件
        #expect(s.options.map(\.isNew) == [false, false, true])
        s.query = "新的事"
        #expect(s.options.map(\.name) == ["新的事"] && s.options[0].isNew)
        s.query = "flodea"
        #expect(s.options.map(\.name) == ["Flodea"] && !s.options[0].isNew)   // 只差大小写：就是已有的那件，不给新建
    }
}

@MainActor @Suite struct ThingHighlightTests {
    @Test func 没打字_高亮在正在用的那件上_打了字_落在要换去的那件上() {
        let s = CaptureState()
        s.things = ["App 设计", "读书笔记Draft", "读书笔记", "生活"]
        s.thing = "读书笔记Draft"
        s.query = ""
        #expect(s.options[s.highlight].name == "读书笔记Draft")
        s.query = "读书"
        #expect(s.options[s.highlight].name == "读书笔记")                     // 不是停在正在用的那件上
        s.query = "读书笔记Draft"
        #expect(s.options[s.highlight].name == "读书笔记Draft")               // 只筛到正在用的：就它
        s.query = "全新的"
        #expect(s.options[s.highlight].isNew)
    }

    /// 实测 29c（1.4.0）：正在用的是「周报」，打「周」回车，新建了一件「周」。
    /// 点「记到」和按 Tab 进的是同一个 togglePicking，差别只在当时正在用的是哪件：
    /// 测试 4 那时正在用的是别的，「周报」不是正在用的，所以选中了它。
    @Test func 打的字只筛到正在用的那件_回车留在它上面_不新建() {
        let s = CaptureState()
        s.things = ["周报", "测试新事", "未分组"]
        s.thing = "周报"
        s.query = "周"
        #expect(s.options.map(\.name) == ["周报", "周"])                          // 「新建 周」照样摆着，可以走过去选
        #expect(s.options[s.highlight].name == "周报")
        #expect(!s.options[s.highlight].isNew)
    }

    @Test func 正在用的不是筛到的那件_打字回车选中筛到的() {          // 测试 4 的情形，原来就对
        let s = CaptureState()
        s.things = ["测试新事", "周报", "未分组"]
        s.thing = "测试新事"
        s.query = "周"
        #expect(s.options[s.highlight].name == "周报")
    }

    @Test func 筛到正在用的和别的_落在别的上面_没有匹配才落在新建上() {
        let s = CaptureState()
        s.things = ["周报", "周会", "生活"]
        s.thing = "周报"
        s.query = "周"
        #expect(s.options[s.highlight].name == "周会")
        s.query = "周会"                                                           // 打全一个已有的名字
        #expect(s.options[s.highlight].name == "周会")
        #expect(!s.options.contains { $0.isNew })
        s.query = "月报"                                                           // 什么都没筛到：新建
        #expect(s.options.count == 1 && s.options[s.highlight].isNew)
    }
}

@Suite struct ChipGridTests {
    // 三行：第一行 4 个，第二行 3 个，第三行 1 个（和真实数据 11 件事的排法是同一种形状）
    private let frames: [CGRect] = [
        CGRect(x: 0, y: 0, width: 120, height: 24), CGRect(x: 126, y: 0, width: 100, height: 24),
        CGRect(x: 232, y: 0, width: 60, height: 24), CGRect(x: 298, y: 0, width: 60, height: 24),
        CGRect(x: 0, y: 30, width: 70, height: 24), CGRect(x: 76, y: 30, width: 50, height: 24), CGRect(x: 132, y: 30, width: 200, height: 24),
        CGRect(x: 0, y: 60, width: 70, height: 24),
    ]

    @Test func 左右按顺序走_到头绕回() {
        #expect(ChipGrid.step(from: 0, by: 1, count: 8) == 1)
        #expect(ChipGrid.step(from: 7, by: 1, count: 8) == 0)
        #expect(ChipGrid.step(from: 0, by: -1, count: 8) == 7)
        #expect(ChipGrid.step(from: 0, by: 1, count: 0) == 0)
    }

    @Test func 上下换一行_落在横向最近的那个() {
        #expect(ChipGrid.row(from: 0, by: 1, frames: frames) == 4)       // 正下方
        #expect(ChipGrid.row(from: 3, by: 1, frames: frames) == 6)       // 右边的往下，落在下一行最靠近的
        #expect(ChipGrid.row(from: 6, by: -1, frames: frames) == 2)
        #expect(ChipGrid.row(from: 6, by: 1, frames: frames) == 7)       // 下一行只有一个，就去它那
        #expect(ChipGrid.row(from: 0, by: 1, frames: Array(frames.prefix(4))) == 0)   // 只有一行：不动
    }

    @Test func 最上一行往上_最下一行往下_都不动() {
        #expect(ChipGrid.row(from: 1, by: -1, frames: frames) == 1)
        #expect(ChipGrid.row(from: 7, by: 1, frames: frames) == 7)
        #expect(ChipGrid.row(from: 9, by: 1, frames: frames) == 9)       // 位置还没报上来：不动，不崩
    }
}

/// 在已有内容中间打字，光标留在刚打的字后面（1.4.1 前会跳到全文末尾：样式在改字的同一次编辑里给整段重上，
/// 系统按撑到全文的编辑范围摆光标）。凡是改了样式怎么上、什么时候上，这一组都要过。
@MainActor @Suite struct EditorCaretTests {
    private func start(_ text: String, caret: Int) -> (EditorTextView, Editor.Coordinator) {
        let (view, coordinator) = make()
        coordinator.pull(text, into: view)
        view.setSelectedRange(NSRange(location: caret, length: 0))
        return (view, coordinator)
    }
    private func type(_ chars: String, into view: EditorTextView) {
        for char in chars { view.insertText(String(char), replacementRange: view.selectedRange()) }
    }

    @Test func 标签前面直接打字_光标留在刚打的字后面() {
        let (view, _) = start("想法 #读书", caret: 3)
        type("ab1", into: view)
        #expect(view.string == "想法 ab1#读书")
        #expect(view.selectedRange() == NSRange(location: 6, length: 0))
    }

    @Test func 标签前面拼音上屏_光标留在字后面_组字时光标和拼音位置都对() {
        let (view, _) = start("想法 #读书", caret: 3)
        for (pinyin, word, at) in [("ni", "你", 3), ("hao", "好", 4)] {
            let length = (pinyin as NSString).length
            view.setMarkedText(pinyin, selectedRange: NSRange(location: length, length: 0), replacementRange: nowhere)
            #expect(view.markedRange() == NSRange(location: at, length: length))            // 候选框按这里定位
            #expect(view.selectedRange() == NSRange(location: at + length, length: 0))
            view.insertText(word, replacementRange: view.markedRange())
            #expect(view.selectedRange() == NSRange(location: at + 1, length: 0))
        }
        #expect(view.string == "想法 你好#读书")
    }

    @Test func 两个标签之间打字() {
        let (view, _) = start("#甲 #乙", caret: 3)
        type("xy", into: view)
        #expect(view.string == "#甲 xy#乙")
        #expect(view.selectedRange() == NSRange(location: 5, length: 0))
    }

    @Test func 标签中间打字() {
        let (view, _) = start("#读书 后面", caret: 2)
        type("x", into: view)
        #expect(view.string == "#读x书 后面")
        #expect(view.selectedRange() == NSRange(location: 3, length: 0))
    }

    @Test func 引用前面打字() {
        let text = "看 [[20261118-120000|那一条]]"
        let (view, _) = start(text, caret: 2)
        type("这", into: view)
        #expect(view.string == "看 这[[20261118-120000|那一条]]")
        #expect(view.selectedRange() == NSRange(location: 3, length: 0))
    }

    @Test func 标签前面删字() {
        let (view, _) = start("abc #xx", caret: 3)
        view.deleteBackward(nil)
        #expect(view.string == "ab #xx")
        #expect(view.selectedRange() == NSRange(location: 2, length: 0))
    }

    @Test func 标签前面粘贴() {
        let (view, _) = start("abc #xx", caret: 4)
        let board = NSPasteboard(name: NSPasteboard.Name("flodea-test-\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        board.clearContents()
        board.setString("粘贴的 ", forType: .string)
        view.board = board
        view.paste(nil)
        #expect(view.string == "abc 粘贴的 #xx")
        #expect(view.selectedRange() == NSRange(location: 8, length: 0))
    }

    @Test func 改字之后样式照上_标签变色_后面的中文仍有能显示的字体() {
        let (view, _) = start("想法 #读书", caret: 3)
        type("a ", into: view)                                  // 紧贴 # 的字会让它不再是标签（识别规则不变），所以带空格
        let storage = view.textStorage!
        let tag = (view.string as NSString).range(of: "#读书")
        #expect(storage.attribute(.foregroundColor, at: tag.location, effectiveRange: nil) as? NSColor == Ink.nsTint)
        let font = storage.attribute(.font, at: tag.location + 1, effectiveRange: nil) as? NSFont
        #expect(font.map { $0.coveredCharacterSet.contains("读".unicodeScalars.first!) } == true)
    }
}

/// 选事时的按键（1.4.3）：窗口那一层不再接走，按键先进输入框、经过输入法，输入法不要的，编辑器要执行命令前交回选事。
/// 1.4.2 实测：在窗口那一层接走 ⇧Tab、⇧↓，输入法只看到 Shift 按下又松开，搜狗当成单按 Shift 切成了英文（E3a / E3b）。
/// 这里驱动的是真的 CaptureBar（临时数据目录、单独的偏好域）和一个不开窗口的编辑器；真实输入法那一段要真按键实测。
@MainActor @Suite struct PickingKeyTests {
    /// 一套测试用的输入条：真的 CaptureBar + 放在一个不摆出来的窗口里的编辑器（窗口要留着，编辑器才在窗口里）。
    struct Rig {
        let bar: CaptureBar
        let view: EditorTextView
        let coordinator: Editor.Coordinator
        let window: NSWindow
        var last: Int { bar.state.options.count - 1 }
    }
    private func makeBar() throws -> Rig {
        Lang.shared.language = .zh
        let store = NoteStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("flodea-pick-\(UUID().uuidString)"), language: .zh)
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        for (offset, thing) in ["生活", "读书笔记", "周报"].enumerated() { try store.add(thing: thing, words: thing, now: base.addingTimeInterval(Double(offset))) }
        let model = Model(store: store, defaults: scratchDefaults(), board: NSPasteboard(name: NSPasteboard.Name("flodea-test-pick")))
        let bar = CaptureBar(model: model)
        bar.state.things = store.recentThings()
        bar.state.thing = "周报"
        bar.state.picking = true
        bar.state.chipFrames = [CGRect(x: 0, y: 0, width: 60, height: 24), CGRect(x: 70, y: 0, width: 60, height: 24), CGRect(x: 0, y: 30, width: 60, height: 24)]
        let view = EditorTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 120))
        view.isRichText = false
        let editor = Editor(text: .constant(""), height: .constant(20), focus: 0, onReady: { _ in }, onSuggest: { _ in },
                            onCommandKey: { [weak bar] in bar?.commandKey($0) ?? false })
        let coordinator = Editor.Coordinator(editor)
        coordinator.view = view
        view.delegate = coordinator
        // 按键要经过 interpretKeyEvents 才会变成编辑命令，这要编辑器在一个窗口里（窗口不摆出来、不接键盘）
        let window = NSWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.makeFirstResponder(view)
        return Rig(bar: bar, view: view, coordinator: coordinator, window: window)
    }

    private func key(_ code: UInt16, _ characters: String, _ flags: NSEvent.ModifierFlags = []) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                         characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!
    }
    private func arrow(_ code: UInt16, _ function: Int, _ flags: NSEvent.ModifierFlags = []) -> NSEvent {
        key(code, String(UnicodeScalar(UInt32(function))!.description), flags.union([.function, .numericPad]))
    }
    private var tab: NSEvent { key(Key.tab, "\t") }
    private var backTab: NSEvent { key(Key.tab, "\u{19}", .shift) }
    private var right: NSEvent { arrow(Key.right, NSRightArrowFunctionKey) }
    private var left: NSEvent { arrow(Key.left, NSLeftArrowFunctionKey) }
    private var down: NSEvent { arrow(Key.down, NSDownArrowFunctionKey) }
    private var up: NSEvent { arrow(Key.up, NSUpArrowFunctionKey) }
    private var shiftDown: NSEvent { arrow(Key.down, NSDownArrowFunctionKey, .shift) }
    private var enter: NSEvent { key(36, "\r") }
    private var escape: NSEvent { key(Key.escape, "\u{1b}") }

    @Test func 选事时_窗口那一层一个键都不接_输入法看得到完整的按键() throws {
        let rig = try makeBar(); let bar = rig.bar
        for event in [tab, backTab, right, left, up, down, shiftDown, enter, escape, key(Key.right, "", [.shift, .function])] {
            #expect(!bar.handle(event), "键码 \(event.keyCode) 被窗口那一层接走了")
        }
        #expect(bar.state.picking)                          // 一个都没动到选事
        #expect(bar.state.highlight == 0)
    }

    @Test func 不选事时_窗口那一层照旧_Tab_进选事() throws {
        let rig = try makeBar(); let bar = rig.bar
        bar.state.picking = false
        #expect(bar.handle(tab))
        #expect(bar.state.picking)
        #expect(!bar.handle(backTab))                        // 进了选事，接下来的 ⇧Tab 就不归窗口那一层了
    }

    @Test func 经输入框走到选事_左右_Tab_ShiftTab_在胶囊之间走() throws {
        let rig = try makeBar(); let bar = rig.bar; let view = rig.view
        #expect(Array(bar.state.options.map(\.name).prefix(3)) == ["周报", "读书笔记", "生活"], "\(bar.state.options.map(\.name))")
        view.keyDown(with: tab)
        #expect(bar.state.highlight == 1)
        view.keyDown(with: backTab)
        #expect(bar.state.highlight == 0)
        view.keyDown(with: backTab)
        #expect(bar.state.highlight == rig.last)             // 到头绕回
        view.keyDown(with: right)
        #expect(bar.state.highlight == 0)
        view.keyDown(with: left)
        #expect(bar.state.highlight == rig.last)
        #expect(view.string.isEmpty)                         // 没往筛选框里插 Tab、没动光标之外的东西
    }

    @Test func 经输入框走到选事_上下换一行_带Shift的方向键和不带的一样() throws {
        let rig = try makeBar(); let bar = rig.bar; let view = rig.view
        view.keyDown(with: down)
        #expect(bar.state.highlight == 2)                    // 第一行的第一个往下，落在第二行
        view.keyDown(with: up)
        #expect(bar.state.highlight == 0)
        view.keyDown(with: shiftDown)
        #expect(bar.state.highlight == 2)
        #expect(view.selectedRange().length == 0)            // ⇧↓ 没变成在筛选框里选字
    }

    @Test func 经输入框走到选事_回车选定_Esc_退出() throws {
        let rig = try makeBar(); let bar = rig.bar; let view = rig.view
        view.keyDown(with: tab)
        view.keyDown(with: enter)
        #expect(!bar.state.picking)
        #expect(bar.state.thing == "读书笔记")
        #expect(view.string.isEmpty)                         // 回车没变成换行
        bar.state.picking = true
        view.keyDown(with: escape)
        #expect(!bar.state.picking)
        #expect(bar.state.thing == "读书笔记")               // Esc 只退出，不换事
    }

    @Test func 选事时打字_照常进输入框去筛() throws {
        let rig = try makeBar(); let bar = rig.bar; let view = rig.view
        view.keyDown(with: key(0, "a"))
        #expect(view.string == "a")
        #expect(bar.state.picking)
    }

    @Test func 不选事时_输入框里的命令照常执行() throws {
        let rig = try makeBar(); let bar = rig.bar; let view = rig.view
        bar.state.picking = false
        view.string = "甲"
        view.setSelectedRange(NSRange(location: 1, length: 0))
        view.keyDown(with: key(36, "\r", .shift))            // ⇧↩ 换行，选事不插手
        #expect(view.string == "甲\n")
        view.keyDown(with: left)
        #expect(view.selectedRange().location == 1)
    }

    @Test func 选事的按键_只看键码_回车在没有候选时什么也不做() {
        let s = CaptureState()
        s.things = ["周报", "生活"]
        s.thing = "周报"
        #expect(s.pick(key: Key.tab, back: true) == .moved)
        #expect(s.highlight == 1)
        #expect(s.pick(key: Key.escape, back: false) == .leave)
        #expect(s.pick(key: 36, back: true) == .choose("生活"))   // ⇧↩ 也是选定
        #expect(s.pick(key: 0, back: false) == nil)               // 字母不归选事
        s.highlight = 9
        #expect(s.pick(key: 36, back: false) == .moved)
    }
}
