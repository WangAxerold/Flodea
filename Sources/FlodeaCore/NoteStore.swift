// [INPUT]: NoteCodec / Note；文件系统 · 系统首选语言、环境变量、偏好（定界面语言）
// [OUTPUT]: NoteStore（目录仓库：列事〔按名称 / 按最近记过〕、列条目、新增、保存、读新再改、改内容〔edit：内容变了才记修改时间〕、归档与放回〔archive：文件不搬〕、移动、进废纸篓、存图片；未分组与附件目录认哪个名字）· Flavor（我是正式版、开发版还是更新演练用的试用副本，只按应用标识判断；会不会自动更新 `updates`）· Config（本进程是哪一份 · 数据根在哪：取值顺序 · 指针文件、日志与输入条草稿〔draftsFolder，1.11.0：不在数据目录里〕的唯一位置 · 记下用户的选择 · 两个特殊目录的各种叫法 · 更新收哪些渠道）
//           · Language（界面说哪种话：取值顺序 FLODEA_LANG > 用户在设置里选的 > 系统首选语言 > English · 本进程当前的语言 · text(中文, 英文) · 命令行读所在那一份 App 的选择）
// [POS]: FlodeaCore 唯一碰磁盘的地方，也是「本进程是什么样的」（哪一份 · 会不会更新 · 数据在哪 · 说哪种话）的唯一定义处；一条一文件，目录即归属，没有第二份索引
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import Foundation

/// 我是哪一份：正式版、开发版，还是只用来在本机演练自动更新的试用副本。各自的数据目录指针、默认数据目录、日志、命令行名字都由它定，互不干扰。
/// 会不会自动更新也只在这里定（`updates`）。
public enum Flavor: String, Sendable, CaseIterable {
    case release                                        // 用户日常用的那份：com.axe.flodea
    case dev                                            // 开发中的那份：com.axe.flodea.dev
    case trial                                          // 更新演练用的一次性副本：com.axe.flodea.updatetrial（scripts/updates/trial.sh 现摆，用完删）

    public static let releaseID = "com.axe.flodea"
    public var bundleID: String {
        switch self {
        case .release: Self.releaseID
        case .dev: Self.releaseID + ".dev"
        case .trial: Self.releaseID + ".updatetrial"
        }
    }

    /// 只认应用标识，而且只有正式版的标识算正式版、只有试用副本的标识算试用副本。开发版、预览、没装进应用包的调试程序一律当开发版：
    /// 认不出来的那一份永远碰不到真实数据，也不会去联网检查更新。
    public init(bundleID: String?) { self = Self.allCases.first { $0 != .dev && $0.bundleID == bundleID } ?? .dev }

    /// 会不会自动更新：正式版会；试用副本会（演练的就是它，更新源写在它自己的 Info.plist 里，指向本机）；开发版不带这一样。
    public var updates: Bool { self != .dev }

    public var name: String {
        switch self {
        case .release: "Flodea"
        case .dev: "Flodea Dev"
        case .trial: "Flodea Update Trial"
        }
    }
    public var command: String { self == .release ? "flodea" : "flodea-" + suffix }       // 链到 ~/.local/bin/ 的命令行名字
    var folder: String { command }                                                          // ~/.config/<folder>/root
    private var suffix: String { self == .dev ? "dev" : "trial" }

    /// 没选过时的数据目录。开发版和试用副本放在「应用支持」里，不在「文稿」里，也就不会和正式版的默认目录重叠。
    func standardRoot(home: URL) -> URL {
        self == .release ? home.appendingPathComponent("Documents/Flodea")
                         : home.appendingPathComponent("Library/Application Support/\(name)/data")
    }
}

/// 界面说哪种话。译文直接写在用到它的地方（`text("记下", "Save")`），编进程序里：不靠资源包，就没有「包里少了文件、静默退回另一种语言」这回事，
/// 漏写一种语言也编译不过。
public enum Language: String, CaseIterable, Sendable {
    case zh = "zh-Hans"
    case en

    /// 认语言代码：zh、zh-Hans-CN、zh-Hant-TW 都算中文；en、en-CN 都算英文；别的不认。
    public init?(code: String) {
        let lower = code.lowercased()
        if lower.hasPrefix("zh") { self = .zh } else if lower.hasPrefix("en") { self = .en } else { return nil }
    }

    /// 偏好里记用户选了哪种的那个键。没有这个键 = 跟随系统。
    public static let preferenceKey = "language"

    /// 取值顺序：环境变量 FLODEA_LANG（测试、预览、实测用）> 用户在设置里选的 > 系统首选语言里第一个认得的 > English。
    public static func resolve(choice: String? = nil,
                               environment: [String: String] = ProcessInfo.processInfo.environment,
                               preferred: [String] = Locale.preferredLanguages) -> Language {
        if let pinned = environment["FLODEA_LANG"].flatMap(Language.init(code:)) { return pinned }
        if let chosen = choice.flatMap(Language.init(code:)) { return chosen }
        return preferred.lazy.compactMap(Language.init(code:)).first ?? .en
    }

    /// 本进程正在用的语言。App 启动时和用户在设置里换语言时改它；命令行启动时按所在那一份 App 的设置定。
    public static var current = resolve()

    /// 按这种语言挑一句。
    public func text(_ zh: String, _ en: String) -> String { self == .en ? en : zh }

    /// 某一份 App 的设置里选的语言（命令行用：它没有自己的偏好，跟着所在那一份 App 走）。没选过返回 nil。
    public static func choice(for flavor: Flavor) -> String? {
        let domain = flavor.bundleID == Bundle.main.bundleIdentifier ? .standard : UserDefaults(suiteName: flavor.bundleID)
        return domain?.string(forKey: preferenceKey)
    }
}

public enum Config {
    /// 测试版走的更新渠道。appcast 里标了 `<sparkle:channel>beta</sparkle:channel>` 的条目只给打开了「接收测试版」的人；
    /// 没标渠道的是正式版，人人都收。发版脚本（scripts/updates/appcast.swift）写的也是这个名字。
    public static let betaChannel = "beta"

    /// 除了默认渠道以外还收哪些渠道：只看「接收测试版」开没开。
    public static func updateChannels(beta: Bool) -> Set<String> { beta ? [betaChannel] : [] }

    /// 两个特殊目录在各种语言里的名字。新建时按当时的语言起名；认的时候哪个名字都认，磁盘上已经有哪个就用哪个，
    /// 所以老用户的「未分组」照常用，英文用户新建出来的是 Inbox，换语言不改名、不搬文件。
    public static let inboxNames: [Language: String] = [.zh: "未分组", .en: "Inbox"]
    public static let attachmentNames: [Language: String] = [.zh: "_附件", .en: "_attachments"]     // 图片放这里。下划线开头的目录不算「事」

    /// 本进程是哪一份。App 读自己的应用标识；命令行没有自己的标识，顺着可执行文件（链接解开后）往上找所在的 .app。
    public static let flavor = Flavor(bundleID: Bundle.main.bundleIdentifier ?? enclosingAppID(of: executable))

    private static var executable: URL {
        Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments.first ?? "")
    }

    /// 某个可执行文件所在的应用包的标识；不在应用包里返回 nil。
    public static func enclosingAppID(of executable: URL) -> String? {
        var url = executable.resolvingSymlinksInPath()
        while url.pathComponents.count > 1 {
            if url.pathExtension == "app" {
                let plist = url.appendingPathComponent("Contents/Info.plist")
                return (NSDictionary(contentsOf: plist)?["CFBundleIdentifier"] as? String)
            }
            url = url.deletingLastPathComponent()
        }
        return nil
    }

    /// 数据根是从哪儿定下来的。设置窗口据此说明能不能改。
    public enum Origin: Equatable, Sendable {
        case environment                                // 环境变量 FLODEA_DATA：测试、预览用，界面上不能改
        case pointer                                    // 用户选过：指针文件里写的路径
        case standard                                   // 没选过：默认位置
    }

    /// 「数据目录记在哪」只在这一处：指针文件，正式版和开发版各一个。浮窗和命令行都经这里读写，别处不拼这个路径。
    public static func pointer(_ flavor: Flavor = flavor, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        home.appendingPathComponent(".config/\(flavor.folder)/root")
    }

    public static func standardRoot(_ flavor: Flavor = flavor, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        flavor.standardRoot(home: home)
    }

    /// 日志：~/Library/Logs/Flodea.log（开发版是 Flodea Dev.log）。
    public static func logFile(_ flavor: Flavor = flavor, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        home.appendingPathComponent("Library/Logs/\(flavor.name).log")
    }

    /// 取值顺序：环境变量 FLODEA_DATA > 这一份自己的指针文件里的路径 > 这一份的默认目录
    public static func locate(_ flavor: Flavor = flavor,
                              environment: [String: String] = ProcessInfo.processInfo.environment,
                              home: URL = FileManager.default.homeDirectoryForCurrentUser) -> (root: URL, origin: Origin) {
        if let env = environment["FLODEA_DATA"], !env.isEmpty {
            return (URL(fileURLWithPath: expand(env, home: home)), .environment)
        }
        if let path = try? String(contentsOf: pointer(flavor, home: home), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines), !path.isEmpty {
            return (URL(fileURLWithPath: expand(path, home: home)), .pointer)
        }
        return (standardRoot(flavor, home: home), .standard)
    }

    public static func dataRoot() -> URL { locate().root }

    /// 输入条里没记下的草稿放哪（1.11.0）。不放进数据目录：那里一条一个文件，命令行和 AI 会话会读，草稿不是条目。
    /// 取值顺序：环境变量 FLODEA_DRAFTS > 带 FLODEA_DATA 起的实例（测试、实测）放在那个数据目录旁边的 `<数据目录>.drafts`
    /// > 这一份自己的 `~/Library/Application Support/<名字>/Drafts`（正式版 Flodea、开发版 Flodea Dev 各一份）。
    public static func draftsFolder(_ flavor: Flavor = flavor,
                                    environment: [String: String] = ProcessInfo.processInfo.environment,
                                    home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        if let env = environment["FLODEA_DRAFTS"], !env.isEmpty { return URL(fileURLWithPath: expand(env, home: home)) }
        if let data = environment["FLODEA_DATA"], !data.isEmpty {
            let root = URL(fileURLWithPath: expand(data, home: home)).standardizedFileURL
            return root.deletingLastPathComponent().appendingPathComponent(root.lastPathComponent + ".drafts")
        }
        return home.appendingPathComponent("Library/Application Support/\(flavor.name)/Drafts")
    }

    /// 记下用户选的数据目录：只改这一份的指针，不搬、不删任何条目。
    public static func choose(_ root: URL, flavor: Flavor = flavor, home: URL = FileManager.default.homeDirectoryForCurrentUser) throws {
        let file = pointer(flavor, home: home)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try (root.standardizedFileURL.path + "\n").write(to: file, atomically: true, encoding: .utf8)
    }

    /// 指针里允许写 ~/ 开头的路径。
    private static func expand(_ path: String, home: URL) -> String {
        path == "~" ? home.path : (path.hasPrefix("~/") ? home.appendingPathComponent(String(path.dropFirst(2))).path : path)
    }
}

public struct NoteStore: Sendable {
    public let root: URL
    private let language: Language?                    // 新建特殊目录时用哪种叫法；不给就用本进程当时的语言
    private var fm: FileManager { .default }

    public init(root: URL = Config.dataRoot(), language: Language? = nil) {
        self.root = root
        self.language = language
    }

    // MARK: - 两个特殊目录：未分组 · 附件

    /// 未分组目录的名字：磁盘上已有的那个（先认当前语言的叫法，再认别的），都没有就按当前语言起。
    /// 不另存「用的是哪个名字」：磁盘上的目录就是唯一的记录。
    public var inbox: String { existing(Config.inboxNames) }
    var attachments: String { existing(Config.attachmentNames) }

    private func existing(_ names: [Language: String]) -> String {
        let now = language ?? Language.current
        let order = [now] + Language.allCases.filter { $0 != now }
        return order.compactMap { names[$0] }.first { isFolder($0) } ?? names[now]!
    }

    private func isFolder(_ name: String) -> Bool {
        var folder: ObjCBool = false
        return fm.fileExists(atPath: root.appendingPathComponent(name).path, isDirectory: &folder) && folder.boolValue
    }

    /// 是不是未分组。界面上它按当前语言显示，目录名不跟着改。
    public func isInbox(_ thing: String) -> Bool { thing == inbox }

    // MARK: - 读

    /// 所有「事」= 数据根下的非隐藏目录。未分组排第一，其余按名称。
    public func things() -> [String] {
        let names = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey],
                                                 options: .skipsHiddenFiles)) ?? []
        let inbox = inbox
        let dirs = names.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .map(\.lastPathComponent)
            .filter { $0 != inbox && !$0.hasPrefix("_") }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        return [inbox] + dirs
    }

    /// 选事时用的顺序：最近记过或刚建的在前。看每件事里最新那一条的文件名（文件名就是时间）
    /// 和目录是什么时候建的，取晚的那个。不另存一份「上次用到」，那是第二份会过期的记录。
    public func recentThings() -> [String] {
        func latest(_ thing: String) -> String {
            let dir = root.appendingPathComponent(thing)
            let newest = (try? fm.contentsOfDirectory(atPath: dir.path))?.filter { $0.hasSuffix(".md") }.max()
            let made = (try? dir.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            return max(newest ?? "", NoteID.make(made))
        }
        return things().enumerated().map { (stamp: latest($1), order: $0, name: $1) }
            .sorted { ($1.stamp, $0.order) < ($0.stamp, $1.order) }      // 时间新的在前，一样新就按名称
            .map(\.name)
    }

    /// 某件事下的全部条目，新的在前。
    public func notes(in thing: String) -> [Note] {
        let dir = root.appendingPathComponent(thing)
        let files = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil,
                                                 options: .skipsHiddenFiles)) ?? []
        return files.filter { $0.pathExtension == "md" }
            .compactMap { url in
                (try? String(contentsOf: url, encoding: .utf8)).map {
                    NoteCodec.decode($0, id: url.deletingPathExtension().lastPathComponent, thing: thing)
                }
            }
            .sorted { $0.id > $1.id }
    }

    public func all() -> [Note] { things().flatMap(notes(in:)) }

    public func url(of note: Note) -> URL {
        root.appendingPathComponent(note.thing).appendingPathComponent(note.id + ".md")
    }

    // MARK: - 写

    @discardableResult
    public func add(thing: String, excerpt: String = "", words: String = "",
                    source: Source = Source(), now: Date = Date()) throws -> Note {
        var date = now
        var note = Note(id: NoteID.make(date), thing: folder(for: thing), created: now,
                        excerpt: excerpt, words: words, source: source)
        while fm.fileExists(atPath: url(of: note).path) {      // 同一毫秒撞名就往后挪
            date.addTimeInterval(0.001)
            note.id = NoteID.make(date)
        }
        try save(note)
        return note
    }

    /// 原子写：先写临时文件再改名，读的一方永远看不到半截文件。
    public func save(_ note: Note) throws {
        let target = url(of: note)
        try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try NoteCodec.encode(note).write(to: target, atomically: true, encoding: .utf8)
    }

    /// 改一条：先读磁盘上的最新版本再改，别人刚写的内容不会被我手里的旧副本盖掉。
    @discardableResult
    public func update(_ note: Note, _ change: (inout Note) -> Void) throws -> Note {
        var fresh = (try? String(contentsOf: url(of: note), encoding: .utf8))
            .map { NoteCodec.decode($0, id: note.id, thing: note.thing) } ?? note
        change(&fresh)
        try save(fresh)
        return fresh
    }

    /// 改内容（摘录、我的话、图、标签）：读新再改，内容真变了才记下修改时间（文件头的 `edited`）。
    /// 勾掉、换事、归档都不走这里，不算改过；刚记下一条时补上的话和图也不走这里（那是记，不是改）。
    @discardableResult
    public func edit(_ note: Note, now: Date = Date(), _ change: (inout Note) -> Void) throws -> Note {
        try update(note) { fresh in
            let before = (fresh.excerpt, fresh.words)
            change(&fresh)
            if (fresh.excerpt, fresh.words) != before { fresh.edited = now }
        }
    }

    /// 归档（on = true）或放回。文件不搬、图不动，只在文件头记一行归档时间；已经归档的再归档，时间不变。
    @discardableResult
    public func archive(_ note: Note, _ on: Bool, now: Date = Date()) throws -> Note {
        try update(note) { $0.archived = on ? ($0.archived ?? now) : nil }
    }

    @discardableResult
    public func move(_ note: Note, to thing: String) throws -> Note {
        var moved = note
        moved.thing = folder(for: thing)
        guard moved.thing != note.thing else { return note }
        try fm.createDirectory(at: url(of: moved).deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.moveItem(at: url(of: note), to: url(of: moved))
        return moved
    }

    /// 删除 = 进系统废纸篓，可恢复。它带的图片一起进废纸篓。
    public func trash(_ note: Note) throws {
        for link in note.images where isOwnAttachment(link, of: note) {
            try? fm.trashItem(at: attachmentURL(link, of: note), resultingItemURL: nil)
        }
        try fm.trashItem(at: url(of: note), resultingItemURL: nil)
    }

    // MARK: - 图片
    // 图片文件统一放在数据根下的「_附件」里，文件名以条目名开头；正文里写的是从条目所在目录出发的相对链接。
    // 条目在各件事之间移动时，「事」的目录都在同一层，所以链接不用改，移动仍然只是挪一个文件。

    /// 存一张图，返回写进正文的链接。
    public func saveAttachment(_ data: Data, ext: String, for note: Note) throws -> String {
        let folder = attachments
        let dir = root.appendingPathComponent(folder)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        var index = 1
        var name: String { "\(note.id)-\(index).\(ext.lowercased())" }
        while fm.fileExists(atPath: dir.appendingPathComponent(name).path) { index += 1 }
        try data.write(to: dir.appendingPathComponent(name), options: .atomic)
        return "../\(folder)/\(name)"
    }

    /// 正文里的图片链接指向哪个文件。
    public func attachmentURL(_ link: String, of note: Note) -> URL {
        if link.hasPrefix("/") { return URL(fileURLWithPath: link) }
        return URL(fileURLWithPath: link, relativeTo: root.appendingPathComponent(note.thing, isDirectory: true)).standardizedFileURL
    }

    /// 把一张图移进废纸篓（改条目时拿掉了它）。只动这一条自己的图。
    public func trashAttachment(_ link: String, of note: Note) throws {
        guard isOwnAttachment(link, of: note) else { return }
        try fm.trashItem(at: attachmentURL(link, of: note), resultingItemURL: nil)
    }

    /// 这张图是不是这一条自己的（在「_附件」里且文件名以条目名开头）。外链和别处的文件不归它管。
    private func isOwnAttachment(_ link: String, of note: Note) -> Bool {
        let url = attachmentURL(link, of: note)
        return Config.attachmentNames.values.contains(url.deletingLastPathComponent().lastPathComponent)
            && url.lastPathComponent.hasPrefix(note.id + "-")
    }

    public func createThing(_ name: String) throws {
        try fm.createDirectory(at: root.appendingPathComponent(folder(for: name)), withIntermediateDirectories: true)
    }

    /// 一个「事」的名字落到哪个目录：去掉路径分隔符和首尾空白；空名落到未分组；
    /// 未分组的任何一种叫法（「未分组」「Inbox」）也落到未分组，除非磁盘上真有一个这么叫的普通目录。
    public func folder(for thing: String) -> String {
        let name = thing.replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty || name.hasPrefix(".") || name.hasPrefix("_") { return inbox }
        let alias = Config.inboxNames.values.contains { $0.caseInsensitiveCompare(name) == .orderedSame }
        return alias && !isFolder(name) ? inbox : name
    }
}
