// [INPUT]: 应用包里的 Resources/flodea-cli 与 Resources/skill/<语言>/flodea/（zh-Hans · en 各一份）· 用户主目录（可注入，单测和预览用临时目录）· Language（装哪种语言的 skill）
// [OUTPUT]: Installer：命令行装没装、装在哪（链到 ~/.local/bin/flodea；开发版是 flodea-dev）· Claude Code 的 skill 装没装（按装的那一刻的界面语言拷那一份到 ~/.claude/skills/flodea/，已有的绝不覆盖）
// [POS]: FlodeaApp/Setup 里唯一往用户主目录写东西的地方；设置窗口只调它，不自己拼路径
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import FlodeaCore
import Foundation

/// 命令行放 ~/.local/bin：不用管理员密码，不碰系统目录，也不占 Homebrew 的目录；
/// 代价是有的终端默认没把它加进 PATH，所以设置里给一句能复制的 export。skill 里写的是完整路径，不受 PATH 影响。
struct Installer {
    let home: URL
    let resources: URL                              // 应用包的 Contents/Resources
    let command: String                             // 正式版叫 flodea，开发版叫 flodea-dev，两份各链各的
    private let language: Language?                 // 装哪种语言的 skill；不给就用界面正在用的

    init(home: URL = FileManager.default.homeDirectoryForCurrentUser,
         resources: URL = Bundle.main.resourceURL ?? Bundle.main.bundleURL,
         command: String = Config.flavor.command, language: Language? = nil) {
        self.home = home
        self.resources = resources
        self.command = command
        self.language = language
    }

    private var fm: FileManager { .default }
    var cliSource: URL { resources.appendingPathComponent("flodea-cli") }
    var skillSource: URL { resources.appendingPathComponent("skill/\((language ?? Language.current).rawValue)/flodea") }
    var cliTarget: URL { home.appendingPathComponent(".local/bin/\(command)") }
    var skillTarget: URL { home.appendingPathComponent(".claude/skills/flodea") }
    static let pathLine = #"export PATH="$HOME/.local/bin:$PATH""#

    /// 界面上怎么写这个位置：主目录写成 ~。
    func shown(_ url: URL) -> String {
        url.path.hasPrefix(home.path + "/") ? "~" + url.path.dropFirst(home.path.count) : url.path
    }

    // MARK: - 命令行

    enum CLI: Equatable {
        case missing                                // 还没装
        case installed                              // 链着本应用包里的那份
        case elsewhere(String)                      // 有一个链接，指向别处（另一份 Flodea、开发版）
        case occupied                               // 那个位置是一个普通文件，不是我们放的，不动它
    }

    var cli: CLI {
        // attributesOfItem 不跟随链接，读的是链接本身；断掉的链接也算「指向别处」
        guard let attributes = try? fm.attributesOfItem(atPath: cliTarget.path) else { return .missing }
        guard attributes[.type] as? FileAttributeType == .typeSymbolicLink,
              let destination = try? fm.destinationOfSymbolicLink(atPath: cliTarget.path) else { return .occupied }
        let resolved = URL(fileURLWithPath: destination, relativeTo: cliTarget.deletingLastPathComponent()).standardizedFileURL
        return resolved.resolvingSymlinksInPath() == cliSource.standardizedFileURL.resolvingSymlinksInPath()
            ? .installed : .elsewhere(resolved.path)
    }

    /// 装命令行：没有就建链接；原来是指向别处的链接就改指这里。普通文件不碰。
    func installCLI() throws {
        if cli == .occupied {
            throw Failure(t("\(cliTarget.path) 已经有一个不是 Flodea 放的文件，没有动它。",
                            "\(cliTarget.path) is a file Flodea didn't put there, so it was left alone."))
        }
        guard fm.fileExists(atPath: cliSource.path) else {
            throw Failure(t("应用包里没有命令行，重新安装 Flodea 再试。", "The command is missing from the app. Reinstall Flodea and try again."))
        }
        try fm.createDirectory(at: cliTarget.deletingLastPathComponent(), withIntermediateDirectories: true)
        if (try? fm.destinationOfSymbolicLink(atPath: cliTarget.path)) != nil { try fm.removeItem(at: cliTarget) }   // 只删链接本身
        try fm.createSymbolicLink(at: cliTarget, withDestinationURL: cliSource)
    }

    // MARK: - Claude Code 的 skill

    enum Skill: Equatable {
        case missing
        case installed                              // 那个目录已经在了（不管是谁放的，都不覆盖）
        case unavailable                            // 应用包里没带 skill
    }

    var skill: Skill {
        if fm.fileExists(atPath: skillTarget.path) { return .installed }
        return fm.fileExists(atPath: skillSource.appendingPathComponent("SKILL.md").path) ? .missing : .unavailable
    }

    /// 装 skill：只在目标目录不存在时拷过去。已有的一个字不改。
    func installSkill() throws {
        guard skill == .missing else {
            if skill == .installed { return }
            throw Failure(t("应用包里没有带 skill，重新安装 Flodea 再试。", "The skill is missing from the app. Reinstall Flodea and try again."))
        }
        try fm.createDirectory(at: skillTarget.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.copyItem(at: skillSource, to: skillTarget)
    }

    struct Failure: LocalizedError {
        let message: String
        init(_ message: String) { self.message = message }
        var errorDescription: String? { message }
    }
}

extension URL {
    /// 主目录写成 ~，界面上省地方。
    var abbreviated: String { (path as NSString).abbreviatingWithTildeInPath }
}
