// [INPUT]: Sparkle（SPUUpdater 检查 / 下载 / 校验 / 替换 / 重开 · SPUStandardUserDriver 它自带的更新窗口）· FlodeaCore.Config（哪一份会更新 · 收哪些渠道）
//          · Info.plist 里的 SUFeedURL / SUPublicEDKey（bundle.sh 写进去、随签名封死）· UserDefaults（「接收测试版」）· t() · Log
// [OUTPUT]: Updater：自动更新的状态与动作（检查更新 · 自动检查开关 · 接收测试版开关 · 后台查到新版本时菜单里提醒一句 · 每一步写进日志）
//           Updater.start 只给会更新的那一份（Config.flavor.updates）建，开发版和预览拿到 nil；Updater.preview 只摆样子不联网
//           Updater.trouble / words：Sparkle 报错时给用户看的那句话（连不上更新服务器 · 没通过校验），按界面语言；认不出的照 Sparkle 原话
// [POS]: FlodeaApp/Setup 里唯一碰 Sparkle 的地方。菜单的「检查更新…」和设置里的「更新」一段都只读它、动作都调它
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import FlodeaCore
import Sparkle

final class Updater: NSObject, ObservableObject {
    /// 「接收测试版」记在偏好里的键。不开 = 只收正式版。
    static let betaKey = "betaUpdates"

    @Published private(set) var automatic: Bool                // 自动检查（Sparkle 自己记在本程序的偏好里，默认开：Info.plist 的 SUEnableAutomaticChecks）
    @Published private(set) var beta: Bool                     // 接收测试版（默认关）
    @Published private(set) var waiting: String?               // 后台查到、还没人看过的新版本号：菜单里那一项改成「安装新版本 …」
    @Published private(set) var canCheck = true

    private let defaults: UserDefaults
    private var updater: SPUUpdater?                           // 预览和单测里没有：只摆样子，不联网
    private var driver: Driver?
    private var watch: NSKeyValueObservation?

    private init(defaults: UserDefaults, automatic: Bool) {
        self.defaults = defaults
        self.automatic = automatic
        beta = defaults.bool(forKey: Self.betaKey)
    }

    /// 只有会更新的那一份才有（判断只问 Config.flavor）。开发版、预览、单测拿到 nil：菜单和设置里也就没有更新的入口，不联网。
    static func start(defaults: UserDefaults) -> Updater? {
        guard Config.flavor.updates else { return nil }
        let me = Updater(defaults: defaults, automatic: true)
        me.begin()
        return me
    }

    /// 预览和单测：摆出设置和菜单里的样子，开关只改自己和给的偏好，不碰 Sparkle、不联网。waiting = 摆成后台已查到这个新版本。
    static func preview(defaults: UserDefaults, automatic: Bool, waiting: String? = nil) -> Updater {
        let me = Updater(defaults: defaults, automatic: automatic)
        me.waiting = waiting
        return me
    }

    private func begin() {
        let driver = Driver(hostBundle: .main, delegate: self)
        let updater = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: driver, delegate: self)
        self.driver = driver
        self.updater = updater
        do {
            try updater.start()
        } catch {
            Log.write("自动更新没能启动：\(error.localizedDescription)")
        }
        // 旧版 Sparkle 允许把更新源写进偏好、而且比 Info.plist 优先。本程序从不这样写：有就清掉，并且下面的 feedURLString 只认 Info.plist
        if let stale = updater.clearFeedURLFromUserDefaults() { Log.write("清掉了偏好里的更新源 \(stale.absoluteString)，只用应用包里写死的那个") }
        automatic = updater.automaticallyChecksForUpdates
        watch = updater.observe(\.canCheckForUpdates, options: [.initial, .new]) { [weak self] updater, _ in
            DispatchQueue.main.async { self?.canCheck = updater.canCheckForUpdates }
        }
        Log.write("自动更新：\(automatic ? "自动检查" : "不自动检查") · 测试版\(beta ? "收" : "不收") · 更新源 \(feed ?? "（没有）")")
    }

    /// 更新源：只认应用包 Info.plist 里的 SUFeedURL。它随签名封在包里，改了签名就坏，系统不让打开；偏好、环境变量都改不了它。
    private var feed: String? { Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String }

    // MARK: - 动作

    /// 菜单里的「检查更新…」：用户点的，结果一定要有一句话（有新版 · 已是最新 · 连不上）。
    func check() {
        guard let updater else { return }
        Log.write("检查更新（手动）")
        updater.checkForUpdates()
    }

    func setAutomatic(_ on: Bool) {
        automatic = on
        updater?.automaticallyChecksForUpdates = on            // Sparkle 记进偏好，并自己重排下一次检查
    }

    func setBeta(_ on: Bool) {
        beta = on
        if on { defaults.set(true, forKey: Self.betaKey) } else { defaults.removeObject(forKey: Self.betaKey) }
        guard let updater else { return }                      // 预览和单测：只改自己，不写日志
        updater.resetUpdateCycleAfterShortDelay()
        Log.write("接收测试版：\(on ? "开" : "关")")
    }

    /// 这一次检查除了正式版还收哪些渠道。
    var channels: Set<String> { Config.updateChannels(beta: beta) }

    // MARK: - 出错时那句话

    enum Trouble: Equatable {
        case unreachable                                    // 清单或安装包拿不到、读不懂：没联网，或者更新源还没上线（404）
        case verify                                         // 安装包解不开、不是合法的更新：不装
    }

    /// 实测（scripts/updates/trial.sh）：清单连不上、404 都报 2001（下载出错），安装包签名对不上报 4005（安装出错，Sparkle 自己的话已经说清「未正确签名」），
    /// 4005 也包括别的安装失败，所以不改它的说法。
    static func trouble(_ code: Int) -> Trouble? {
        switch SUError(rawValue: OSStatus(code)) {
        case .appcastParseError, .appcastError, .resumeAppcastError, .invalidFeedURLError, .insecureFeedURLError, .downloadError: .unreachable
        case .unarchivingError, .signatureError, .validationError, .notValidUpdateError: .verify
        default: nil
        }
    }

    /// 给用户看的标题和一句话。认不出的错误返回 nil，照 Sparkle 原来的说法。
    static func words(_ trouble: Trouble, in language: Language = Lang.shared.language) -> (title: String, detail: String) {
        let t = language.text
        return switch trouble {
        case .unreachable:
            (t("暂时连不上更新服务器", "Can't Reach the Update Server"),
             t("可能没联网，也可能更新服务还没上线。Flodea 照常能用，现在这一版不受影响；过一会儿再从菜单里点「检查更新…」。",
               "You may be offline, or the update server may not be available yet. Flodea keeps working, and your current version isn't affected. Try Check for Updates again later."))
        case .verify:
            (t("新版本没通过校验，没有安装", "The Update Failed Verification and Wasn't Installed"),
             t("下载到的文件不是一个完好的更新，Flodea 没有用它。现在这一版不受影响。",
               "The downloaded file isn't a valid update, so Flodea didn't use it. Your current version isn't affected."))
        }
    }

    /// Sparkle 自带的更新窗口照用，只把出错时那一句换成人话。
    private final class Driver: SPUStandardUserDriver {
        override func showUpdaterError(_ error: any Error, acknowledgement: @escaping () -> Void) {
            let raw = error as NSError
            Log.write("更新出错（弹给用户看）：\(raw.domain) \(raw.code) \(raw.localizedDescription)")
            guard raw.domain == SUSparkleErrorDomain, let trouble = Updater.trouble(raw.code) else {
                return super.showUpdaterError(error, acknowledgement: acknowledgement)
            }
            let (title, detail) = Updater.words(trouble)
            // 有「恢复建议」时，Sparkle 的弹窗把说明当标题、建议当正文
            let plain = NSError(domain: raw.domain, code: raw.code, userInfo: [NSLocalizedDescriptionKey: title, NSLocalizedRecoverySuggestionErrorKey: detail])
            super.showUpdaterError(plain, acknowledgement: acknowledgement)
        }
    }
}

// MARK: - Sparkle 问我们的事

extension Updater: SPUUpdaterDelegate {
    /// 代理给的更新源比偏好里的优先：这样谁往偏好里写更新源都不起作用。
    func feedURLString(for updater: SPUUpdater) -> String? { feed }

    func allowedChannels(for updater: SPUUpdater) -> Set<String> { channels }

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        Log.write("检查更新：有新版本 \(item.displayVersionString)（构建号 \(item.versionString)，渠道 \(item.channel ?? "正式版")）")
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: any Error) {
        Log.write("检查更新：已是最新（\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?")）")
    }

    func updater(_ updater: SPUUpdater, didAbortWithError error: any Error) {
        let raw = error as NSError
        guard raw.code != Int(SUError.noUpdateError.rawValue) else { return }
        Log.write("检查更新没走完：\(raw.domain) \(raw.code) \(raw.localizedDescription)")
    }

    /// 后台下载好、校验过、等退出时安装（用户在 Sparkle 窗口里勾了「以后自动下载安装」才会走到这里）。不抢着装：等用户自己退出。
    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem, immediateInstallationBlock: @escaping () -> Void) -> Bool {
        Log.write("新版本 \(item.displayVersionString) 已下载并通过签名校验，退出时安装")
        return false
    }

    func updater(_ updater: SPUUpdater, willInstallUpdate item: SUAppcastItem) {
        Log.write("开始安装 \(item.displayVersionString)（已通过签名校验）")
    }

    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: (any Error)?) {
        let kind = updateCheck == .updates ? "手动" : "自动"
        Log.write("检查更新（\(kind)）结束" + (error.map { "：\(($0 as NSError).code)" } ?? ""))
    }
}

extension Updater: SPUStandardUserDriverDelegate {
    /// 本程序常驻菜单栏、平时没有窗口：后台查到新版本时 Sparkle 的窗口可能被压在后面，所以菜单里也提醒一句（`waiting`）。
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if !state.userInitiated { waiting = update.displayVersionString }
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) { waiting = nil }

    func standardUserDriverWillFinishUpdateSession() { waiting = nil }
}
