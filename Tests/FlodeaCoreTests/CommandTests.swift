// [INPUT]: 编好的命令行 .build/debug/flodea（swift test 会一起编它）· FlodeaCore 的 NoteStore（造数据、核对落盘）
// [OUTPUT]: 命令行的回归测试（1.8.0）：ls 默认不含已归档的 · ls --archived 只列已归档的 · archive / unarchive 改文件头、文件不搬 · 没有这一条时报错退出 · things 的计数不含已归档的 · ls 新的在前、改过的按修改时间
// [POS]: 真的跑命令行进程：FLODEA_DATA 指向临时目录、FLODEA_LANG=zh 固定语言，不碰任何一份 App 的数据目录
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import Foundation
import Testing
@testable import FlodeaCore

@Suite struct CommandTests {
    let store = NoteStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("flodea-cli-\(UUID().uuidString)"), language: .zh)

    /// 跑一次命令行，返回（退出码，标准输出 + 标准错误）。
    private func run(_ args: String...) throws -> (Int32, String) {
        let binary = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".build/debug/flodea")
        try #require(FileManager.default.isExecutableFile(atPath: binary.path), "先 swift build：\(binary.path)")
        let process = Process()
        process.executableURL = binary
        process.arguments = args
        process.environment = ["FLODEA_DATA": store.root.path, "FLODEA_LANG": "zh", "HOME": store.root.deletingLastPathComponent().path]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self))
    }

    private func seed() throws -> (old: Note, new: Note) {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        let old = try store.add(thing: "周报", words: "旧的一条", now: base)
        let new = try store.add(thing: "周报", words: "新的一条", now: base.addingTimeInterval(60))
        return (old, new)
    }

    @Test func 归档后_ls默认不列_archived开关只列它_things不数它() throws {
        let (old, new) = try seed()
        let (code, said) = try run("archive", old.id)
        #expect(code == 0 && said.contains("已归档：周报 · \(old.id)"))
        #expect(store.notes(in: "周报").first { $0.id == old.id }?.isArchived == true)
        #expect(FileManager.default.fileExists(atPath: store.url(of: old).path))              // 文件没搬
        let (_, listed) = try run("ls", "--all")
        #expect(listed.contains(new.id) && !listed.contains(old.id))
        let (_, shelved) = try run("ls", "周报", "--archived")
        #expect(shelved.contains(old.id) && shelved.contains("已归档") && !shelved.contains(new.id))
        let (_, things) = try run("things")
        #expect(things.contains("周报\t1"))
        let (back, _) = try run("unarchive", old.id)
        #expect(back == 0 && store.notes(in: "周报").allSatisfy { !$0.isArchived })
        #expect(!(try String(contentsOf: store.url(of: old), encoding: .utf8)).contains("archived"))
    }

    @Test func 没有这一条_报错退出_一条都不改() throws {
        let (old, _) = try seed()
        let (code, said) = try run("archive", old.id, "20000101-000000-000")
        #expect(code != 0 && said.contains("没有这一条"))
        #expect(store.notes(in: "周报").allSatisfy { !$0.isArchived })
    }

    @Test func ls新的在前_改过的按修改时间() throws {
        let (old, new) = try seed()
        try store.edit(old, now: Date(timeIntervalSince1970: 1_800_000_000 + 3600)) { $0.words = "旧的一条，改过" }
        let (_, listed) = try run("ls")
        let first = try #require(listed.range(of: old.id)), second = try #require(listed.range(of: new.id))
        #expect(first.lowerBound < second.lowerBound)
        #expect(listed.contains("改于 "))
    }
}
