// [INPUT]: FlodeaApp 的 Shortcut / HotKeySlot / Keymap / FirstRun / Installer / Model；临时目录与单独的偏好域
// [OUTPUT]: 设置与引导的回归测试：开发版的默认快捷键和命令行名字与正式版错开 · 三个快捷键（含 1.5.0 的「记一条并钉住」）在三份里互不相同、设置里能改 · 快捷键的显示 · 能不能用 · 存取与恢复默认 · 引导只出现一次（老用户不弹）· 命令行与 skill 的安装（已有的不覆盖 · 按界面语言装中文或英文那份）· 界面语言的选择（记进偏好、跟随系统就删掉这一项、每次都让界面跟上）· 换数据目录只换指向 · 快捷键注册不上只说查得到的原因（1.7.4：本程序重复 · 系统设置里开着 · 出错带码，不说「被别的程序占用」）
// [POS]: 不开窗口、不注册系统快捷键、不碰真实主目录就能验证设置背后的逻辑
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import Carbon.HIToolbox
import FlodeaCore
import Testing
@testable import FlodeaApp

private func tempDir(_ name: String) -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("flodea-\(name)-\(UUID().uuidString)")
}

@Suite struct ShortcutTests {
    @Test func 显示_修饰键按系统顺序() {
        #expect(HotKeySlot.capture.standard(.release).label == "⇧⌘I")
        #expect(HotKeySlot.panel.standard(.release).label == "⇧⌘0")
        #expect(HotKeySlot.pin.standard(.release).label == "⇧⌘9")
        #expect(Shortcut(key: kVK_Space, modifiers: optionKey | controlKey).label == "⌃⌥Space")
        #expect(Shortcut(key: kVK_F5, modifiers: cmdKey | shiftKey | optionKey).label == "⌥⇧⌘F5")
        #expect(Shortcut(key: kVK_ANSI_Slash, modifiers: controlKey).label == "⌃/")
    }

    @Test func 从按键事件得来() throws {
        let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command, .option], timestamp: 0,
                                                  windowNumber: 0, context: nil, characters: "k", charactersIgnoringModifiers: "k",
                                                  isARepeat: false, keyCode: UInt16(kVK_ANSI_K)))
        #expect(Shortcut(event: event) == Shortcut(key: kVK_ANSI_K, modifiers: cmdKey | optionKey))
    }

    @Test func 不能用的组合_各有一句原因() {
        let other = [HotKeySlot.panel.standard(.release)]
        #expect(Shortcut(key: kVK_ANSI_K, modifiers: 0).problem(others: other) != nil)               // 光一个键
        #expect(Shortcut(key: kVK_ANSI_K, modifiers: shiftKey).problem(others: other) != nil)        // 只有 ⇧
        #expect(Shortcut(key: kVK_ANSI_C, modifiers: cmdKey).problem(others: other) != nil)          // 只有 ⌘：会抢走 ⌘C
        #expect(HotKeySlot.panel.standard(.release).problem(others: other)?.contains("⇧⌘0") == true)           // 和另一个撞了
        #expect(Shortcut(key: kVK_ANSI_K, modifiers: cmdKey | optionKey).problem(others: other) == nil)
        #expect(Shortcut(key: kVK_ANSI_K, modifiers: controlKey).problem(others: other) == nil)
    }
}

@Suite struct KeymapTests {
    @Test func 没存过_是默认组合() {
        let keymap = Keymap(defaults: scratchDefaults(), flavor: .release)
        #expect(keymap[.capture] == HotKeySlot.capture.standard(.release))
        #expect(keymap.label(.panel) == "⇧⌘0")
        #expect(keymap.isStandard)
    }

    @Test func 改了能存住_重开还在_显示跟着变() {
        let defaults = scratchDefaults()
        let keymap = Keymap(defaults: defaults, flavor: .release)
        let new = Shortcut(key: kVK_ANSI_K, modifiers: cmdKey | optionKey)
        #expect(keymap.change(.capture, to: new) == .saved)
        #expect(keymap.label(.capture) == "⌥⌘K")
        #expect(!keymap.isStandard)
        #expect(Keymap(defaults: defaults, flavor: .release)[.capture] == new)
        #expect(Keymap(defaults: defaults, flavor: .release)[.panel] == HotKeySlot.panel.standard(.release))
    }

    @Test func 不能用的不存() {
        let defaults = scratchDefaults()
        let keymap = Keymap(defaults: defaults, flavor: .release)
        guard case .rejected = keymap.change(.capture, to: HotKeySlot.panel.standard(.release)) else { Issue.record("撞了另一个也存了"); return }
        #expect(keymap[.capture] == HotKeySlot.capture.standard(.release))
        #expect(Keymap(defaults: defaults, flavor: .release)[.capture] == HotKeySlot.capture.standard(.release))
    }

    @Test func 恢复默认_两个互换过也能恢复() {
        let defaults = scratchDefaults()
        let keymap = Keymap(defaults: defaults, flavor: .release)
        keymap.change(.capture, to: Shortcut(key: kVK_ANSI_K, modifiers: cmdKey | optionKey))
        keymap.change(.panel, to: HotKeySlot.capture.standard(.release))                 // 浮窗占了「记一条」原来的组合
        #expect(keymap.reset().isEmpty)
        #expect(keymap.isStandard)
        #expect(Keymap(defaults: defaults, flavor: .release).isStandard)
    }

    @Test func 记一条并钉住_设置里能改_撞了另外两个说明原因_恢复默认回到默认() throws {
        let defaults = scratchDefaults()
        let keymap = Keymap(defaults: defaults, flavor: .release)
        let setup = Setup(keymap: keymap, installer: Installer(home: tempDir("home"), resources: tempDir("res")),
                          login: .fake(false), defaults: defaults, locate: { (tempDir("data"), .standard) })
        Lang.shared.language = .zh
        func press(_ code: Int, _ flags: NSEvent.ModifierFlags, _ chars: String) throws -> NSEvent {
            try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                                          characters: chars, charactersIgnoringModifiers: chars, isARepeat: false, keyCode: UInt16(code)))
        }
        setup.record(.pin)                                              // 和另外两个一样：点组合，再按新的键
        #expect(setup.take(try press(kVK_ANSI_P, [.command, .option], "p")))
        #expect(keymap.label(.pin) == "⌥⌘P")
        #expect(Keymap(defaults: defaults, flavor: .release).label(.pin) == "⌥⌘P")      // 重开还在
        setup.record(.pin)
        #expect(setup.take(try press(kVK_ANSI_I, [.command, .shift], "i")))             // 撞了「记一条」
        #expect(setup.notices[.pin]?.contains("⇧⌘I") == true)
        #expect(keymap.label(.pin) == "⌥⌘P")
        setup.record(.pin)
        #expect(setup.take(try press(kVK_ANSI_9, [.shift], "(")))                       // 没带 ⌘⌥⌃
        #expect(setup.notices[.pin] != nil)
        #expect(keymap.reset().isEmpty)
        #expect(keymap.label(.pin) == "⇧⌘9")
    }

    @Test func 存坏了的值_回到默认() {
        let defaults = scratchDefaults()
        defaults.set(Data("不是 JSON".utf8), forKey: "shortcut.capture")
        #expect(Keymap(defaults: defaults, flavor: .release)[.capture] == HotKeySlot.capture.standard(.release))
    }
}

@Suite struct FlavorKeysTests {
    @Test func 三份的默认快捷键互不相同_试用副本不抢开发版的() {
        for slot in HotKeySlot.allCases {
            #expect(Set(Flavor.allCases.map { slot.standard($0) }).count == Flavor.allCases.count)
        }
        #expect(HotKeySlot.capture.standard(.trial).label == "⌃⌥⇧⌘I")
        #expect(HotKeySlot.pin.standard(.trial).label == "⌃⌥⇧⌘9")
    }

    @Test func 三个快捷键_三份加起来九个组合互不相同() {
        #expect(HotKeySlot.allCases == [.capture, .pin, .panel])          // 设置里的顺序：两个打开输入条的挨着
        let all = Flavor.allCases.flatMap { flavor in HotKeySlot.allCases.map { $0.standard(flavor) } }
        #expect(Set(all).count == all.count, "\(all.map(\.label))")
        for flavor in Flavor.allCases {                                 // 每一份自己的默认组合都能用（不撞、不缺修饰键）
            for slot in HotKeySlot.allCases {
                let others = HotKeySlot.allCases.filter { $0 != slot }.map { $0.standard(flavor) }
                #expect(slot.standard(flavor).problem(others: others) == nil, "\(flavor) \(slot)")
            }
        }
    }

    @Test func 开发版默认多一个Control_和正式版错开() {
        #expect(HotKeySlot.capture.standard(.dev).label == "⌃⇧⌘I")
        #expect(HotKeySlot.panel.standard(.dev).label == "⌃⇧⌘0")
        #expect(HotKeySlot.pin.standard(.dev).label == "⌃⇧⌘9")
        let release = Set(HotKeySlot.allCases.map { $0.standard(.release) })
        #expect(release.isDisjoint(with: HotKeySlot.allCases.map { $0.standard(.dev) }))
    }

    @Test func 开发版恢复默认回到开发版自己的默认() {
        let keymap = Keymap(defaults: scratchDefaults(), flavor: .dev)
        keymap.change(.capture, to: Shortcut(key: kVK_ANSI_K, modifiers: cmdKey | optionKey))
        _ = keymap.reset()
        #expect(keymap.label(.capture) == "⌃⇧⌘I")
    }

    @Test func 开发版的命令行叫_flodea_dev() {
        let installer = Installer(home: tempDir("home"), resources: tempDir("res"), command: Flavor.dev.command)
        #expect(installer.cliTarget.lastPathComponent == "flodea-dev")
    }
}

@Suite struct FirstRunTests {
    @Test func 新用户_出现一次_看过就不再出现() {
        let defaults = scratchDefaults()
        #expect(FirstRun(defaults: defaults).shouldShow())
        #expect(FirstRun(defaults: defaults).shouldShow())                     // 没走完、没跳过之前，下次启动还在
        FirstRun(defaults: defaults).finish()
        #expect(!FirstRun(defaults: defaults).shouldShow())
    }

    @Test func 老用户升级_不弹引导() {
        let defaults = scratchDefaults()
        defaults.set(true, forKey: FirstRun.usedBefore)                       // 1.0.0 起用过的人偏好里有它
        #expect(!FirstRun(defaults: defaults).shouldShow())
        #expect(defaults.bool(forKey: FirstRun.seen))
    }
}

@Suite struct InstallerTests {
    /// 应用包里带两份 skill（中文 · 英文），按装的那一刻的语言拷一份。
    private func makeInstaller(_ language: Language = .zh) throws -> Installer {
        let resources = tempDir("resources")
        for (code, text) in [("zh-Hans", "新的 skill"), ("en", "English skill")] {
            let folder = resources.appendingPathComponent("skill/\(code)/flodea")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(text.utf8).write(to: folder.appendingPathComponent("SKILL.md"))
        }
        try Data("#!/bin/sh\n".utf8).write(to: resources.appendingPathComponent("flodea-cli"))
        return Installer(home: tempDir("home"), resources: resources, language: language)
    }

    @Test func skill_英文界面装英文那份_装的位置一样() throws {
        let installer = try makeInstaller(.en)
        try installer.installSkill()
        #expect(installer.skillTarget.lastPathComponent == "flodea")
        #expect(try String(contentsOf: installer.skillTarget.appendingPathComponent("SKILL.md"), encoding: .utf8) == "English skill")
    }

    @Test func 命令行_装上后认得出是这一份() throws {
        let installer = try makeInstaller()
        #expect(installer.cli == .missing)
        try installer.installCLI()
        #expect(installer.cli == .installed)
        try installer.installCLI()                                               // 再装一次不出错
        #expect(installer.cli == .installed)
    }

    @Test func 命令行_指向别处的链接改指这里_普通文件不动() throws {
        let installer = try makeInstaller()
        let fm = FileManager.default
        try fm.createDirectory(at: installer.cliTarget.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.createSymbolicLink(atPath: installer.cliTarget.path, withDestinationPath: "/Applications/Other.app/flodea-cli")
        #expect(installer.cli == .elsewhere("/Applications/Other.app/flodea-cli"))
        try installer.installCLI()
        #expect(installer.cli == .installed)

        try fm.removeItem(at: installer.cliTarget)
        try Data("别人的脚本".utf8).write(to: installer.cliTarget)
        #expect(installer.cli == .occupied)
        #expect(throws: (any Error).self) { try installer.installCLI() }
        #expect(try String(contentsOf: installer.cliTarget, encoding: .utf8) == "别人的脚本")
    }

    @Test func skill_已有的一个字不改() throws {
        let installer = try makeInstaller()
        let fm = FileManager.default
        try fm.createDirectory(at: installer.skillTarget, withIntermediateDirectories: true)
        let mine = installer.skillTarget.appendingPathComponent("SKILL.md")
        try Data("用户自己改过的".utf8).write(to: mine)
        #expect(installer.skill == .installed)
        try installer.installSkill()
        #expect(try String(contentsOf: mine, encoding: .utf8) == "用户自己改过的")
    }

    @Test func skill_没有就拷过去() throws {
        let installer = try makeInstaller()
        #expect(installer.skill == .missing)
        try installer.installSkill()
        #expect(installer.skill == .installed)
        #expect(try String(contentsOf: installer.skillTarget.appendingPathComponent("SKILL.md"), encoding: .utf8) == "新的 skill")
    }
}

@Suite struct SinkSettingTests {
    @Test func 用过的排到最后_默认开_关掉记进偏好并通知浮窗() {
        let defaults = scratchDefaults()
        let setup = Setup(keymap: Keymap(defaults: defaults, flavor: .dev), installer: Installer(home: tempDir("home"), resources: tempDir("res")),
                          login: .fake(false), defaults: defaults, locate: { (tempDir("data"), .standard) })
        var told: [Bool] = []
        setup.onSinksUsed = { told.append($0) }
        #expect(setup.sinksUsed)
        setup.setSinksUsed(false)
        #expect(defaults.object(forKey: Model.sinkKey) as? Bool == false && told == [false])
    }
}

@Suite struct LanguageSettingTests {
    @Test func 选了就记进偏好_选跟随系统就删掉这一项_每次都让界面跟上() {
        let defaults = scratchDefaults()
        let setup = Setup(keymap: Keymap(defaults: defaults, flavor: .dev), installer: Installer(home: tempDir("home"), resources: tempDir("res")),
                          login: .fake(false), defaults: defaults, locate: { (tempDir("data"), .standard) })
        var applied: [String?] = []
        setup.applyLanguage = { applied.append($0) }
        #expect(setup.language == nil)                                         // 没选过 = 跟随系统
        setup.setLanguage(.en)
        #expect(defaults.string(forKey: Language.preferenceKey) == "en")
        #expect(setup.language == .en)
        setup.setLanguage(nil)
        #expect(defaults.object(forKey: Language.preferenceKey) == nil)
        #expect(applied == ["en", nil])
        defaults.set("zh-Hans", forKey: Language.preferenceKey)                // 重开设置读得回来
        #expect(Setup(keymap: Keymap(defaults: defaults, flavor: .dev), installer: Installer(home: tempDir("home"), resources: tempDir("res")),
                      login: .fake(false), defaults: defaults,
                      locate: { (tempDir("data"), .standard) }).language == .zh)
    }
}

@MainActor @Suite struct RelocateTests {
    @Test func 换数据目录_只换指向_原来的条目原样留着() throws {
        let old = NoteStore(root: tempDir("old"))
        try old.add(thing: "读书笔记", words: "旧的")
        let model = Model(store: old, defaults: scratchDefaults(), board: NSPasteboard(name: NSPasteboard.Name("flodea-test-copy")))
        #expect(model.notes.map(\.words) == ["旧的"])

        let new = tempDir("new")
        try NoteStore(root: new).add(thing: "周报", words: "新的")
        model.relocate(to: new)
        #expect(model.store.root == new)
        #expect(model.notes.map(\.words) == ["新的"])
        #expect(old.all().map(\.words) == ["旧的"])
    }
}

/// 1.7.4：快捷键注册不上时只说查得到的原因。RegisterEventHotKey 对「别的程序已注册的同一组合」和「系统设置里开着的组合」都返回 0（实测），
/// 所以前者不承诺会提示，后者在注册前只读地查系统快捷键表。
@Suite struct HotKeyRefusalTests {
    private let shiftCmd3 = Shortcut(key: kVK_ANSI_3, modifiers: cmdKey | shiftKey)
    private func entry(_ key: Int, _ modifiers: Int, enabled: Bool) -> [String: Any] {
        [kHISymbolicHotKeyCode: key, kHISymbolicHotKeyModifiers: modifiers, kHISymbolicHotKeyEnabled: enabled]
    }

    @Test func 系统报的码_同一程序重复和别的错各归一类() {
        #expect(HotKeyRefusal(status: OSStatus(eventHotKeyExistsErr)) == .ownDuplicate)
        #expect(HotKeyRefusal(status: OSStatus(paramErr)) == .error(OSStatus(paramErr)))
    }

    @Test func 系统快捷键表_开着的同一组合才算_多余的修饰位不影响() {
        #expect(SystemShortcuts.matches(shiftCmd3, in: [entry(kVK_ANSI_3, cmdKey | shiftKey, enabled: true)]))
        #expect(!SystemShortcuts.matches(shiftCmd3, in: [entry(kVK_ANSI_3, cmdKey | shiftKey, enabled: false)]))      // 关着的不算
        #expect(!SystemShortcuts.matches(shiftCmd3, in: [entry(kVK_ANSI_4, cmdKey | shiftKey, enabled: true)]))       // 别的键
        #expect(!SystemShortcuts.matches(shiftCmd3, in: [entry(kVK_ANSI_3, cmdKey | shiftKey | optionKey, enabled: true)]))
        #expect(SystemShortcuts.matches(shiftCmd3, in: [entry(kVK_ANSI_3, cmdKey | shiftKey | 0x80_0000, enabled: true)]))   // 表里带 fn 之类的位
    }

    @Test func 设置里选系统开着的组合_不存_照实说是系统的() {
        let defaults = scratchDefaults()
        let keymap = Keymap(defaults: defaults, flavor: .release, system: { $0.key == UInt32(kVK_ANSI_3) })
        guard case .rejected(let why) = keymap.change(.pin, to: shiftCmd3) else { Issue.record("系统开着的组合也存了"); return }
        #expect(why.contains("⇧⌘3") && (why.contains("系统设置") || why.contains("System Settings")))
        #expect(keymap[.pin] == HotKeySlot.pin.standard(.release))
        #expect(Keymap(defaults: defaults, flavor: .release, system: { _ in false })[.pin] == HotKeySlot.pin.standard(.release))
        #expect(keymap.change(.pin, to: Shortcut(key: kVK_ANSI_8, modifiers: cmdKey | optionKey)) == .saved)     // 不是系统的照常存
    }

    @Test func 哪一句都不说被别的程序占用() {
        let reasons: [HotKeyRefusal] = [.ownDuplicate, .system, .error(-50)]
        let sentences = reasons.map { $0.sentence("⌥⌘K") } + reasons.map(PasteArm.refusal)
        for sentence in sentences {
            #expect(!sentence.contains("别的程序") && !sentence.contains("Another app") && !sentence.contains("another app"), "\(sentence)")
        }
        #expect(reasons.map { $0.sentence("⌥⌘K") }.allSatisfy { $0.contains("⌥⌘K") })
        #expect(HotKeyRefusal.error(-50).sentence("⌥⌘K").contains("-50") && PasteArm.refusal(.error(-50)).contains("-50"))
    }
}
