// [INPUT]: FlodeaCore.Config；临时目录当「主目录」
// [OUTPUT]: 数据目录的取值顺序（环境变量 > 指针文件 > 默认）· 指针的读法（去空白 · ~ 展开 · 空文件）· 记下选择后读得回来 · 正式版和开发版各记各的（标识 → 哪一份 · 指针 · 默认目录 · 日志 · 命令行所在的应用包）· 输入条草稿放哪（1.11.0：正式版和开发版各放各的 · 不在数据目录里 · FLODEA_DRAFTS 和带 FLODEA_DATA 起的实例都碰不到平常那份）
// [POS]: 数据目录规则的回归测试；指针文件只在 Config 里定义一处，这里用假的主目录，不碰真实的 ~/.config
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import Foundation
import Testing
@testable import FlodeaCore

private func fakeHome() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("flodea-home-\(UUID().uuidString)")
}

private func writePointer(_ text: String, home: URL) throws {
    let file = Config.pointer(.release, home: home)
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try text.write(to: file, atomically: true, encoding: .utf8)
}

@Suite struct ConfigTests {
    @Test func 什么都没有_用默认的文稿目录() {
        let home = fakeHome()
        let found = Config.locate(.release, environment: [:], home: home)
        #expect(found.root == home.appendingPathComponent("Documents/Flodea"))
        #expect(found.origin == .standard)
    }

    @Test func 有指针_用指针里的路径_去掉首尾空白() throws {
        let home = fakeHome()
        try writePointer("  /Volumes/数据/flodea data \n", home: home)
        let found = Config.locate(.release, environment: [:], home: home)
        #expect(found.root.path == "/Volumes/数据/flodea data")
        #expect(found.origin == .pointer)
    }

    @Test func 草稿_正式版和开发版各放各的_都不在数据目录里() {
        let home = fakeHome()
        let release = Config.draftsFolder(.release, environment: [:], home: home)
        let dev = Config.draftsFolder(.dev, environment: [:], home: home)
        #expect(release.path == home.appendingPathComponent("Library/Application Support/Flodea/Drafts").path)
        #expect(dev.path == home.appendingPathComponent("Library/Application Support/Flodea Dev/Drafts").path)
        for flavor in Flavor.allCases {                         // 草稿不是条目：不在默认数据目录里面
            let drafts = Config.draftsFolder(flavor, environment: [:], home: home).path
            #expect(!drafts.hasPrefix(Config.standardRoot(flavor, home: home).path + "/"))
        }
    }

    @Test func 草稿_环境变量指定的和带临时数据目录起的_碰不到平常那份() {
        let home = fakeHome()
        let usual = Config.draftsFolder(.dev, environment: [:], home: home)
        let named = Config.draftsFolder(.dev, environment: ["FLODEA_DRAFTS": "/tmp/草稿 x", "FLODEA_DATA": "/tmp/d"], home: home)
        #expect(named.path == "/tmp/草稿 x")
        let beside = Config.draftsFolder(.dev, environment: ["FLODEA_DATA": "/tmp/flodea-e2e/data/"], home: home)
        #expect(beside.path == "/tmp/flodea-e2e/data.drafts")    // 数据目录旁边，不在它里面（里面的目录会被当成一件「事」）
        #expect(named != usual && beside != usual)
    }

    @Test func 环境变量压过指针() throws {
        let home = fakeHome()
        try writePointer("/somewhere/else", home: home)
        let found = Config.locate(.release, environment: ["FLODEA_DATA": "/tmp/flodea-test"], home: home)
        #expect(found.root.path == "/tmp/flodea-test")
        #expect(found.origin == .environment)
    }

    @Test func 空的环境变量和空指针都不算() throws {
        let home = fakeHome()
        try writePointer("\n", home: home)
        let found = Config.locate(.release, environment: ["FLODEA_DATA": ""], home: home)
        #expect(found.origin == .standard)
    }

    @Test func 指针里的波浪线按主目录展开() throws {
        let home = fakeHome()
        try writePointer("~/Notes/Flodea", home: home)
        #expect(Config.locate(.release, environment: [:], home: home).root == home.appendingPathComponent("Notes/Flodea"))
    }

    @Test func 记下选择后_读出来是同一个目录_旧目录里的东西不动() throws {
        let home = fakeHome()
        let old = home.appendingPathComponent("old")
        let store = NoteStore(root: old, language: .zh)
        try store.add(thing: "未分组", words: "留在原处")
        try Config.choose(home.appendingPathComponent("new"), flavor: .release, home: home)
        let found = Config.locate(.release, environment: [:], home: home)
        #expect(found.root == home.appendingPathComponent("new"))
        #expect(found.origin == .pointer)
        #expect(store.all().map(\.words) == ["留在原处"])            // 只换指向，不搬不删
        #expect(!FileManager.default.fileExists(atPath: home.appendingPathComponent("new").path))   // 也不替用户建
    }
}

@Suite struct FlavorTests {
    @Test func 只有正式版的标识算正式版_认不出来的一律当开发版() {
        #expect(Flavor(bundleID: "com.axe.flodea") == .release)
        #expect(Flavor(bundleID: "com.axe.flodea.dev") == .dev)
        #expect(Flavor(bundleID: "com.axe.flodea.previewapp") == .dev)
        #expect(Flavor(bundleID: nil) == .dev)                                  // 没装进应用包的调试程序
        #expect(Flavor(bundleID: "com.apple.dt.xctest.tool") == .dev)
        #expect(Flavor(bundleID: "com.axe.flodea.updatetrial") == .trial)       // 更新演练的一次性副本
        #expect(Flavor(bundleID: "com.axe.flodea.updatetrial.x") == .dev)
    }

    @Test func 只有正式版和试用副本会更新_开发版和认不出来的都不会() {
        #expect(Flavor.release.updates)
        #expect(Flavor.trial.updates)
        #expect(!Flavor.dev.updates)
        #expect(!Flavor(bundleID: nil).updates)
        #expect(!Flavor(bundleID: "com.axe.flodea.previewapp").updates)
        #expect(!Config.flavor.updates)                                         // 单测自己：没装进应用包，不会去联网
    }

    @Test func 试用副本有自己的指针_目录_日志_命令行_碰不到另外两份() {
        let home = fakeHome()
        let all = Flavor.allCases
        #expect(Set(all.map { Config.pointer($0, home: home) }).count == all.count)
        #expect(Set(all.map { Config.standardRoot($0, home: home) }).count == all.count)
        #expect(Set(all.map { Config.logFile($0, home: home) }).count == all.count)
        #expect(Set(all.map(\.command)).count == all.count)
        #expect(Flavor.trial.command == "flodea-trial")
        #expect(!Config.standardRoot(.trial, home: home).path.contains("Documents"))
    }

    @Test func 测试版渠道_只有打开接收测试版才多收一个() {
        #expect(Config.updateChannels(beta: false).isEmpty)                     // 只收正式版（Sparkle 的默认渠道人人都收）
        #expect(Config.updateChannels(beta: true) == ["beta"])
        #expect(Config.betaChannel == "beta")                                   // 发版脚本写进清单的也是这个名字
    }

    @Test func 两份的指针_默认目录_日志_命令行名字都不一样() {
        let home = fakeHome()
        #expect(Config.pointer(.release, home: home) == home.appendingPathComponent(".config/flodea/root"))
        #expect(Config.pointer(.dev, home: home) == home.appendingPathComponent(".config/flodea-dev/root"))
        #expect(Config.standardRoot(.dev, home: home) != Config.standardRoot(.release, home: home))
        #expect(!Config.standardRoot(.dev, home: home).path.contains("Documents"))
        #expect(Config.logFile(.release, home: home).lastPathComponent == "Flodea.log")
        #expect(Config.logFile(.dev, home: home).lastPathComponent == "Flodea Dev.log")
        #expect(Flavor.release.command == "flodea" && Flavor.dev.command == "flodea-dev")
    }

    @Test func 开发版不读正式版的指针() throws {
        let home = fakeHome()
        try writePointer("/real/data", home: home)                             // 正式版的指针
        let dev = Config.locate(.dev, environment: [:], home: home)
        #expect(dev.root == Config.standardRoot(.dev, home: home))
        #expect(dev.origin == .standard)
    }

    @Test func 开发版记下选择_只写自己的指针_正式版的一个字不改() throws {
        let home = fakeHome()
        try writePointer("/real/data\n", home: home)
        try Config.choose(home.appendingPathComponent("dev-data"), flavor: .dev, home: home)
        #expect(try String(contentsOf: Config.pointer(.release, home: home), encoding: .utf8) == "/real/data\n")
        #expect(Config.locate(.dev, environment: [:], home: home).root == home.appendingPathComponent("dev-data"))
        #expect(Config.locate(.release, environment: [:], home: home).root.path == "/real/data")
    }

    @Test func 命令行顺着链接找到所在的应用包() throws {
        let fm = FileManager.default
        let home = fakeHome()
        let app = home.appendingPathComponent("Apps/Flodea Dev.app")
        try fm.createDirectory(at: app.appendingPathComponent("Contents/Resources"), withIntermediateDirectories: true)
        try (["CFBundleIdentifier": "com.axe.flodea.dev"] as NSDictionary).write(to: app.appendingPathComponent("Contents/Info.plist"))
        let tool = app.appendingPathComponent("Contents/Resources/flodea-cli")
        try Data().write(to: tool)
        let link = home.appendingPathComponent("bin/flodea-dev")
        try fm.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.createSymbolicLink(at: link, withDestinationURL: tool)
        #expect(Config.enclosingAppID(of: link) == "com.axe.flodea.dev")
        #expect(Flavor(bundleID: Config.enclosingAppID(of: link)) == .dev)
        #expect(Config.enclosingAppID(of: home.appendingPathComponent("bin/loose-tool")) == nil)
    }
}
