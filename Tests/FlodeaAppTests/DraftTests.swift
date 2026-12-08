// [INPUT]: FlodeaApp 的 CaptureBar（KeyPanel.offstage：窗口不真摆出来）/ DraftBox / Draft / Model；FlodeaCore 的 NoteStore 与 Markup；临时数据目录、临时草稿目录、单独的偏好域、自己的剪贴板
// [OUTPUT]: 输入条草稿落盘的回归测试（1.11.0）：停手半秒落盘、重开（新建一个输入条 = 程序被关掉后重开）读回 · Esc 立刻落盘 · 点别处收起时最后一下不等半秒 · 记下 / 不要草稿 / 改已有的按 Esc 清掉 · 带图（图和它在文字里的位置）· 改已有的没记下的改动重开后接着改、那一条不被悄悄改、放弃回原样 · 那一条不在了退成新想法的草稿 · 补摘录的话接着那一条 · 坏文件当作没有 · 文件只有本人能读写 · 预览和不给草稿目录的单测不存 · 日志不记内容
// [POS]: 驱动真的 CaptureBar，不发按键、不摆窗口；真的强制结束进程那一段（kill -9 后重开）在开发版上真按键验
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import FlodeaCore
import Testing
@testable import FlodeaApp

@MainActor @Suite struct DraftTests {
    /// 一份临时数据目录 + 一份临时草稿目录。restart() = 程序被关掉后重开：新的 Model、新的输入条，同一份数据和草稿。
    @MainActor final class Rig {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("flodea-draft-\(UUID().uuidString)")
        let store: NoteStore
        let box: DraftBox
        var bar: CaptureBar
        init() {
            KeyPanel.offstage = true
            Lang.shared.language = .zh
            store = NoteStore(root: root.appendingPathComponent("data"), language: .zh)
            box = DraftBox(folder: root.appendingPathComponent("data.drafts"))
            bar = Rig.make(store, box)
        }
        static func make(_ store: NoteStore, _ box: DraftBox) -> CaptureBar {
            let model = Model(store: store, defaults: scratchDefaults(), board: NSPasteboard(name: NSPasteboard.Name("flodea-test-drafts")))
            return CaptureBar(model: model, drafts: box)
        }
        func restart() { bar = Rig.make(store, box) }          // 旧的不收起、不记下，直接扔掉：相当于被强制结束
        func wait(_ seconds: Double = 0.8) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
        func file(_ name: String) -> URL { box.folder.appendingPathComponent(name) }
        var notes: [Note] { store.all() }
        func png() -> FlodeaApp.Picture {
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 2, pixelsHigh: 2, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                       isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            return FlodeaApp.Picture(data: rep.representation(using: .png, properties: [:])!, ext: "png")
        }
        func escape() {
            _ = bar.handle(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                                            characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: Key.escape)!)
        }
    }

    @Test func 记新想法_停手半秒落盘_被强制结束后重开还在() {
        let rig = Rig()
        rig.bar.show(excerpt: "", source: Source())
        rig.bar.state.words = "第一行\n第二行还没写完"
        #expect(!FileManager.default.fileExists(atPath: rig.file("new.json").path))      // 还在打：不是每个字都写
        rig.wait()
        #expect(FileManager.default.fileExists(atPath: rig.file("new.json").path))
        rig.restart()
        rig.bar.show(excerpt: "", source: Source())
        #expect(rig.bar.state.words == "第一行\n第二行还没写完")
        #expect(rig.bar.state.fromDraft)                        // 走「上次没写完的」那一条路：提示和「清空」照旧
        rig.bar.commit()
        #expect(rig.notes.map(\.words) == ["第一行\n第二行还没写完"])
        #expect(!FileManager.default.fileExists(atPath: rig.file("new.json").path))     // 记下了：清掉
        rig.restart()
        rig.bar.show(excerpt: "", source: Source())
        #expect(rig.bar.state.words.isEmpty)
    }

    @Test func Esc_立刻落盘_不要草稿_清掉() {
        let rig = Rig()
        rig.bar.show(excerpt: "", source: Source())
        rig.bar.state.words = "按了 Esc"
        rig.escape()                                            // 不等半秒
        #expect(rig.box.read(note: nil)?.draft.words == "按了 Esc")
        rig.wait()                                              // 收起之后那一下不再写回去
        rig.restart()
        rig.bar.show(excerpt: "", source: Source())
        #expect(rig.bar.state.words == "按了 Esc")
        rig.bar.state.fromDraft = true
        rig.bar.clearDraft()
        #expect(rig.box.read(note: nil) == nil)
    }

    @Test func 点别处收起时_最后一下不等半秒() {
        let rig = Rig()
        rig.bar.show(excerpt: "", source: Source())
        rig.bar.state.words = "写了又删"
        rig.wait()
        rig.bar.state.words = ""                                // 删光了马上点别处：收起
        rig.wait(0.15)                                          // 编辑器跟上（不到半秒，自动存还没来）
        #expect(rig.box.read(note: nil)?.draft.words == "写了又删")
        rig.bar.clickedElsewhere()
        #expect(!rig.bar.isVisible)
        #expect(rig.box.read(note: nil) == nil)                 // 硬盘上不留删掉的字
    }

    @Test func 带图_图和位置都在_记下后图在原位() throws {
        let rig = Rig()
        rig.bar.show(excerpt: "", source: Source())
        rig.wait(0.15)
        rig.bar.state.words = "先截个图"
        rig.wait(0.15)
        try #require(rig.bar.state.editor).setSelectedRange(NSRange(location: 2, length: 0))
        rig.bar.add([rig.png()])
        rig.wait()
        let words = rig.bar.state.words
        #expect(words.hasPrefix("先截![](flodea-new:"))
        rig.restart()
        rig.bar.show(excerpt: "", source: Source())
        rig.wait(0.15)
        #expect(rig.bar.state.words == words)
        #expect(rig.bar.state.pictures[Markup.images(in: words)[0]]?.image != nil)
        rig.bar.commit()
        let note = try #require(rig.notes.first)
        #expect(note.words == "先截![](../_附件/\(note.id)-1.png)个图")
        #expect(((try? FileManager.default.contentsOfDirectory(atPath: rig.file("pictures").path)) ?? []).isEmpty)   // 草稿的图跟着清掉
    }

    @Test func 改已有的_没记下的改动重开后接着改_那一条不被悄悄改() throws {
        let rig = Rig()
        let note = try rig.store.add(thing: "未分组", words: "原来的话")
        rig.bar.edit(note, beside: .zero)
        rig.bar.state.words = "原来的话，改了一半"
        rig.wait()
        rig.restart()
        #expect(rig.notes.first?.words == "原来的话")              // 磁盘上那一条没动
        rig.bar.show(excerpt: "", source: Source())             // 下次打开输入条：接着改这一条
        #expect(rig.bar.state.resumed && rig.bar.state.editing)
        #expect(rig.bar.state.words == "原来的话，改了一半")
        rig.bar.commit()
        #expect(rig.notes.map(\.words) == ["原来的话，改了一半"])
        #expect(rig.notes.first?.edited != nil)                 // 是改，不是新记
        #expect(rig.box.pending().isEmpty)
    }

    @Test func 改已有的_放弃回原样_按Esc也清掉() throws {
        let rig = Rig()
        let note = try rig.store.add(thing: "未分组", words: "原来的话")
        rig.bar.edit(note, beside: .zero)
        rig.bar.state.words = "改坏了"
        rig.wait()
        rig.restart()
        rig.bar.edit(note, beside: .zero)                       // 从浮窗再点开这一条：也接着改
        #expect(rig.bar.state.resumed && rig.bar.state.words == "改坏了")
        rig.bar.discardResumed()
        #expect(rig.bar.state.words == "原来的话" && !rig.bar.state.resumed)
        #expect(rig.box.pending().isEmpty)
        rig.bar.state.words = "又改了"
        rig.wait()
        #expect(rig.box.pending().count == 1)
        rig.escape()                                            // 改已有的时 Esc = 放弃这次打的字
        #expect(rig.box.pending().isEmpty)
        #expect(rig.notes.first?.words == "原来的话")
    }

    @Test func 改已有的_那一条不在了_退成新想法的草稿() throws {
        let rig = Rig()
        let note = try rig.store.add(thing: "未分组", words: "原来的话")
        rig.bar.show(excerpt: "", source: Source())
        rig.bar.state.words = "另一段没写完的"
        rig.escape()
        rig.bar.edit(note, beside: .zero)
        rig.bar.state.words = "原来的话，补了一句"
        rig.wait()
        rig.restart()
        try rig.store.trash(note)
        rig.bar.show(excerpt: "", source: Source())
        #expect(!rig.bar.state.resumed && rig.bar.state.fromDraft)
        #expect(rig.bar.state.words == "另一段没写完的\n\n原来的话，补了一句")      // 一个字不丢
        #expect(rig.box.pending().isEmpty)
    }

    @Test func 补摘录的话_重开后接着那一条_记下并进去() throws {
        let rig = Rig()
        rig.bar.show(excerpt: "抓来的一段", source: Source())
        rig.bar.state.words = "我的看法"
        rig.wait()
        rig.restart()
        #expect(rig.notes.map(\.words) == [""])                 // 摘录早已存好，补的话还没并进去
        rig.bar.show(excerpt: "", source: Source())
        #expect(rig.bar.state.resumed && !rig.bar.state.editing)
        #expect(rig.bar.state.excerpt == "抓来的一段" && rig.bar.state.words == "我的看法")
        rig.bar.commit()
        #expect(rig.notes.count == 1)
        #expect(rig.notes.first?.words == "我的看法" && rig.notes.first?.edited == nil)
        #expect(rig.box.pending().isEmpty)
    }

    @Test func 坏文件_当作没有_照常打开() throws {
        let rig = Rig()
        try FileManager.default.createDirectory(at: rig.box.folder, withIntermediateDirectories: true)
        try Data("{\"words\": 半截".utf8).write(to: rig.file("new.json"))
        try Data("not json".utf8).write(to: rig.file("note-2026-01-01-0000-00.json"))
        rig.restart()
        rig.bar.show(excerpt: "", source: Source())
        #expect(rig.bar.isVisible && rig.bar.state.words.isEmpty && !rig.bar.state.resumed)
    }

    @Test func 文件只有本人能读写() throws {
        let rig = Rig()
        rig.bar.show(excerpt: "", source: Source())
        rig.bar.add([rig.png()])
        rig.bar.state.words += "带图"
        rig.wait()
        func mode(_ url: URL) -> Int { (try? FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int) ?? -1 }
        #expect(mode(rig.box.folder) == 0o700)
        #expect(mode(rig.file("new.json")) == 0o600)
        let picture = try #require(try FileManager.default.contentsOfDirectory(atPath: rig.file("pictures").path).first)
        #expect(mode(rig.file("pictures/" + picture)) == 0o600)
    }

    @Test func 不给草稿目录_不存() {
        KeyPanel.offstage = true
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("flodea-draft-none-\(UUID().uuidString)")
        let model = Model(store: NoteStore(root: root, language: .zh), defaults: scratchDefaults(), board: NSPasteboard(name: NSPasteboard.Name("flodea-test-drafts")))
        let bar = CaptureBar(model: model)                      // 预览（PreviewDelegate）和别的单测都这样建
        #expect(bar.drafts == nil)
        bar.show(excerpt: "", source: Source())
        bar.state.words = "不落盘"
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))
        bar.commit()
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("new.json").path))
    }

    @Test func 日志只记动作和字数_不记内容() throws {
        let rig = Rig()
        let secret = "日志里不该有的原话-\(UUID().uuidString)"
        rig.bar.show(excerpt: "", source: Source())
        rig.bar.state.words = secret
        rig.escape()
        rig.restart()
        rig.bar.show(excerpt: "", source: Source())
        let log = (try? String(contentsOf: Config.logFile(), encoding: .utf8)) ?? ""
        #expect(log.contains("草稿：存了新想法"))
        #expect(!log.contains(secret))
    }
}
