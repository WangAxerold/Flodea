// [INPUT]: FlodeaCore.Config（数据目录在哪、记下用户的选择）· FlodeaCore.Language · Lang · Keymap · Installer · Updater（有就在设置里摆「更新」一段）· ServiceManagement（开机启动）· 辅助功能权限
// [OUTPUT]: Setup：设置窗口和首次引导共用的状态与动作（换数据目录 · 录快捷键 · 开机启动 · 界面语言〔跟随系统 / 中文 / English，记在偏好里，换了立刻生效〕· 用过的排到最后〔偏好键 sinkUsed，默认开，换了经 onSinksUsed 让浮窗立刻跟上〕· 装命令行和 skill · 回执）· LoginItem（开机启动，预览换成假的）
// [POS]: FlodeaApp/Setup 的状态中心；两个窗口只读它、动作都调它。和系统打交道的几样都能换掉（主目录 · 开机启动 · 数据目录在哪 · 记下选的数据目录 `remember`），预览里不会改到真东西
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import FlodeaCore
import ServiceManagement

/// 开机启动。正式运行用系统的；预览给一个假的，截图时不去动系统的登录项。
struct LoginItem {
    var isOn: () -> Bool
    var needsApproval: () -> Bool                   // 系统要用户在「登录项」里点一下允许
    var set: (Bool) throws -> Void

    static let system = LoginItem(
        isOn: { SMAppService.mainApp.status == .enabled },
        needsApproval: { SMAppService.mainApp.status == .requiresApproval },
        set: { on in on ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() })

    static func fake(_ on: Bool) -> LoginItem {
        LoginItem(isOn: { on }, needsApproval: { false }, set: { _ in })
    }
}

final class Setup: ObservableObject {
    let keymap: Keymap
    let installer: Installer
    let login: LoginItem
    private let defaults: UserDefaults               // 界面语言的选择记在这里（和快捷键、筛选同一份偏好）
    private let locate: () -> (root: URL, origin: Config.Origin)      // 数据目录现在在哪；预览换成一个只用来显示的
    var trusted: () -> Bool = { AXIsProcessTrusted() }
    var relocate: (URL) -> Void = { _ in }          // 换了数据目录：由 main 接到 Model
    var remember: (URL) throws -> Void = { try Config.choose($0) }  // 记下用户选的数据目录（写指针）；预览换成什么都不写
    var openCapture: () -> Void = {}                // 引导里「点这里打开输入条」
    var openOnboarding: () -> Void = {}             // 设置里「再看一遍引导」
    var applyLanguage: (String?) -> Void = { Lang.shared.apply(choice: $0) }    // 换了语言让整个界面跟上；单测换成记一笔，不动全局
    var onSinksUsed: (Bool) -> Void = { _ in }      // 「用过的排到最后」换了：由 main 接到已经建好的 Model，浮窗立刻跟上
    var updates: Updater?                           // 自动更新：只有会更新的那一份有，设置里才出现「更新」一段

    @Published private(set) var root: URL
    @Published private(set) var origin: Config.Origin
    @Published private(set) var launchesAtLogin = false
    @Published private(set) var loginNeedsApproval = false
    @Published private(set) var cli: Installer.CLI = .missing
    @Published private(set) var skill: Installer.Skill = .missing
    @Published private(set) var isTrusted = false
    @Published private(set) var recording: HotKeySlot?               // 正在录哪个快捷键
    @Published private(set) var notices: [HotKeySlot: String] = [:]  // 快捷键底下的一句话：为什么没改成
    @Published private(set) var receipt: (message: String, failed: Bool)?
    @Published private(set) var language: Language?                  // 用户选的界面语言；nil = 跟随系统
    @Published private(set) var sinksUsed: Bool                      // 用过的排到最后（默认开；和浮窗的 Model 读写同一个偏好键）
    private var receiptTurn = 0

    init(keymap: Keymap, installer: Installer = Installer(), login: LoginItem = .system, defaults: UserDefaults = .standard,
         locate: @escaping () -> (root: URL, origin: Config.Origin) = { Config.locate() }) {
        self.keymap = keymap
        self.installer = installer
        self.login = login
        self.defaults = defaults
        self.locate = locate
        language = defaults.string(forKey: Language.preferenceKey).flatMap(Language.init(code:))
        sinksUsed = defaults.object(forKey: Model.sinkKey) as? Bool ?? true
        (root, origin) = locate()
        refresh()
    }

    var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? t("开发版", "development build") }

    /// 重新读一遍现状（窗口每次摆出来时、做完一件事后）。
    func refresh() {
        (root, origin) = locate()
        launchesAtLogin = login.isOn()
        loginNeedsApproval = login.needsApproval()
        cli = installer.cli
        skill = installer.skill
        isTrusted = trusted()
    }

    /// 用过的排到最后：开 = 勾掉的立刻收到它那一组最后的「已用」里；关 = 留在按时间排的原位，划线变淡。
    func setSinksUsed(_ on: Bool) {
        sinksUsed = on
        defaults.set(on, forKey: Model.sinkKey)
        onSinksUsed(on)
    }

    func flash(_ message: String, failed: Bool = false) {
        receipt = (message, failed)
        receiptTurn += 1
        let turn = receiptTurn
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { [weak self] in
            if self?.receiptTurn == turn { self?.receipt = nil }
        }
    }

    // MARK: - 数据目录

    /// 选一个文件夹当数据目录。只换指向：原来的条目不搬、不删，还在原处。
    func chooseRoot() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = root.deletingLastPathComponent()
        panel.prompt = t("用这个文件夹", "Use This Folder")
        panel.message = t("选一个文件夹放条目。只换指向：原来的条目不会被搬走，也不会被删除。",
                          "Choose a folder for your notes. Flodea only switches to it: your existing notes aren't moved or deleted.")
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url?.standardizedFileURL else { return }
        guard url != root.standardizedFileURL else { flash(t("还是原来的文件夹，没有改。", "That's the folder you're already using.")); return }
        do {
            try remember(url)
            relocate(url)
            let old = root
            refresh()
            flash(t("已改到 \(url.abbreviated)。原来的条目还在 \(old.abbreviated)，没有搬。",
                    "Now using \(url.abbreviated). Your earlier notes are still in \(old.abbreviated)."))
        } catch {
            flash(t("没改成：", "Couldn't change it: ") + error.localizedDescription, failed: true)
        }
    }

    func revealRoot() {
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        NSWorkspace.shared.activateFileViewerSelecting([root])
    }

    // MARK: - 快捷键

    /// 开始录：先把本程序的快捷键全部注销，按下去的组合才会送到窗口里。
    func record(_ slot: HotKeySlot) {
        if recording == nil { keymap.pause() }
        recording = slot
        notices[slot] = nil
    }

    func stopRecording() {
        guard recording != nil else { return }
        recording = nil
        keymap.resume()
    }

    /// 设置窗口收到的按键。正在录：Esc 取消，其余当成新组合。返回 true = 这次按键已用掉。
    func take(_ event: NSEvent) -> Bool {
        guard let slot = recording else { return false }
        let pressed = Shortcut(event: event)
        stopRecording()
        if pressed.key == UInt32(Key.escape), pressed.modifiers == 0 { return true }      // Esc：不改
        switch keymap.change(slot, to: pressed) {
        case .saved: flash(t("\(slot.title)改为 \(pressed.label)。", "\(slot.title): \(pressed.label)"))
        case .rejected(let why): notices[slot] = why
        }
        return true
    }

    func resetShortcuts() {
        stopRecording()
        let problems = keymap.reset()
        notices = [:]
        if problems.isEmpty { flash(t("快捷键已恢复默认。", "Shortcuts reset to the defaults.")) } else { flash(problems.joined(separator: " "), failed: true) }
    }

    // MARK: - 开机启动 · 命令行 · skill

    func setLogin(_ on: Bool) {
        do { try login.set(on) } catch { flash(t("没改成：", "Couldn't change it: ") + error.localizedDescription, failed: true) }
        refresh()
        if launchesAtLogin == on {
            flash(on ? t("开机后会自动启动。", "Flodea will open at login.") : t("开机后不再自动启动。", "Flodea won't open at login."))
        }
    }

    // MARK: - 界面语言

    /// 换界面语言：nil = 跟随系统。记进偏好，立刻生效，不用重开。
    func setLanguage(_ choice: Language?) {
        language = choice
        if let choice { defaults.set(choice.rawValue, forKey: Language.preferenceKey) } else { defaults.removeObject(forKey: Language.preferenceKey) }
        applyLanguage(choice?.rawValue)
        flash(t("界面改为中文。", "Language set to English."))
    }

    func openLoginItems() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension")!)
    }

    func installCLI() {
        do {
            try installer.installCLI()
            refresh()
            flash(t("命令行已装到 \(installer.shown(installer.cliTarget))。", "Command installed at \(installer.shown(installer.cliTarget))."))
        } catch { flash(t("没装成：", "Couldn't install it: ") + error.localizedDescription, failed: true) }
    }

    func installSkill() {
        do {
            try installer.installSkill()
            refresh()
            flash(t("skill 已装到 \(installer.shown(installer.skillTarget))。", "Skill installed at \(installer.shown(installer.skillTarget))."))
        } catch { flash(t("没装成：", "Couldn't install it: ") + error.localizedDescription, failed: true) }
    }

    func copyPathLine() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(Installer.pathLine, forType: .string)
        flash(t("已复制。粘进 ~/.zshrc，新开一个终端就能直接打 \(installer.command)。",
                "Copied. Paste it into ~/.zshrc, then open a new terminal to use \(installer.command)."))
    }

    func reveal(_ url: URL) { NSWorkspace.shared.activateFileViewerSelecting([url]) }

    // MARK: - 辅助功能

    /// 弹出系统的授权提示，并打开「隐私与安全性 → 辅助功能」。
    func askAccessibility() {
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    func checkTrust() {
        let now = trusted()
        if now != isTrusted { isTrusted = now }
    }
}
