// [INPUT]: FlodeaCore 的 Language / NoteStore / Config（两个特殊目录的各种叫法）；临时目录
// [OUTPUT]: 语言的回归测试：取值顺序（环境变量 > 用户选的 > 系统首选语言 > English）· 语言代码怎么认 ·
//           未分组与附件目录：新建按语言起名 · 已有的哪种叫法都认（老用户的「未分组」照常用、不另建 Inbox）· 别名落到已有的那个 · 真有同名普通目录时不吞掉它
// [POS]: FlodeaCore 的语言与磁盘命名测试；每个测试都把语言显式传进去，不改全局的 Language.current，并行跑也不互相干扰
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import Foundation
import Testing
@testable import FlodeaCore

private func emptyRoot() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("flodea-lang-\(UUID().uuidString)")
}
private func folders(_ root: URL) -> [String] {
    ((try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []).sorted()
}

@Suite struct LanguageChoiceTests {
    @Test func 取值顺序_环境变量_用户选的_系统_最后英文() {
        #expect(Language.resolve(choice: "en", environment: ["FLODEA_LANG": "zh"], preferred: ["en-US"]) == .zh)
        #expect(Language.resolve(choice: "en", environment: [:], preferred: ["zh-Hans-CN"]) == .en)
        #expect(Language.resolve(choice: nil, environment: [:], preferred: ["zh-Hans-CN", "en-CN"]) == .zh)
        #expect(Language.resolve(choice: nil, environment: [:], preferred: ["en-CN", "zh-Hans-CN"]) == .en)
        #expect(Language.resolve(choice: nil, environment: [:], preferred: ["ja-JP", "zh-Hant-TW"]) == .zh)   // 跳过认不得的
        #expect(Language.resolve(choice: nil, environment: [:], preferred: ["ja-JP", "fr-FR"]) == .en)
    }

    @Test func 认不得的值不算数_往下一层落() {
        #expect(Language.resolve(choice: "klingon", environment: ["FLODEA_LANG": ""], preferred: ["zh-Hans"]) == .zh)
        #expect(Language(code: "zh-Hant-HK") == .zh && Language(code: "EN") == .en && Language(code: "de") == nil)
    }

    @Test func 按语言挑一句() {
        #expect(Language.zh.text("记下", "Save") == "记下")
        #expect(Language.en.text("记下", "Save") == "Save")
    }
}

@Suite struct ReservedFolderTests {
    @Test func 英文新用户_建的是Inbox_没有中文目录() throws {
        let root = emptyRoot()
        let store = NoteStore(root: root, language: .en)
        try store.add(thing: "", words: "x")
        let note = try store.add(thing: "Ideas", words: "y")
        _ = try store.saveAttachment(Data([1]), ext: "png", for: note)
        #expect(folders(root) == ["Ideas", "Inbox", "_attachments"])
        #expect(store.things() == ["Inbox", "Ideas"])
    }

    @Test func 中文老数据_换成英文界面_照常用未分组_不另建() throws {
        let root = emptyRoot()
        let old = NoteStore(root: root, language: .zh)
        let first = try old.add(thing: "未分组", words: "旧的")
        let link = try old.saveAttachment(Data([1]), ext: "png", for: first)
        let english = NoteStore(root: root, language: .en)
        #expect(english.inbox == "未分组")
        let second = try english.add(thing: "Inbox", words: "new")              // 英文叫法落到已有的未分组
        #expect(second.thing == "未分组")
        #expect(try english.saveAttachment(Data([2]), ext: "png", for: second).hasPrefix("../_附件/"))   // 已有的附件目录接着用
        #expect(folders(root) == ["_附件", "未分组"])
        #expect(english.things() == ["未分组"])
        try english.trash(NoteStore(root: root, language: .en).notes(in: "未分组").first { $0.id == first.id }.map {
            var note = $0; note.words = Markup.compose(text: "旧的", images: [link]); return note
        }!)
        #expect(!FileManager.default.fileExists(atPath: english.attachmentURL(link, of: first).path))       // 认得出中文附件目录里是它自己的图
    }

    @Test func 中文用户新建的事叫Inbox_有这个普通目录时不吞掉它() throws {
        let root = emptyRoot()
        let store = NoteStore(root: root, language: .zh)
        try store.createThing(store.inbox)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("Inbox"), withIntermediateDirectories: true)
        #expect(store.inbox == "未分组")
        #expect(store.things() == ["未分组", "Inbox"])                            // 另一种叫法的普通目录照常是一件事
        #expect(try store.add(thing: "Inbox", words: "x").thing == "Inbox")
        #expect(try store.add(thing: "", words: "y").thing == "未分组")
    }
}
