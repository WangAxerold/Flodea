// [INPUT]: FlodeaApp 的 SettingsWindow / SettingsPage / SettingsGroup / SettingsItem · OnboardingWindow · Placement · Setup（假的主目录、开机启动、数据目录）· Updater.preview；单独的偏好域
// [OUTPUT]: 设置窗口版面的回归测试（1.9.1 定稿：顶上分页）：在 802 点高的屏幕（一块 1149×802 外接屏的可见范围，原点在主屏左边）和 400 点高的屏幕上，窗口都整个在可见范围里 ·
//           放不下时内容在窗口里滚（滚动区的内容比露出来的高）、放得下时不滚 · 摆位置的规则（放得下正中略偏上、放不下贴边、宽也不出界）·
//           每一项设置都在某一页里、不重复、没有空页（会更新的那一份和开发版各验一次）· 首次引导在 802 和 360 点高的屏幕上也整个在里面
// [POS]: 不摆窗口、不发按键：窗口只按给定的屏幕收住大小、摆好位置（place），不 orderFront；能不能拖要真鼠标验
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import Combine
import FlodeaCore
import Testing
@testable import FlodeaApp

@MainActor @Suite struct SettingsFitTests {
    static let sidecar = NSRect(x: -1149, y: 141, width: 1149, height: 802)     // 一块 1149×802 的外接屏，摆在主屏左边
    static let short = NSRect(x: 0, y: 75, width: 1280, height: 400)           // 更矮的屏幕：放不下

    private func setup() -> Setup {
        Lang.shared.language = .zh
        let defaults = scratchDefaults()
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("flodea-fit-\(UUID().uuidString)")
        let setup = Setup(keymap: Keymap(defaults: defaults, flavor: .dev), installer: Installer(home: home, resources: home),
                          login: .fake(true), defaults: defaults, locate: { (home.appendingPathComponent("data"), .standard) })
        setup.updates = Updater.preview(defaults: defaults, automatic: true)      // 正式版有「更新」一组，最长的情形
        return setup
    }

    private func settle() { RunLoop.main.run(until: Date().addingTimeInterval(0.2)) }

    private func inside(_ frame: NSRect, _ screen: NSRect) -> Bool { screen.insetBy(dx: -0.5, dy: -0.5).contains(frame) }

    /// 窗口里第一个滚动区：内容多高 · 露出来多高。
    private func scroll(in view: NSView) -> (content: CGFloat, shown: CGFloat)? {
        if let scroll = view as? NSScrollView, let document = scroll.documentView {
            return (document.frame.height, scroll.contentView.bounds.height)
        }
        return view.subviews.lazy.compactMap { scroll(in: $0) }.first
    }

    @Test(arguments: [sidecar, short])
    func 窗口整个在屏幕可见范围里(screen: NSRect) {
        let window = SettingsWindow(setup: setup())
        window.place(in: screen)
        #expect(window.frame.height > 300 && window.frame.width >= 520)          // 量错了不会变成空比较
        #expect(inside(window.frame, screen))
        settle()                                                                   // 窗口跟着内容改大小是过一会儿才发生的：之后也不能长出去
        #expect(inside(window.frame, screen), "在 \(screen.size) 上：\(window.frame)")
    }

    @Test func 放不下时在窗口里滚_放得下时不滚() throws {
        let window = SettingsWindow(setup: setup())
        window.place(in: Self.short)
        settle()
        let tight = try #require(scroll(in: window.content))
        #expect(tight.content > tight.shown + 20, "内容 \(tight.content) 露出 \(tight.shown)")

        window.place(in: NSRect(x: 0, y: 0, width: 1728, height: 1009))         // 内建屏的可见范围：放得下
        settle()
        let roomy = try #require(scroll(in: window.content))
        #expect(roomy.content <= roomy.shown + 1, "内容 \(roomy.content) 露出 \(roomy.shown)")
    }

    @Test func 摆位置_放得下正中略偏上_放不下贴边() {
        let screen = Self.sidecar
        let small = Placement.frame(size: NSSize(width: 520, height: 500), in: screen)
        #expect(small.size == NSSize(width: 520, height: 500))
        #expect(abs(small.midX - screen.midX) < 0.5 && abs(small.midY - (screen.midY + Placement.lift)) < 0.5)

        let tall = Placement.frame(size: NSSize(width: 520, height: 1139), in: screen)   // 1.9.0 的长条
        #expect(tall.height == screen.height && inside(tall, screen))

        let almost = Placement.frame(size: NSSize(width: 520, height: 780), in: screen)  // 偏上 40 会顶出去：贴着上沿
        #expect(almost.maxY == screen.maxY && inside(almost, screen))

        let wide = Placement.frame(size: NSSize(width: 1400, height: 400), in: screen)
        #expect(inside(wide, screen))
    }

    /// 分页只决定放在哪：每一项都得在、只出现一次。
    @Test(arguments: [true, false])
    func 每一项设置都在某一页里(updates: Bool) {
        let every: [SettingsItem] = [.sinkUsed, .language, .login, .shortcut(.capture), .shortcut(.pin), .shortcut(.panel), .resetShortcuts,
                                     .dataFolder, .cli, .skill, .autoUpdate, .beta, .checkUpdates, .about]
        let expected = every.filter { updates || ![.autoUpdate, .beta, .checkUpdates].contains($0) }
        let pages = SettingsPage.all(updates: updates)
        let shown = pages.flatMap(\.groups).flatMap(\.items)
        #expect(Set(shown) == Set(expected) && shown.count == expected.count, "\(shown)")
        #expect(pages.map(\.id) == ["general", "shortcuts", "agents", "about"] && !pages.contains { $0.groups.isEmpty })   // 四页都在、没有空页
    }

    @Test(arguments: [sidecar, NSRect(x: 0, y: 0, width: 1280, height: 360)])
    func 首次引导也整个在屏幕里(screen: NSRect) {
        let window = OnboardingWindow(setup: setup(), firstRun: FirstRun(defaults: scratchDefaults())) { Just(0).eraseToAnyPublisher() }
        window.place(in: screen)
        #expect(window.frame.height > 200)
        settle()
        #expect(inside(window.frame, screen), "\(screen.size)：\(window.frame)")
    }
}
