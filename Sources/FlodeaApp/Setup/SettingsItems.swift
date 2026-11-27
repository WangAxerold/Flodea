// [INPUT]: Setup（状态与动作）· Keymap · Updater · HotKeySlot / HotKeyRefusal · Lang / t() · InkButtonStyle / InkSwitchStyle / AppIcon / Ink
// [OUTPUT]: SettingsItem（设置里用户能动的每一项，版面只决定放在哪，项本身只有这一份）· SettingsGroup（一张卡片放哪几项、叫什么，按多久碰一次排：通用 · 快捷键 · 数据目录 · 给 AI 会话用 · 更新 · 关于）
//           · SettingsCard（把一组画成一张卡片：项与项之间一道细线，一组最下面的操作行不隔线）· SettingsRow（一项怎么画：文字、回执、动作和 1.9.0 的长条一字不差）
// [POS]: FlodeaApp/Setup 的设置内容；SettingsPages 把卡片排进顶上分页的四页，SettingsWindow 装进窗口
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import FlodeaCore
import SwiftUI

/// 设置里用户能动的每一项。
enum SettingsItem: Hashable {
    case sinkUsed, language, login
    case shortcut(HotKeySlot), resetShortcuts
    case dataFolder, cli, skill
    case autoUpdate, beta, checkUpdates
    case about                                      // 应用图标 · 版本 · 再看一遍引导

    /// 一组最下面的操作行：跟在上一项后面，不隔细线。
    var trailing: Bool { self == .resetShortcuts || self == .checkUpdates }
}

/// 一张卡片。先后按「多久碰一次」：越常动的越靠前。
enum SettingsGroup: String, CaseIterable, Identifiable {
    case general, shortcuts, data, agents, updates, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: t("通用", "General")
        case .shortcuts: t("快捷键", "Shortcuts")
        case .data: t("数据目录", "Data Folder")
        case .agents: t("给 AI 会话用", "For AI Sessions")
        case .updates: t("更新", "Updates")
        case .about: t("关于", "About")
        }
    }

    var items: [SettingsItem] {
        switch self {
        case .general: [.sinkUsed, .language, .login]
        case .shortcuts: HotKeySlot.allCases.map(SettingsItem.shortcut) + [.resetShortcuts]
        case .data: [.dataFolder]
        case .agents: [.cli, .skill]
        case .updates: [.autoUpdate, .beta, .checkUpdates]
        case .about: [.about]
        }
    }
}

/// 一组画成一张卡片；title = nil 时不写组名（这一页只有这一组，页名已经说了）。
struct SettingsCard: View {
    @ObservedObject var setup: Setup
    let group: SettingsGroup
    var title: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title {
                Text(title).font(.system(size: 11, weight: .semibold)).kerning(0.4).foregroundStyle(.secondary)
                    .padding(.leading, 2)
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(group.items.enumerated()), id: \.element) { index, item in
                    if index > 0 {
                        if item.trailing { Color.clear.frame(height: 10) } else { Rectangle().fill(Ink.hairline).frame(height: 1).padding(.vertical, 9) }
                    }
                    SettingsRow(setup: setup, item: item)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Ink.card, in: RoundedRectangle(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Ink.hairline) }
        }
    }
}

/// 一项怎么画。
struct SettingsRow: View {
    @ObservedObject var setup: Setup
    @ObservedObject private var keymap: Keymap
    let item: SettingsItem

    init(setup: Setup, item: SettingsItem) {
        self.setup = setup
        keymap = setup.keymap
        self.item = item
    }

    var body: some View {
        switch item {
        case .sinkUsed: sinkUsed
        case .language: language
        case .login: login
        case .shortcut(let slot): shortcutRow(slot)
        case .resetShortcuts: resetShortcuts
        case .dataFolder: dataFolder
        case .cli: cli
        case .skill: skill
        case .autoUpdate, .beta, .checkUpdates: if let updates = setup.updates { UpdateRow(updates: updates, item: item) }
        case .about: about
        }
    }

    // MARK: - 通用

    private var sinkUsed: some View {
        Toggle(isOn: Binding(get: { setup.sinksUsed }, set: setup.setSinksUsed)) {
            VStack(alignment: .leading, spacing: 2) {
                Text(t("用过的排到最后", "Move used notes to the end")).font(.system(size: 12.5))
                note(t("勾掉的立刻收进这一组最后的「已用」；关掉就留在原位、划线变淡",
                       "A note you mark as used goes straight to Used at the end of its group. Turn this off to leave it in place, struck through."))
            }
        }
        .toggleStyle(InkSwitchStyle())
    }

    private var language: some View {
        HStack(spacing: 8) {
            Text(t("界面语言", "Language")).font(.system(size: 12.5))
            Spacer(minLength: 8)
            languageChoice(nil, t("跟随系统", "System"))
            ForEach(Language.allCases, id: \.self) { languageChoice($0, $0.text("中文", "English")) }   // 每种语言用它自己的话写
        }
    }

    /// 界面语言的一个选项：和筛选按钮、选事的胶囊同一种东西，选中的底深一档，不加粗。
    private func languageChoice(_ choice: Language?, _ title: String) -> some View {
        let on = setup.language == choice
        return Button { setup.setLanguage(choice) } label: {
            Text(title)
                .font(.system(size: 11.5, weight: on ? .medium : .regular))
                .padding(.horizontal, 10).frame(height: 24)
                .background(on ? Ink.lift : Ink.veil, in: Capsule())
                .foregroundStyle(Color.primary.opacity(on ? 0.82 : 0.5))
                .contentShape(Capsule())
                .fixedSize()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(on ? t("已选", "Selected") : "")
    }

    private var login: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: Binding(get: { setup.launchesAtLogin }, set: setup.setLogin)) {
                Text(t("开机后自动启动，在后台待命", "Open at login and wait in the background")).font(.system(size: 12.5))
            }
            .toggleStyle(InkSwitchStyle())
            if setup.loginNeedsApproval {
                HStack {
                    note(t("系统要你在「登录项」里允许一下。", "macOS needs your OK in Login Items."))
                    Spacer()
                    Button(t("打开登录项", "Open Login Items"), action: setup.openLoginItems).buttonStyle(InkButtonStyle())
                }
            }
        }
    }

    // MARK: - 快捷键

    private func shortcutRow(_ slot: HotKeySlot) -> some View {
        let recording = setup.recording == slot
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(slot.title).font(.system(size: 12.5))
                Spacer()
                Button { recording ? setup.stopRecording() : setup.record(slot) } label: {
                    Text(recording ? t("按下新的组合…", "Press keys…") : keymap.label(slot))
                        .font(.system(size: 12, weight: .medium)).monospacedDigit()
                        .foregroundStyle(recording ? .secondary : .primary)
                        .padding(.horizontal, 12).frame(minWidth: 84, minHeight: 26)
                        .background(recording ? Ink.lift : Ink.veil, in: Capsule())
                        .overlay { if recording { Capsule().strokeBorder(Color.primary.opacity(0.35)) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(recording ? t("按下新的组合，Esc 取消", "Press the new shortcut. Esc cancels.") : t("点一下，再按新的组合", "Click, then press the new shortcut"))
                .accessibilityLabel(t("\(slot.title)的快捷键", "Shortcut: \(slot.title)"))
                .accessibilityValue(keymap.label(slot))
            }
            if let why = setup.notices[slot] ?? keymap.failed[slot].map({ notWorking(slot, $0) }) {
                Label(why, systemImage: "exclamationmark.triangle")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// 启动时没注册上：现在按它没有反应，原因照实说。别的程序占着同一个组合查不到，不在这里说。
    private func notWorking(_ slot: HotKeySlot, _ refusal: HotKeyRefusal) -> String {
        t("现在按它没有反应。", "It does nothing right now. ") + refusal.sentence(keymap.label(slot))
    }

    private var resetShortcuts: some View {
        HStack(spacing: 8) {
            note(t("点组合，再按新的键；Esc 取消。", "Click a shortcut, then press new keys. Esc cancels."))
            Spacer()
            Button(t("恢复默认", "Reset"), action: setup.resetShortcuts).buttonStyle(InkButtonStyle())
                .disabled(keymap.isStandard && keymap.failed.isEmpty)
        }
    }

    // MARK: - 数据目录 · 给 AI 会话用

    private var dataFolder: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(setup.root.abbreviated)
                .font(.system(size: 12.5)).lineLimit(2).truncationMode(.middle)
                .textSelection(.enabled)
            note(setup.origin == .environment
                 ? t("这次运行由环境变量 FLODEA_DATA 指定了目录，不能在这里改。",
                     "The FLODEA_DATA environment variable sets the folder for this run, so it can't be changed here.")
                 : t("改到别处只换指向：原来的条目不搬、不删，还留在原来的文件夹里。",
                     "Changing it only switches folders. Your existing notes stay where they are; nothing is moved or deleted."))
            HStack(spacing: 8) {
                Spacer()
                Button(t("在访达中显示", "Show in Finder"), action: setup.revealRoot).buttonStyle(InkButtonStyle())
                Button(t("更改…", "Change…"), action: setup.chooseRoot).buttonStyle(InkButtonStyle())
                    .disabled(setup.origin == .environment)
            }
        }
    }

    private var cli: some View {
        VStack(alignment: .leading, spacing: 0) {
            installRow(title: t("命令行 \(setup.installer.command)", "Command: \(setup.installer.command)"),
                       status: cliStatus,
                       note: t("AI 会话用它读写条目。放在 ~/.local/bin，不用管理员密码。",
                               "AI sessions use it to read and add notes. It goes in ~/.local/bin, so no admin password is needed."),
                       button: setup.cli == .installed ? nil : (setup.cli == .missing ? t("安装", "Install") : t("改指这一份", "Use This Copy")),
                       action: setup.installCLI)
            if setup.cli == .installed {
                HStack(spacing: 8) {
                    note(t("终端里打 \(setup.installer.command) 找不到的话，把这一行加进 ~/.zshrc：",
                           "If your terminal can't find \(setup.installer.command), add this line to ~/.zshrc."))
                    Spacer(minLength: 4)
                    Button(t("复制", "Copy"), action: setup.copyPathLine).buttonStyle(InkButtonStyle())
                }
                .padding(.top, 6)
            }
        }
    }

    private var cliStatus: String {
        switch setup.cli {
        case .installed: t("已安装 · ", "Installed · ") + setup.installer.shown(setup.installer.cliTarget)
        case .missing: t("还没装", "Not installed")
        case .elsewhere(let path):
            path.isEmpty ? t("那里已有一个 flodea，指向一个不存在的文件", "A flodea link is already there, pointing to a missing file")
                : t("那里已有一个 flodea，指向 ", "A flodea link is already there, pointing to ") + (path as NSString).abbreviatingWithTildeInPath
        case .occupied: t("\(setup.installer.shown(setup.installer.cliTarget)) 已被别的文件占用，没有动它",
                          "Another file is already at \(setup.installer.shown(setup.installer.cliTarget)), so it was left alone")
        }
    }

    private var skill: some View {
        installRow(title: t("Claude Code 的 skill", "Claude Code skill"),
                   status: setup.skill == .installed ? t("已安装 · ", "Installed · ") + setup.installer.shown(setup.installer.skillTarget)
                       : (setup.skill == .missing ? t("还没装", "Not installed") : t("这一份 Flodea 没有带 skill", "This copy of Flodea doesn't include the skill")),
                   note: t("装上后，在 Claude Code 里说「把 Flodea 里某件事那组拿来」，它就知道怎么读。已有的不会被覆盖。",
                           "Once it's installed, ask Claude Code to \"get my Flodea notes on a topic\" and it knows how. An existing skill is never replaced."),
                   button: setup.skill == .missing ? t("安装", "Install") : nil,
                   action: setup.installSkill)
    }

    private func installRow(title: String, status: String, note text: String, button: String?, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.system(size: 12.5))
                Spacer(minLength: 12)
                if let button {
                    Button(button, action: action).buttonStyle(InkButtonStyle())
                }
            }
            Text(status).font(.system(size: 11.5)).foregroundStyle(.primary.opacity(0.75))
                .lineLimit(2).truncationMode(.middle)
            note(text)
        }
    }

    // MARK: - 关于

    private var about: some View {
        HStack(spacing: 10) {
            AppIcon(size: 36)
            Text("\(Config.flavor.name) \(setup.version)").font(.system(size: 12.5))
            Spacer()
            Button(t("再看一遍引导", "Show Welcome Guide"), action: setup.openOnboarding).buttonStyle(InkButtonStyle())
        }
    }
}

/// 「更新」一组的三项：自动检查 · 接收测试版 · 立刻检查。开关是墨色的，和开机启动同一种。
private struct UpdateRow: View {
    @ObservedObject var updates: Updater
    let item: SettingsItem

    var body: some View {
        switch item {
        case .autoUpdate:
            VStack(alignment: .leading, spacing: 6) {
                Toggle(isOn: Binding(get: { updates.automatic }, set: updates.setAutomatic)) {
                    Text(t("自动检查更新", "Check for updates automatically")).font(.system(size: 12.5))
                }
                .toggleStyle(InkSwitchStyle())
                note(t("每天看一次有没有新版本，只下载一份版本清单，不发送你的条目和设备信息。有新版本先问你，再下载安装。",
                       "Once a day, Flodea downloads a short list of versions. It doesn't send your notes or details about your Mac. When there's a new version, it asks before installing."))
            }
        case .beta:
            VStack(alignment: .leading, spacing: 6) {
                Toggle(isOn: Binding(get: { updates.beta }, set: updates.setBeta)) {
                    Text(t("接收测试版", "Get beta versions")).font(.system(size: 12.5))
                }
                .toggleStyle(InkSwitchStyle())
                note(t("新功能先出测试版，可能不稳定。关掉后留在现在这一版，等下一个正式版。",
                       "New features arrive in betas first, and they may be rough. Turn this off to stay on your current version until the next release."))
            }
        default:
            HStack {
                Spacer()
                Button(t("检查更新…", "Check for Updates…"), action: updates.check).buttonStyle(InkButtonStyle())
                    .disabled(!updates.canCheck)
            }
        }
    }
}

/// 一行灰色的小字说明，折行不截。
private func note(_ text: String) -> some View {
    Text(text).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
}
