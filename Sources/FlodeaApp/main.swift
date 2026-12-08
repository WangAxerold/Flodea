// [INPUT]: Model / Keymap / Selection / CaptureBar / FloatPanel / Setup / SettingsWindow / OnboardingWindow / FirstRun / Lang / Updater（自动更新）/ PasteToFront（浮窗的「贴到前台」）；ServiceManagement（开机启动）
// [OUTPUT]: 程序入口：输入条带上草稿目录（DraftBox，位置经 Config.draftsFolder）、正常退出时让开着的输入条立刻落盘（1.11.0）；启动时按偏好定界面语言（Lang）、菜单栏图标与菜单（含「设置…」和「检查更新…」，每次打开现建，跟着语言变；`fill` 预览也用它摆菜单）、会更新的那一份启动自动更新（Updater.start，开发版拿到 nil、菜单里没有这一项）、新用户的首次引导、把三个全局快捷键接到输入条（记一条 · 记一条并钉住）和浮窗；开发版（Config.flavor）换图标、不开机启动、不自己弹引导和授权提示；PreviewDelegate（只摆出来给人看的预览模式，截图自检用）
// [POS]: FlodeaApp 的装配处；不含业务逻辑，只负责把各部件连起来
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import Combine
import FlodeaCore
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var updater: Updater?                               // 只有会更新的那一份有（Updater.start 问 Config.flavor）；预览塞一个只摆样子的
    /// 偏好存哪：正常用系统给本程序的那份；实测时用 FLODEA_DEFAULTS 指一份单独的，不动用户自己的筛选、钉住、上次用的事。
    private static let isolated = ProcessInfo.processInfo.environment["FLODEA_DEFAULTS"].flatMap { UserDefaults(suiteName: $0) }
    private let defaults = AppDelegate.isolated ?? .standard
    private lazy var keymap = Keymap(defaults: defaults)
    private lazy var bar: CaptureBar = {
        // 没记下的内容边打边存到这一份 App 自己的草稿目录（1.11.0，位置只经 Config 取；带 FLODEA_DATA 起的实例放在那个数据目录旁边）
        let bar = CaptureBar(model: model, drafts: DraftBox(folder: Config.draftsFolder()))
        bar.onClose = { [weak self] in self?.panel.takeKeyboardBack() }
        builtBar = bar
        return bar
    }()
    private weak var builtBar: CaptureBar?              // 建过输入条才有：退出时只给建过的那个落盘，不为此去建 Model
    private lazy var panel = FloatPanel(model: model, remembersFrame: AppDelegate.isolated == nil)
    private lazy var paster = PasteToFront(model: model, panel: panel, keymap: keymap) { [unowned self] in
        (bar: self.bar.panel.isKeyWindow ? self.bar.state.editor : nil, panel: self.panel.panel.isKeyWindow)
    }
    private lazy var setup: Setup = {
        let setup = Setup(keymap: keymap, defaults: defaults)
        setup.relocate = { [weak self] root in self?.built?.relocate(to: root) }      // 还没建 Model 的话，建的时候自然读到新目录
        setup.openCapture = { [weak self] in self?.captureFromMenu() }
        setup.openOnboarding = { [weak self] in self?.onboarding.show() }
        setup.onSinksUsed = { [weak self] on in self?.built?.sinksUsed = on }      // 还没建 Model 的话，建的时候自然读到
        return setup
    }()
    private lazy var settings = SettingsWindow(setup: setup)
    private lazy var onboarding = OnboardingWindow(setup: setup, firstRun: FirstRun(defaults: defaults)) { [unowned self] in
        self.model.$notes.map(\.count).eraseToAnyPublisher()
    }
    private var status: NSStatusItem!

    /// Model 第一次用到时才建：建的时候会在数据目录里建「未分组」。新用户在引导第一步选好放哪之前，磁盘上什么都不动。
    private var built: Model?
    private var model: Model {
        if let built { return built }
        let model = Model(store: NoteStore(), defaults: defaults, keymap: keymap)
        model.onEdit = { [weak self] note in
            guard let self else { return }
            self.bar.edit(note, beside: self.panel.frame)
        }
        model.onPasteToFront = { [weak self] notes in self?.paster.arm(notes) }
        built = model
        return model
    }

    /// 正常退出（菜单「退出」、注销、关机）：输入条开着就把最后一下改动立刻存下，不等 0.5 秒。
    func applicationWillTerminate(_ notification: Notification) {
        builtBar?.persist(announce: true)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let release = Config.flavor == .release
        Lang.shared.apply(choice: defaults.string(forKey: Language.preferenceKey))      // 先定语言：后面建的东西都按它说话
        Log.write("界面语言 \(Lang.shared.language.rawValue) · 示例「\(t("记一条", "New Note"))」")
        Log.write("启动 \(Config.flavor.name) \(setup.version)（构建号 \(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?")）· 数据目录 \(Config.dataRoot().path)")
        updater = Updater.start(defaults: defaults)
        setup.updates = updater
        #if UPDATE_TRIAL
        // 只编进更新演练的试用副本（scripts/updates/trial.sh 另起一个构建目录、带 -DUPDATE_TRIAL 编）：启动时带 FLODEA_TRIAL_CHECK_NOW=1，
        // 就当用户点了一次「检查更新…」（和菜单项同一个函数）。脚本按不到菜单栏图标，才要这一下。正式版、开发版的程序里没有这几行，release.sh 会核对
        if ProcessInfo.processInfo.environment["FLODEA_TRIAL_CHECK_NOW"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.checkForUpdates() }
        }
        #endif
        #if DEV_HOOKS
        // 只编进开发版（scripts/build.sh 带 -DDEV_HOOKS 编）：启动时带 FLODEA_DEV_OPEN_SETTINGS=1 就打开设置窗口（和菜单「设置…」同一个函数）。
        // 实测脚本按不到菜单栏图标，才要这一下。正式版的程序里没有这几行，release.sh 会核对
        if ProcessInfo.processInfo.environment["FLODEA_DEV_OPEN_SETTINGS"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.openSettings() }
        }
        #endif
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        // 开发版换一个图标，菜单栏里一眼分得出两份
        status.button?.image = NSImage(systemSymbolName: release ? "lightbulb" : "hammer", accessibilityDescription: Config.flavor.name)
        status.menu = NSMenu()
        status.menu?.delegate = self

        // 新用户：摆出引导，授权由引导第二步来问。实测用单独的偏好域、开发版，都不自己摆引导（开发版从设置里打开）。
        let fresh = release && AppDelegate.isolated == nil && FirstRun(defaults: defaults).shouldShow()
        keymap.start([.capture: { [weak self] in self?.capture() }, .pin: { [weak self] in self?.capture(pinned: true) },
                      .panel: { [weak self] in self?.panel.toggle() }])
        Log.write(keymap.failed.isEmpty ? "快捷键已注册：\(HotKeySlot.allCases.map { keymap.label($0) }.joined(separator: " · "))"
                                        : "快捷键没注册上：\(keymap.failed.map { "\(keymap.label($0.key)) \($0.value)" })")
        // 系统的授权提示只由正式版在启动时问；开发版不弹，菜单第一行有去授权的入口
        Log.write("辅助功能权限：" + (trusted(prompt: release && !fresh) ? "有" : "无"))

        if release, AppDelegate.isolated == nil, !defaults.bool(forKey: FirstRun.usedBefore) {        // 正式版首次运行：默认开机后台待命；开发版不开机启动
            try? SMAppService.mainApp.register()
            defaults.set(true, forKey: FirstRun.usedBefore)
        }
        Log.write("开机自启：" + (SMAppService.mainApp.status == .enabled ? "已开" : "未开"))
        if defaults.bool(forKey: "pinned") { panel.show(takeKeyboard: false) }
        if fresh { onboarding.show() }
    }

    /// 辅助功能权限只用于抓选中的文字（合成一次复制、读窗口标题）；没有它也能记自己的想法。
    private func trusted(prompt: Bool) -> Bool {
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt] as CFDictionary)
    }

    /// 记一条：有选区就先把摘录存下，再弹输入条；没选区弹空输入条。pinned = 「记一条并钉住」：同样的流程，以钉住的状态打开。
    /// 钉住的输入条还开着（或这次要钉住一条开着的）：不存、不另开，就地钉住并把键盘拿回来，已经打的字原样留着。
    private func capture(pinned: Bool = false) {
        if bar.refocus(pinning: pinned) { return }
        if bar.isVisible { bar.commit() }
        guard NSApp.keyWindow == nil else {             // 焦点在自己的窗口里（浮窗、设置、引导）：没有可抓的东西
            bar.show(excerpt: "", source: Source(), pinned: pinned)
            return
        }
        var source = Selection.frontSource()
        Selection.grab { [weak self] grabbed in
            source.url = grabbed?.url ?? ""
            self?.bar.show(excerpt: grabbed?.markdown ?? "", source: grabbed == nil ? Source() : source, pinned: pinned)
        }
    }

    // MARK: - 菜单

    func menuNeedsUpdate(_ menu: NSMenu) { fill(menu, trusted: trusted(prompt: false)) }

    /// 摆菜单。正式运行每次打开现摆；预览拿它摆同一份菜单截图（trusted 由预览给）。
    func fill(_ menu: NSMenu, trusted: Bool) {
        menu.removeAllItems()
        let warnings = !trusted || !keymap.failed.isEmpty
        if !trusted {
            menu.addItem(item(t("⚠️ 抓选中的文字需要辅助功能权限，点这里去开", "⚠️ Allow Accessibility Access to Grab Selected Text…"), #selector(openAccessibility)))
        }
        for slot in HotKeySlot.allCases where keymap.failed[slot] != nil {
            menu.addItem(item(t("⚠️ 快捷键 \(keymap.label(slot)) 没注册上，点这里去换一个",
                                "⚠️ \(keymap.label(slot)) Isn't Working. Choose Another…"), #selector(openSettings)))
        }
        if warnings { menu.addItem(.separator()) }
        menu.addItem(item(t("记一条　　", "New Note    ") + keymap.label(.capture), #selector(captureFromMenu)))
        menu.addItem(item(t("记一条并钉住　　", "New Pinned Note    ") + keymap.label(.pin), #selector(capturePinnedFromMenu)))
        menu.addItem(item(t("显示 / 收起浮窗　　", "Show or Hide Panel    ") + keymap.label(.panel), #selector(togglePanel)))
        menu.addItem(.separator())
        menu.addItem(item(t("打开数据目录", "Open Data Folder"), #selector(openData)))
        let login = item(t("开机后自动启动", "Launch at Login"), #selector(toggleLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        menu.addItem(item(t("设置…", "Settings…"), #selector(openSettings)))
        if let updater {                                // 开发版没有这一项
            let check = item(updater.waiting.map { t("安装新版本 \($0)…", "Install Version \($0)…") } ?? t("检查更新…", "Check for Updates…"),
                             updater.canCheck ? #selector(checkForUpdates) : nil)
            menu.addItem(check)
        }
        menu.addItem(.separator())
        menu.addItem(item(t("退出 \(Config.flavor.name)", "Quit \(Config.flavor.name)"), #selector(quit)))
    }

    private func item(_ title: String, _ action: Selector?) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func captureFromMenu() { bar.show(excerpt: "", source: Source()) }
    @objc private func capturePinnedFromMenu() {
        if !bar.refocus(pinning: true) { bar.show(excerpt: "", source: Source(), pinned: true) }
    }
    @objc private func togglePanel() { panel.toggle() }
    @objc private func openData() { NSWorkspace.shared.open(Config.dataRoot()) }
    @objc private func openSettings() { settings.show() }
    @objc private func checkForUpdates() { updater?.check() }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func openAccessibility() { setup.askAccessibility() }

    /// 和设置里的开关是同一个动作，两处读的都是系统的登录项状态。
    @objc private func toggleLogin() { setup.setLogin(SMAppService.mainApp.status != .enabled) }
}

/// 预览：只把浮窗、输入条、设置窗口或首次引导摆出来给人看，供截图自检。
/// 不注册快捷键、不接管键盘、偏好另存一处；必须用 FLODEA_DATA 指定数据目录，绝不落到真实数据上。
/// 设置和引导里的「主目录」换成 FLODEA_DATA 旁边的一个临时目录，开机启动和授权是假的：预览里什么按钮都不会改到真东西。
/// 用法：FLODEA_PREVIEW=panel|bar|settings|onboarding|tip（tip：贴到前台的提示，[PREVIEW_ARMED=条数] 或 [PREVIEW_TIP=一句回执 PREVIEW_TONE=done|failed|busy|ready|undone]） FLODEA_DATA=<临时目录> [FLODEA_LANG=en|zh]（界面用哪种语言，不给就跟系统）[PREVIEW_GROUPING=day|tag|none|thing] [PREVIEW_SELECT_ALL=1]
///      [PREVIEW_WORDS=…（图片写成 ![](完整路径)，摆在原位）] [PREVIEW_EXCERPT=…] [PREVIEW_IMAGE=<图片路径>（接在最后）] [PREVIEW_HOVER=n（摆成鼠标停在第 n 张图上）] [PREVIEW_SUGGEST=tag:选|mention:] [PREVIEW_KEYS=1]
///      浮窗：[PREVIEW_POPOVER=layout|filter]（摆成这张卡片开着）[PREVIEW_CURSOR=<项的 id，如 grouping:thing>]（卡片里键盘停在这一项）[PREVIEW_SIZE=宽x高]（浮窗摆成这么大）
///            [PREVIEW_SORT=newest|oldest] [PREVIEW_STATUS=any|open|done|archived] [PREVIEW_PERIOD=today|week|month] [PREVIEW_TAG=<标签>]
///            [PREVIEW_SCROLL=top|middle|end]（列表摆成停在开头 / 中间 / 末尾）
///            [PREVIEW_JUMP_AWAKE=top|bottom]（摆成刚往上 / 往下滚过、到开头 / 到末尾的胶囊开着）[PREVIEW_JUMP_HOVER=top|bottom]（摆成鼠标停在这一头的入口上）
///            [PREVIEW_JUMP_GO=top|bottom]（摆出来 2.5 秒后走一次到开头 / 到末尾，配 KEEP=1 连拍看过渡）
///            [PREVIEW_SINK=0]（「用过的排到最后」摆成关着）[PREVIEW_USED_OPEN=1]（每段的「已用」都展开）[PREVIEW_MENU=<第几张卡，从 0 数>]（在这张卡上弹出右键菜单，键盘鼠标空闲满 3 秒才弹）
///      [PREVIEW_LOOK=edit|draft|format|pinned]（摆成「修改这一条」「上次没写完的」、排版按钮展开或已钉住的样子；可用逗号叠着摆，如 format,pinned）[PREVIEW_DARK=1|0]（按深色 / 浅色外观画，不给就跟系统）
///      设置：[PREVIEW_SETTINGS_PAGE=general|shortcuts|agents|about]（停在这一页）
///            [PREVIEW_SCREEN=宽x高]（设置和引导摆进这么大的一块「屏幕」）[PREVIEW_FRAME_OUT=<文件>]（窗口摆在哪写进去）
///            [PREVIEW_INSTALLED=1]（命令行和 skill 摆成已装好）[PREVIEW_LOGIN=0]（开机启动摆成关着）[PREVIEW_RECORDING=capture|panel]（摆成正在录）
///            [PREVIEW_SWITCH=en|zh|system]（摆出来一秒后按一下「界面语言」的这个选项，看不重开就换过来；这时别给 FLODEA_LANG，它压过用户的选择）
///            [PREVIEW_PRESS=capture|panel]（替这个快捷键按一次 ⌘K，走真按键的同一个函数，看「不能用」的提示）[PREVIEW_RECEIPT=<一句话>]
///            [PREVIEW_UPDATES=1]（摆出「更新」一段，预览本身是开发版、平时没有这一段）[PREVIEW_AUTO=0]（自动检查摆成关着）[PREVIEW_BETA=1]（接收测试版摆成开着）
///      菜单：FLODEA_PREVIEW=menu 用正式运行的同一个 fill 摆出菜单栏菜单（带「检查更新…」；[PREVIEW_WAITING=<版本号>] 摆成后台已查到新版本），
///            弹出来的菜单会接走键盘，所以键盘鼠标空闲不到 3 秒就不弹、直接退出；8 秒后自己收起
///      引导：[PREVIEW_STEP=1|2|3] [PREVIEW_TRUSTED=1]（摆成已授权）[PREVIEW_RECORDED=1]（第三步摆成已记下第一条）
///      [PREVIEW_THING=<事的名字>] [PREVIEW_PICKING=1|then-stop]（then-stop = 先摆出选事的列表，3 秒后收起，用来看阴影有没有跟着变）[PREVIEW_HIGHLIGHT=<第几项，从 0 数>]（候选列表里高亮移到这一项，看列表跟不跟着滚）[PREVIEW_MOVES=down,right,…]（选事时依次走这几步，走的是真按键会走的同一个函数）[PREVIEW_QUERY=<字>]（选事时已经打了这几个字）
final class PreviewDelegate: NSObject, NSApplicationDelegate {
    private let env = ProcessInfo.processInfo.environment
    private var keep: AnyObject?                        // 设置窗口或引导：留着，别被释放
    private lazy var defaults: UserDefaults = {
        UserDefaults().removePersistentDomain(forName: "com.axe.flodea.preview")
        return UserDefaults(suiteName: "com.axe.flodea.preview") ?? .standard      // 拿不到单独的域就用本进程自己的，不能崩
    }()
    private lazy var model = Model(store: NoteStore(), defaults: defaults, board: NSPasteboard(name: NSPasteboard.Name("flodea-preview")))   // 预览里的复制不动系统剪贴板
    private lazy var bar = CaptureBar(model: model)
    private lazy var panel = FloatPanel(model: model, remembersFrame: false)
    private lazy var setup: Setup = {
        let home = URL(fileURLWithPath: env["FLODEA_DATA"] ?? "").deletingLastPathComponent().appendingPathComponent("preview-home")
        let installer = Installer(home: home)
        if env["PREVIEW_INSTALLED"] == "1" { try? installer.installCLI(); try? installer.installSkill() }
        let setup = Setup(keymap: model.keymap, installer: installer, login: .fake(env["PREVIEW_LOGIN"] != "0"), defaults: defaults,
                          locate: { (Config.standardRoot(), .standard) })      // 显示成新用户看到的默认位置
        setup.trusted = { [env] in env["PREVIEW_TRUSTED"] == "1" }
        setup.remember = { _ in }                       // 「更改…」选了文件夹也不写这一份的数据目录指针
        if env["PREVIEW_UPDATES"] == "1" { setup.updates = updates }
        setup.refresh()
        return setup
    }()
    private lazy var updates: Updater = {
        if env["PREVIEW_BETA"] == "1" { defaults.set(true, forKey: Updater.betaKey) }
        return Updater.preview(defaults: defaults, automatic: env["PREVIEW_AUTO"] != "0", waiting: env["PREVIEW_WAITING"])
    }()

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !(env["FLODEA_DATA"] ?? "").isEmpty else { print("预览必须指定 FLODEA_DATA"); exit(2) }
        Lang.shared.apply(choice: defaults.string(forKey: Language.preferenceKey))      // FLODEA_LANG 优先，和正式运行同一个取值顺序
        KeyPanel.inert = true                           // 预览窗口一律不接键盘
        KeysButton.alwaysOpen = env["PREVIEW_KEYS"] == "1"
        if let dark = env["PREVIEW_DARK"] { NSApp.appearance = NSAppearance(named: dark == "1" ? .darkAqua : .aqua) }   // 不给就跟系统
        if env["FLODEA_PREVIEW"] == "menu" { return menu() }
        if env["FLODEA_PREVIEW"] == "tip" {                 // 贴到前台的提示：备好（PREVIEW_ARMED=条数）或一句回执（PREVIEW_TIP=字）
            let hud = PasteHUD()
            let tones: [String: Receipt.Tone] = ["done": .done, "failed": .failed, "busy": .busy, "ready": .ready, "undone": .undone]
            if let message = env["PREVIEW_TIP"] { hud.show(message, tone: tones[env["PREVIEW_TONE"] ?? ""] ?? .done) }
            else { hud.showArmed(PasteArm.label(Int(env["PREVIEW_ARMED"] ?? "") ?? 3)) }
            keep = hud
            return
        }
        if env["FLODEA_PREVIEW"] == "settings" {
            let window = SettingsWindow(setup: setup, page: env["PREVIEW_SETTINGS_PAGE"])
            window.show(preview: true, in: screen)
            report(window.frame)
            if let slot = env["PREVIEW_RECORDING"].flatMap(HotKeySlot.init(rawValue:)) { setup.record(slot) }
            if let slot = env["PREVIEW_PRESS"].flatMap(HotKeySlot.init(rawValue:)) {
                setup.record(slot)
                if let press = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: 0,
                                                context: nil, characters: "k", charactersIgnoringModifiers: "k", isARepeat: false, keyCode: 40) {
                    _ = setup.take(press)
                }
            }
            if let receipt = env["PREVIEW_RECEIPT"] { setup.flash(receipt) }
            if let code = env["PREVIEW_SWITCH"] {          // 窗口摆出来一秒后换语言，走「界面语言」按钮的同一个函数：看不重开能不能跟着换
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [setup] in setup.setLanguage(Language(code: code)) }
            }
            keep = window
        } else if env["FLODEA_PREVIEW"] == "onboarding" {
            let window = OnboardingWindow(setup: setup, firstRun: FirstRun(defaults: defaults)) { [model] in model.$notes.map(\.count).eraseToAnyPublisher() }
            window.show(step: max(0, (Int(env["PREVIEW_STEP"] ?? "") ?? 1) - 1), recorded: env["PREVIEW_RECORDED"] == "1", preview: true, in: screen)
            report(window.frame)
            keep = window
        } else if env["FLODEA_PREVIEW"] == "bar" {
            let pictures = env["PREVIEW_IMAGE"].flatMap { path in (try? Data(contentsOf: URL(fileURLWithPath: path))).map { [Picture(data: $0, ext: "png")] } } ?? []
            let parts = (env["PREVIEW_SUGGEST"] ?? "").split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            let suggest: Suggest? = parts.first == "tag" ? .tag(parts.last ?? "") : (parts.first == "mention" ? .mention(parts.count > 1 ? parts[1] : "") : nil)
            bar.preview(excerpt: env["PREVIEW_EXCERPT"] ?? "", words: env["PREVIEW_WORDS"] ?? "", pictures: pictures, suggest: suggest,
                        thing: env["PREVIEW_THING"], picking: env["PREVIEW_PICKING"] != nil, thenStopPicking: env["PREVIEW_PICKING"] == "then-stop", look: env["PREVIEW_LOOK"] ?? "", highlight: Int(env["PREVIEW_HIGHLIGHT"] ?? "") ?? 0, moves: (env["PREVIEW_MOVES"] ?? "").split(separator: ",").map(String.init), query: env["PREVIEW_QUERY"] ?? "",
                        hover: Int(env["PREVIEW_HOVER"] ?? "") ?? 0)
        } else {
            model.pinned = true                         // 钉住：别人在别处点鼠标时预览窗不会被收起
            let edges = ["top": ListEdge.top, "bottom": .bottom]
            JumpLook.awake = edges[env["PREVIEW_JUMP_AWAKE"] ?? ""]
            JumpLook.hover = edges[env["PREVIEW_JUMP_HOVER"] ?? ""]
            if let grouping = env["PREVIEW_GROUPING"].flatMap(Query.Grouping.init(rawValue:)) { model.filter.grouping = grouping }
            if let sort = env["PREVIEW_SORT"].flatMap(Query.Sort.init(rawValue:)) { model.filter.sort = sort }
            if let status = env["PREVIEW_STATUS"].flatMap(Query.Status.init(rawValue:)) { model.filter.status = status }
            if let period = env["PREVIEW_PERIOD"].flatMap(Query.Period.init(rawValue:)) { model.filter.period = period }
            model.popover = env["PREVIEW_POPOVER"].flatMap(Popover.init(rawValue:))
            model.choiceCursor = env["PREVIEW_CURSOR"]
            model.sinksUsed = env["PREVIEW_SINK"] != "0"
            if env["PREVIEW_USED_OPEN"] == "1" { model.expanded = Set(model.sections.map(\.id)) }      // 每段的「已用」都展开
            if let tag = env["PREVIEW_TAG"] { model.filter.tags = [tag] }
            if env["PREVIEW_SELECT_ALL"] == "1" { model.selectAll() }
            if let size = env["PREVIEW_SIZE"]?.split(separator: "x").compactMap({ Double($0) }), size.count == 2 {   // 宽x高：看窄的、矮的浮窗里卡片出不出界
                panel.panel.setContentSize(NSSize(width: size[0], height: size[1]))
            }
            panel.show(takeKeyboard: false)
            if let index = env["PREVIEW_MENU"].flatMap(Int.init), model.visible.indices.contains(index) { cardMenu(model.visible[index]) }
        }
    }
}

extension PreviewDelegate {
    /// PREVIEW_SCREEN=宽x高：设置和引导摆进一块这么大的「屏幕」（画在主屏正中），看小屏幕上出不出界；不给 = 鼠标所在的屏幕。
    var screen: NSRect? {
        guard let size = env["PREVIEW_SCREEN"]?.split(separator: "x").compactMap({ Double($0) }), size.count == 2,
              let main = NSScreen.main?.visibleFrame else { return nil }
        return NSRect(x: main.midX - size[0] / 2, y: main.midY - size[1] / 2, width: size[0], height: size[1])
    }

    /// PREVIEW_FRAME_OUT=<文件>：把窗口摆在哪写进去（「左 下 宽 高」，相对 PREVIEW_SCREEN 那块屏幕的左下角），拼底板图用。
    func report(_ frame: NSRect) {
        guard let path = env["PREVIEW_FRAME_OUT"] else { return }
        let origin = screen?.origin ?? .zero
        try? "\(frame.minX - origin.x) \(frame.minY - origin.y) \(frame.width) \(frame.height)\n".write(toFile: path, atomically: true, encoding: .utf8)
    }

    /// 摆一张卡的右键菜单（菜单项和右键、「…」是同一份 Model.actions）。弹出的菜单会接走键盘：键盘鼠标空闲不到 3 秒就不弹；8 秒后自己收起，点了什么都不执行。
    fileprivate func cardMenu(_ note: Note) {
        let idle = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: CGEventType(rawValue: ~0)!)
        guard idle >= 3 else { print("键盘鼠标 \(Int(idle)) 秒前还有人在用，不弹菜单"); return }
        let menu = NSMenu()
        menu.autoenablesItems = false                   // 只摆样子：项没有动作，也要照常画成能点的样子
        for action in model.actions(for: note) {
            menu.addItem(action.map { NSMenuItem(title: $0.title, action: nil, keyEquivalent: "") } ?? .separator())
        }
        let close = Timer(timeInterval: 8, repeats: false) { _ in menu.cancelTracking() }
        RunLoop.main.add(close, forMode: .common)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [panel] in
            let frame = panel.frame
            menu.popUp(positioning: nil, at: NSPoint(x: frame.minX + 120, y: frame.maxY - 190), in: nil)
        }
    }

    /// 摆菜单栏菜单：和正式运行同一个 fill，只是更新那一项用预览的 Updater、辅助功能摆成已授权。
    /// 弹出的菜单会接走键盘：键盘鼠标空闲不到 3 秒（有人在用）就不弹；8 秒后自己收起。菜单里的动作在预览里点了也碰不到真东西。
    fileprivate func menu() {
        let idle = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: CGEventType(rawValue: ~0)!)
        guard idle >= 3 else { print("键盘鼠标 \(Int(idle)) 秒前还有人在用，不弹菜单"); exit(3) }
        let app = AppDelegate()
        app.updater = updates
        let menu = NSMenu()
        app.fill(menu, trusted: true)
        keep = app
        let close = Timer(timeInterval: 8, repeats: false) { _ in menu.cancelTracking() }
        RunLoop.main.add(close, forMode: .common)
        DispatchQueue.main.async {
            let screen = NSScreen.main?.visibleFrame ?? .zero
            menu.popUp(positioning: nil, at: NSPoint(x: screen.midX - 120, y: screen.maxY - 80), in: nil)
            exit(0)
        }
    }
}

let previewing = ProcessInfo.processInfo.environment["FLODEA_PREVIEW"] != nil

// 已有一个在运行就退出，避免两份抢同一组快捷键。预览不注册快捷键，可以和正式的那份并存。
let me = NSRunningApplication.current
let twins = NSRunningApplication.runningApplications(withBundleIdentifier: me.bundleIdentifier ?? "")
if !previewing, twins.contains(where: { $0 != me }) { exit(0) }

let app = NSApplication.shared
let delegate: NSApplicationDelegate = previewing ? PreviewDelegate() : AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
