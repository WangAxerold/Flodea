// [INPUT]: FlodeaApp 的 Editor / EditorTextView / PictureAttachment（不摆窗口，直接驱动编辑器）· CaptureBar（KeyPanel.offstage：窗口不真摆出来）· FlodeaCore 的 NoteStore 与 Markup；临时数据目录与单独的偏好域、自己的剪贴板
// [OUTPUT]: 图片在文字里的位置（1.6.0）的回归测试。编辑器：正文里的图摆成胶囊、写回原样 · 插在光标处、多张按顺序连着插 · 编号随位置重排 · 退格一次删掉整张、能撤回 · 缩略图的叉和删胶囊是同一件事、能撤回 ·
//           排版命令（加粗、删除线）不弄丢图 · 剪切再粘贴图跟着字走 · 粘贴别处已没有的新图不留空胶囊 · 悬停的那张亮起来 · 胶囊旁边拼音组字和上屏（前后都试）· 改字后样式重排不丢图。
//           输入条：新图存在原位 · 图在中间的老条目改一次不挪 · 叉掉的图进废纸篓 · 没写完带图留作草稿。
//           贴到前台的执行器 PasteRunner（1.7.0）：按顺序贴、图带编号文件名和 PNG、贴完放回剪贴板 · 前台换了停 · 有人动键盘停 · 别人改了剪贴板不盖掉 · 一开始前台不对不贴 · 图读不出跳过 · 回执的话。
//           贴到前台的「备好」PasteArm（1.7.1）：到贴时取最新的、废纸篓里的跳过、顺序照备好时 · 10 分钟作废 · 提示的话中英 · ⌥↩ 按下时归谁
// [POS]: 不占键盘鼠标；真实拼音输入法和拖动的整条链路另由 scripts/e2e.sh 与真鼠标覆盖
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import FlodeaCore
import Testing
@testable import FlodeaApp

private let nowhere = NSRange(location: NSNotFound, length: 0)
private let fffc = "\u{FFFC}"

/// 一个装在没摆出来的窗口里的编辑器（窗口给它撤回用的 undoManager），图按链接给一张 1×1 的小图。
@MainActor
private final class Pad {
    let window: NSWindow
    let view: EditorTextView
    let coordinator: Editor.Coordinator
    var text = ""

    init(_ markdown: String = "", caret: Int? = nil) {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 160), styleMask: [.borderless], backing: .buffered, defer: true)
        view = EditorTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 140))
        view.isRichText = false
        view.allowsUndo = true
        window.contentView = view
        let editor = Editor(text: .constant(""), height: .constant(20), focus: 0, onReady: { _ in }, onSuggest: { _ in })
        coordinator = Editor.Coordinator(editor)
        coordinator.view = view
        view.delegate = coordinator
        view.layoutManager?.delegate = coordinator
        view.image = { _ in NSImage(size: NSSize(width: 1, height: 1)) }
        coordinator.pull(markdown, into: view)
        if let caret { view.setSelectedRange(NSRange(location: caret, length: 0)) }
    }

    var markdown: String { view.markdown }
    var caret: Int { view.selectedRange().location }
    var numbers: [Int] { chips.map(\.chip.number) }
    var chips: [PictureAttachment] {
        var out: [PictureAttachment] = []
        view.textStorage?.enumerateAttribute(.attachment, in: NSRange(location: 0, length: view.textStorage?.length ?? 0)) { value, _, _ in
            if let chip = value as? PictureAttachment { out.append(chip) }
        }
        return out
    }
}

private func board() -> NSPasteboard {
    let board = NSPasteboard(name: NSPasteboard.Name("flodea-test-pictures-\(UUID().uuidString)"))
    board.clearContents()
    return board
}

@MainActor @Suite struct PictureEditorTests {
    @Test func 正文里的图摆成胶囊_写回原样() {
        let words = "前 ![](../_附件/a-1.png) 中 ![](../_附件/a-2.png)"
        let pad = Pad(words)
        #expect(pad.view.string == "前 \(fffc) 中 \(fffc)")
        #expect(pad.markdown == words)
        #expect(pad.view.pictureLinks == ["../_附件/a-1.png", "../_附件/a-2.png"])
        #expect(pad.numbers == [1, 2])
    }

    @Test func 插在光标处_一次多张按顺序连着插_光标停在最后一张后面() {
        let pad = Pad("前后", caret: 1)
        pad.view.insertPictures(["a", "b"])
        #expect(pad.markdown == "前![](a)![](b)后")
        #expect(pad.caret == 3)
        #expect(pad.numbers == [1, 2])
    }

    @Test func 编号随位置重排() {
        let pad = Pad("甲![](x)乙", caret: 0)
        pad.view.insertPictures(["y"])                            // 插在最前面：它成了图 1，原来的变成图 2
        #expect(pad.view.pictureLinks == ["y", "x"])
        #expect(pad.chips.first { $0.link == "y" }?.chip.number == 1)
        #expect(pad.chips.first { $0.link == "x" }?.chip.number == 2)
    }

    @Test func 退格一次删掉整张图_能撤回() {
        let pad = Pad("前![](a)后", caret: 2)                       // 光标在胶囊后面
        pad.view.deleteBackward(nil)
        #expect(pad.markdown == "前后")
        #expect(pad.caret == 1)
        pad.window.undoManager?.undo()
        #expect(pad.markdown == "前![](a)后")
    }

    @Test func 缩略图的叉和删胶囊是同一件事_能撤回() {
        let pad = Pad("一![](a)二![](b)三", caret: 0)
        pad.view.removePicture("a")
        #expect(pad.markdown == "一二![](b)三")
        #expect(pad.numbers == [1])                                 // b 变成图 1
        pad.window.undoManager?.undo()
        #expect(pad.markdown == "一![](a)二![](b)三")
    }

    @Test func 选中带图的一段加粗_图不丢_位置不变() {
        let pad = Pad("看这里![](a)和那里")
        pad.view.setSelectedRange(NSRange(location: 0, length: 6))   // 「看这里」+ 胶囊 + 「和那」
        pad.view.apply(.bold)
        #expect(pad.markdown == "**看这里![](a)和那**里")
        #expect(pad.chips.count == 1)
    }

    @Test func 选中带图的一段划掉再去掉_图不丢_位置不变() {
        let pad = Pad("看这里![](a)和那里")
        pad.view.setSelectedRange(NSRange(location: 0, length: 6))
        pad.view.apply(.strike)
        #expect(pad.markdown == "~~看这里![](a)和那~~里")
        #expect(pad.chips.count == 1)
        pad.view.apply(.strike)
        #expect(pad.markdown == "看这里![](a)和那里")
        #expect(pad.chips.count == 1)
    }

    @Test func 剪切再粘贴_图跟着字走到新位置() {
        let pad = Pad("开头 ![](a)尾巴 结束")
        let clip = board()
        defer { clip.releaseGlobally() }
        pad.view.setSelectedRange(NSRange(location: 3, length: 3))   // 胶囊 + 「尾巴」
        #expect(pad.view.writeSelection(to: clip, types: pad.view.writablePasteboardTypes))
        #expect(clip.string(forType: .string) == "尾巴")              // 贴到别的程序只给字
        pad.view.insertText("", replacementRange: pad.view.selectedRange())     // 剪掉
        #expect(pad.markdown == "开头  结束")
        pad.view.board = clip
        pad.view.setSelectedRange(NSRange(location: 0, length: 0))
        pad.view.paste(nil)
        #expect(pad.markdown == "![](a)尾巴开头  结束")
        #expect(pad.numbers == [1])
    }

    @Test func 粘贴来的新图别处已经没有了_不留空胶囊() {
        let pad = Pad("", caret: 0)
        pad.view.image = { FreshLink.isFresh($0) ? nil : NSImage(size: NSSize(width: 1, height: 1)) }
        let clip = board()
        defer { clip.releaseGlobally() }
        clip.setString("字![](\(FreshLink.make()))![](../_附件/a-1.png)", forType: EditorTextView.fragment)
        pad.view.board = clip
        pad.view.paste(nil)
        #expect(pad.markdown == "字![](../_附件/a-1.png)")
    }

    @Test func 鼠标停着的那张亮起来_别的不亮() {
        let pad = Pad("![](a)![](b)")
        pad.view.hovered = "b"
        #expect(pad.chips.map(\.chip.lit) == [false, true])
        pad.view.hovered = nil
        #expect(pad.chips.map(\.chip.lit) == [false, false])
    }

    @Test func 改字之后重排样式_图还在() {
        let pad = Pad("![](a)", caret: 1)
        pad.view.insertText("**粗**", replacementRange: pad.view.selectedRange())
        #expect(pad.markdown == "![](a)**粗**")
        #expect(pad.chips.count == 1)
    }
}

@MainActor @Suite struct PictureInputMethodTests {
    @Test func 胶囊后面拼音组字_上屏_图和字都对_光标在字后面() {
        let pad = Pad("前![](a)", caret: 2)
        pad.view.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0), replacementRange: nowhere)
        #expect(pad.view.markedRange() == NSRange(location: 2, length: 2))           // 候选框按这里定位：紧跟在胶囊后面
        #expect(!pad.coordinator.pull("外面换了别的", into: pad.view))              // 组字期间外面不管推来什么，都不冲掉拼音、不重建胶囊
        #expect(pad.view.string == "前\(fffc)ni")
        #expect(pad.chips.count == 1)
        pad.view.insertText("你", replacementRange: pad.view.markedRange())
        #expect(pad.markdown == "前![](a)你")
        #expect(pad.caret == 3)
    }

    @Test func 胶囊前面拼音组字_上屏_图留在后面() {
        let pad = Pad("![](a)后", caret: 0)
        pad.view.setMarkedText("hao", selectedRange: NSRange(location: 3, length: 0), replacementRange: nowhere)
        #expect(pad.view.markedRange() == NSRange(location: 0, length: 3))
        pad.view.insertText("好", replacementRange: pad.view.markedRange())
        #expect(pad.markdown == "好![](a)后")
        #expect(pad.caret == 1)
        #expect(pad.numbers == [1])
    }

    @Test func 两张图之间连续拼两个词_都上屏_图不动() {
        let pad = Pad("![](a)![](b)", caret: 1)
        for (pinyin, word) in [("zhong", "中"), ("jian", "间")] {
            pad.view.setMarkedText(pinyin, selectedRange: NSRange(location: (pinyin as NSString).length, length: 0), replacementRange: nowhere)
            pad.view.insertText(word, replacementRange: pad.view.markedRange())
        }
        #expect(pad.markdown == "![](a)中间![](b)")
        #expect(pad.caret == 3)
    }

    @Test func 上屏后中文仍有能显示的字体_胶囊旁边也一样() {
        let pad = Pad("![](a)", caret: 1)
        pad.view.setMarkedText("zhong", selectedRange: NSRange(location: 5, length: 0), replacementRange: nowhere)
        pad.view.insertText("中", replacementRange: pad.view.markedRange())
        let font = pad.view.textStorage?.attribute(.font, at: 1, effectiveRange: nil) as? NSFont
        #expect(font.map { $0.coveredCharacterSet.contains("中".unicodeScalars.first!) || CTFontGetGlyphWithName($0, "uni4E2D" as CFString) != 0 } == true)
    }
}

/// 真的输入条 + 临时数据目录：图片存进条目时的位置。
@MainActor @Suite struct PictureSaveTests {
    @MainActor final class Rig {
        let bar: CaptureBar
        let store: NoteStore
        let view: NSView
        init() throws {
            KeyPanel.offstage = true
            Lang.shared.language = .zh
            store = NoteStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("flodea-pictures-\(UUID().uuidString)"), language: .zh)
            let model = Model(store: store, defaults: scratchDefaults(), board: NSPasteboard(name: NSPasteboard.Name("flodea-test-pictures")))
            bar = CaptureBar(model: model)
            view = try #require(bar.panel.contentView)
        }
        func settle() {
            RunLoop.main.run(until: Date().addingTimeInterval(0.15))
            view.layoutSubtreeIfNeeded()
        }
        var editor: EditorTextView { get throws { try #require(bar.state.editor) } }
        func png() -> FlodeaApp.Picture {
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 2, pixelsHigh: 2, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                       isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            return FlodeaApp.Picture(data: rep.representation(using: .png, properties: [:])!, ext: "png")
        }
    }

    @Test func 新图存在原位_一次两张按顺序() throws {
        let rig = try Rig()
        rig.bar.show(excerpt: "", source: Source())
        rig.settle()
        rig.bar.state.words = "窄屏上挤成两行，设计稿里一行放得下"
        rig.settle()
        let editor = try rig.editor
        editor.setSelectedRange(NSRange(location: 7, length: 0))     // 「窄屏上挤成两行」后面
        rig.bar.add([rig.png(), rig.png()])
        rig.settle()
        #expect(rig.bar.state.shots.count == 2)
        rig.bar.commit()
        let note = try #require(rig.store.all().first)
        #expect(note.words == "窄屏上挤成两行![](../_附件/\(note.id)-1.png)![](../_附件/\(note.id)-2.png)，设计稿里一行放得下")
        #expect(note.images.allSatisfy { FileManager.default.fileExists(atPath: rig.store.attachmentURL($0, of: note).path) })
    }

    @Test func 图在中间的老条目_改一次不挪到最后() throws {
        let rig = try Rig()
        var note = try rig.store.add(thing: "读书笔记", words: "占位")
        let link = try rig.store.saveAttachment(rig.png().data, ext: "png", for: note)
        note = try rig.store.update(note) { $0.words = "前面 ![](\(link)) 后面" }
        rig.bar.edit(note, beside: NSRect(x: 900, y: 100, width: 380, height: 660))
        rig.settle()
        let editor = try rig.editor
        editor.caretToEnd()
        editor.insertText("，补一句", replacementRange: editor.selectedRange())
        rig.settle()
        rig.bar.commit()
        #expect(rig.store.all().first?.words == "前面 ![](\(link)) 后面，补一句")
    }

    @Test func 改已有的才记修改时间_刚记下时补话不算_没改字也不算() throws {
        let rig = try Rig()
        rig.bar.show(excerpt: "", source: Source())
        rig.settle()
        rig.bar.state.words = "新记的一条"
        rig.bar.add([rig.png()])                                    // 刚记下的一条带图：存图要再写一次，那是记，不是改
        rig.settle()
        rig.bar.commit()
        var note = try #require(rig.store.all().first)
        #expect(note.edited == nil)
        rig.bar.edit(note, beside: NSRect(x: 900, y: 100, width: 380, height: 660))
        rig.settle()
        rig.bar.commit()                                            // 打开改、什么都没动就记下
        note = try #require(rig.store.all().first)
        #expect(note.edited == nil)
        rig.bar.edit(note, beside: NSRect(x: 900, y: 100, width: 380, height: 660))
        rig.settle()
        let editor = try rig.editor
        editor.caretToEnd()
        editor.insertText(" #改过", replacementRange: editor.selectedRange())
        rig.settle()
        rig.bar.commit()
        note = try #require(rig.store.all().first)
        #expect(note.edited != nil && note.time == note.edited)
    }

    @Test func 叉掉的图进废纸篓_链接也没了() throws {
        let rig = try Rig()
        var note = try rig.store.add(thing: "读书笔记", words: "占位")
        let link = try rig.store.saveAttachment(rig.png().data, ext: "png", for: note)
        note = try rig.store.update(note) { $0.words = "文字 ![](\(link))" }
        let file = rig.store.attachmentURL(link, of: note)
        rig.bar.edit(note, beside: NSRect(x: 900, y: 100, width: 380, height: 660))
        rig.settle()
        rig.bar.remove(link)
        rig.settle()
        rig.bar.commit()
        #expect(rig.store.all().first?.words == "文字")
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func 没写完带图_按Esc留作草稿_再打开图还在原位() throws {
        let rig = try Rig()
        rig.bar.show(excerpt: "", source: Source())
        rig.settle()
        rig.bar.state.words = "先截个图"
        rig.settle()
        try rig.editor.setSelectedRange(NSRange(location: 2, length: 0))
        rig.bar.add([rig.png()])
        rig.settle()
        let words = rig.bar.state.words
        #expect(Markup.images(in: words).count == 1 && words.hasPrefix("先截!["))
        _ = rig.bar.handle(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                                            characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: Key.escape)!)
        rig.bar.show(excerpt: "", source: Source())
        rig.settle()
        #expect(rig.bar.state.words == words)
        #expect(rig.bar.state.pictures[Markup.images(in: words)[0]]?.image != nil)
        rig.bar.commit()
        let note = try #require(rig.store.all().first)
        #expect(note.words == "先截![](../_附件/\(note.id)-1.png)个图")
    }
}

/// 贴到前台的执行器（1.7.0）：剪贴板、前台、发 ⌘V、等待、有没有被打断都注入，不碰系统剪贴板、不发按键。
@MainActor @Suite struct PasteRunnerTests {
    /// 每按一次 ⌘V 记下那一刻剪贴板里是什么：字，或「图:文件名:有没有 PNG」。
    @MainActor final class Rig {
        let board = NSPasteboard(name: NSPasteboard.Name("flodea-test-paste-\(UUID().uuidString)"))
        var seen: [String] = []
        var sends = 0
        var front: pid_t = 42
        var flag = false
        var window: PasteRunner.Look = .window("文稿", covered: false)
        var deaf: Set<Int> = []                     // 第几次 ⌘V 目标没读剪贴板（被对话框吃掉、焦点不在能贴的地方）
        var onSend: (Int) -> Void = { _ in }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("flodea-paste-test-\(UUID().uuidString)")
        lazy var runner = PasteRunner(env: .init(
            board: board,
            frontPID: { [unowned self] in self.front },
            look: { [unowned self] in self.window },
            send: { [unowned self] in
                self.sends += 1
                if self.deaf.contains(self.sends) { return }
                if let s = self.board.string(forType: .string) { self.seen.append(s) }
                else if let url = self.board.string(forType: .fileURL).flatMap(URL.init(string:)) {
                    self.seen.append("图:\(url.lastPathComponent):\(self.board.data(forType: .png) != nil)")
                }
                self.onSend(self.seen.count)
            },
            wait: { _ in },
            interrupted: { [unowned self] in self.flag }))
        init() { board.clearContents(); board.setString("原来的", forType: .string) }
        func png() -> String {
            let path = FileManager.default.temporaryDirectory.appendingPathComponent("flodea-paste-src-\(UUID().uuidString).png").path
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1, pixelsHigh: 1, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                       isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            try? rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
            return path
        }
    }

    @Test func 按顺序一段一段贴_图带编号文件名和PNG_贴完剪贴板放回() async {
        let rig = Rig()
        let steps: [CopyFormat.PasteStep] = [.text("前 [图 1]"), .image(path: rig.png(), name: "图 1.png"), .text(" 后")]
        let (outcome, restored) = await rig.runner.run(steps, target: 42, files: rig.dir)
        #expect(outcome == .done(images: 1))
        #expect(rig.seen == ["前 [图 1]", "图:图 1.png:true", " 后"])
        #expect(restored)
        #expect(rig.board.string(forType: .string) == "原来的")
    }

    @Test func 前台换了就停_停在哪说清楚_剪贴板放回() async {
        let rig = Rig()
        rig.onSend = { n in if n == 2 { rig.front = 7 } }
        let steps: [CopyFormat.PasteStep] = [.text("一"), .text("二"), .text("三"), .text("四")]
        let (outcome, restored) = await rig.runner.run(steps, target: 42, files: rig.dir)
        #expect(outcome == .stopped(step: 3, of: 4, why: .frontChanged))
        #expect(rig.seen == ["一", "二"])
        #expect(restored && rig.board.string(forType: .string) == "原来的")
    }

    @Test func 有人动了键盘鼠标就停_剪贴板放回() async {
        let rig = Rig()
        rig.onSend = { _ in rig.flag = true }
        let (outcome, restored) = await rig.runner.run([.text("一"), .text("二")], target: 42, files: rig.dir)
        #expect(outcome == .stopped(step: 2, of: 2, why: .userInput))
        #expect(restored && rig.board.string(forType: .string) == "原来的")
    }

    @Test func 中途别人往剪贴板放了东西_不盖掉它() async {
        let rig = Rig()
        rig.onSend = { n in if n == 1 { rig.board.clearContents(); rig.board.setString("你刚复制的", forType: .string); rig.flag = true } }
        let (outcome, restored) = await rig.runner.run([.text("一"), .text("二")], target: 42, files: rig.dir)
        #expect(outcome == .stopped(step: 2, of: 2, why: .userInput))
        #expect(!restored)
        #expect(rig.board.string(forType: .string) == "你刚复制的")
    }

    @Test func 一开始前台就不是目标_一段都不贴() async {
        let rig = Rig()
        rig.front = 7
        let (outcome, restored) = await rig.runner.run([.text("一")], target: 42, files: rig.dir)
        #expect(outcome == .stopped(step: 1, of: 1, why: .frontChanged))
        #expect(rig.seen.isEmpty && restored)
    }

    @Test func 图读不出来就跳过_字照贴() async {
        let rig = Rig()
        let (outcome, _) = await rig.runner.run([.text("看 [图 1]"), .image(path: "/nope/missing.png", name: "图 1.png"), .text("完")], target: 42, files: rig.dir)
        #expect(outcome == .done(images: 0))
        #expect(rig.seen == ["看 [图 1]", "完"])
    }

    @Test func 贴完一段前台弹出对话框就停_停在这一段_后面不贴_剪贴板放回() async {
        let rig = Rig()
        rig.onSend = { n in if n == 2 { rig.window = .window("文稿", covered: true) } }       // 文本编辑贴进图 1 后弹「转换成 RTFD」
        let steps: [CopyFormat.PasteStep] = [.text("一 [图 1]"), .image(path: rig.png(), name: "图 1.png"), .text("二"), .text("三"), .text("四")]
        let (outcome, restored) = await rig.runner.run(steps, target: 42, files: rig.dir)
        #expect(outcome == .stopped(step: 2, of: 5, why: .dialog))
        #expect(rig.seen == ["一 [图 1]", "图:图 1.png:true"])
        #expect(restored && rig.board.string(forType: .string) == "原来的")
    }

    @Test func 焦点窗口换了就停() async {
        let rig = Rig()
        rig.onSend = { n in if n == 1 { rig.window = .window("另一个文稿", covered: false) } }
        let (outcome, _) = await rig.runner.run([.text("一"), .text("二")], target: 42, files: rig.dir)
        #expect(outcome == .stopped(step: 1, of: 2, why: .windowChanged))
        #expect(rig.seen == ["一"])
    }

    @Test func 一开始就挂着对话框_一段都不贴() async {
        let rig = Rig()
        rig.window = .window("文稿", covered: true)
        let (outcome, restored) = await rig.runner.run([.text("一")], target: 42, files: rig.dir)
        #expect(outcome == .stopped(step: 1, of: 1, why: .dialog))
        #expect(rig.sends == 0 && restored)
    }

    @Test func 读不到窗口的应用照样贴完_中途一时读不到也不停() async {
        let rig = Rig()
        rig.window = .unknown
        let steps: [CopyFormat.PasteStep] = [.text("一"), .image(path: rig.png(), name: "图 1.png"), .text("二")]
        #expect(await rig.runner.run(steps, target: 42, files: rig.dir).outcome == .done(images: 1))
        let other = Rig()
        other.onSend = { n in if n == 1 { other.window = .unknown } }
        #expect(await other.runner.run([.text("一"), .text("二")], target: 42, files: other.dir).outcome == .done(images: 0))
    }

    @Test func 目标没读走这一段_停在这一段_不报成功() async {
        let rig = Rig()
        rig.window = .unknown                                       // 读不到窗口时，没读走是唯一的证据
        rig.deaf = [3]
        let steps: [CopyFormat.PasteStep] = [.text("一"), .image(path: rig.png(), name: "图 1.png"), .text("二"), .image(path: rig.png(), name: "图 2.png")]
        let (outcome, restored) = await rig.runner.run(steps, target: 42, files: rig.dir)
        #expect(outcome == .stopped(step: 3, of: 4, why: .notTaken))
        #expect(rig.sends == 3 && rig.seen == ["一", "图:图 1.png:true"])
        #expect(restored && rig.board.string(forType: .string) == "原来的")
    }

    @Test func 窗口不对的判断_哪头读不到都不算() {
        let doc = PasteRunner.Look.window("文稿", covered: false)
        #expect(PasteRunner.trouble(from: doc, to: doc) == nil)
        #expect(PasteRunner.trouble(from: doc, to: .window("文稿", covered: true)) == .dialog)
        #expect(PasteRunner.trouble(from: doc, to: .window("表单", covered: true)) == .dialog)
        #expect(PasteRunner.trouble(from: doc, to: .window("别的", covered: false)) == .windowChanged)
        #expect(PasteRunner.trouble(from: doc, to: .unknown) == nil)
        #expect(PasteRunner.trouble(from: .unknown, to: .window("别的", covered: false)) == nil)
    }

    @Test func 回执的话_贴完_停下_剪贴板没放回() {
        Lang.shared.language = .zh
        #expect(PasteToFront.receipt(.done(images: 3), restored: true, app: "Claude").0 == "已贴到 Claude · 3 张图")
        let stopped = PasteToFront.receipt(.stopped(step: 3, of: 7, why: .frontChanged), restored: true, app: "Claude")
        #expect(stopped.0 == "贴到第 3 段（共 7 段）时停了：前台换成了别的应用" && stopped.1)
        #expect(PasteToFront.receipt(.done(images: 0), restored: false, app: "文本编辑").0.hasSuffix("没有动它"))
        #expect(PasteToFront.receipt(.stopped(step: 2, of: 5, why: .dialog), restored: true, app: "文本编辑").0 == "贴到第 2 段（共 5 段）时停了：前台弹出了对话框")
        #expect(PasteToFront.receipt(.stopped(step: 4, of: 6, why: .notTaken), restored: true, app: "Claude") == ("贴到第 4 段（共 6 段）时停了：它没有接住这一段", true))
    }
}

/// 贴到前台的「备好」（1.7.1）：按名字记、到贴的时候取最新的；10 分钟作废；提示的话；⌥↩ 按下时归谁。
@MainActor @Suite struct PasteArmTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func note(_ id: String, _ words: String, thing: String = "t") -> Note { Note(id: id, thing: thing, created: now, words: words) }

    @Test func 到贴的时候取最新的_改过的贴改过的_换了事照样找得到_进了废纸篓的跳过_顺序照备好时() {
        let arm = PasteArm([note("a", "甲"), note("b", "乙"), note("c", "丙")], now: now)
        let later = [note("c", "丙改过了", thing: "别的事"), note("a", "甲")]          // b 进了废纸篓；c 改了字、换了事
        #expect(arm.resolve(in: later).map(\.words) == ["甲", "丙改过了"])
        #expect(arm.resolve(in: []).isEmpty)
    }

    @Test func 十分钟没用就作废() {
        let arm = PasteArm([note("a", "甲")], now: now)
        #expect(!arm.expired(at: now.addingTimeInterval(9 * 60)))
        #expect(arm.expired(at: now.addingTimeInterval(10 * 60)))
    }

    @Test func 提示的话_中英文() {
        Lang.shared.language = .zh
        #expect(PasteArm.label(3) == "已备好 3 条 · 到要贴的地方按 ⌥↩")
        Lang.shared.language = .en
        #expect(PasteArm.label(1) == "1 note ready · press ⌥↩ where you want it")
        Lang.shared.language = .zh
    }

    @Test func 回执的语气_各有各的图标_只有做成了是绿勾() {
        let tones: [Receipt.Tone] = [.done, .failed, .busy, .ready, .undone]
        #expect(Set(tones.map(\.symbol)).count == tones.count)
        #expect(Receipt.Tone.undone.symbol != Receipt.Tone.done.symbol)        // 「已取消」「已作废」不再是绿勾（1.7.2）
        #expect(Receipt(message: "x", failed: true).tone == .failed)
        #expect(Receipt(message: "x", failed: false).tone == .done)
    }

    @Test func 备好期间按下OptionReturn_在自己的输入条里照旧换行_在浮窗里换备_别处才真贴() {
        #expect(PasteArm.route(barHasKeyboard: true, panelHasKeyboard: false) == .newlineInBar)
        #expect(PasteArm.route(barHasKeyboard: false, panelHasKeyboard: true) == .rearm)
        #expect(PasteArm.route(barHasKeyboard: false, panelHasKeyboard: false) == .paste)
        #expect(PasteToFront.shortcut.label == "⌥↩")
    }
}
