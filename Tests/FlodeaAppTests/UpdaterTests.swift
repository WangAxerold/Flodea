// [INPUT]: FlodeaApp 的 Updater / AppDelegate.fill（菜单怎么摆）；单独的偏好域
// [OUTPUT]: 自动更新的回归测试：开发版（单测自己就是）拿不到 Updater、不联网 · 菜单里的「检查更新…」只在有 Updater 时出现、紧跟「设置…」、接到 checkForUpdates、后台查到新版本时写出版本号 · 「接收测试版」记进偏好、关了就删掉、重开读得回来、决定收哪些渠道
//           · Sparkle 报的错按类认（连不上更新服务器 · 没通过校验 · 认不出的照 Sparkle 原话，错误码按实测）· 给用户看的话中英各一句、互不相同
// [POS]: 不起 Sparkle、不联网就能验证更新背后的判断；真的发现 → 下载 → 校验 → 替换 → 重开，在 scripts/updates/trial.sh 里对着本机更新源演练
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import FlodeaCore
import Testing
@testable import FlodeaApp

@MainActor @Suite struct UpdaterTests {
    @Test func 开发版没有更新_菜单和设置里也就没有入口() {
        #expect(Config.flavor == .dev)                                  // 单测没装进应用包，按开发版算
        #expect(Updater.start(defaults: scratchDefaults()) == nil)
    }

    @Test func 接收测试版默认关_只收正式版() {
        let updater = Updater.preview(defaults: scratchDefaults(), automatic: true)
        #expect(!updater.beta)
        #expect(updater.channels.isEmpty)
    }

    @Test func 打开接收测试版_记进偏好_多收测试版渠道_关掉就删() {
        let defaults = scratchDefaults()
        let updater = Updater.preview(defaults: defaults, automatic: true)
        updater.setBeta(true)
        #expect(defaults.bool(forKey: Updater.betaKey))
        #expect(updater.channels == [Config.betaChannel])
        #expect(Updater.preview(defaults: defaults, automatic: true).beta)        // 重开读得回来
        updater.setBeta(false)
        #expect(defaults.object(forKey: Updater.betaKey) == nil)
        #expect(updater.channels.isEmpty)
    }

    @Test func 自动检查的开关只改自己_预览里不碰Sparkle() {
        let updater = Updater.preview(defaults: scratchDefaults(), automatic: true)
        updater.setAutomatic(false)
        #expect(!updater.automatic)
        updater.check()                                                 // 没有 Sparkle：什么也不做，不崩
    }

    @Test func 菜单里的检查更新_只有有Updater的那一份才有_接到同一个函数() {
        let check = Selector(("checkForUpdates"))
        let app = AppDelegate()
        let menu = NSMenu()
        app.fill(menu, trusted: true)
        #expect(!menu.items.contains { $0.action == check })            // 开发版：没有这一项
        app.updater = Updater.preview(defaults: scratchDefaults(), automatic: true)
        app.fill(menu, trusted: true)
        let item = menu.items.first { $0.action == check }
        #expect(item != nil && (item?.target as AnyObject?) === app)
        #expect(menu.items.firstIndex { $0.action == check } == (menu.items.firstIndex { $0.title.hasPrefix(t("设置", "Settings")) } ?? -9) + 1)   // 紧跟「设置…」
        app.updater = Updater.preview(defaults: scratchDefaults(), automatic: true, waiting: "9.9.9")
        app.fill(menu, trusted: true)
        #expect(menu.items.first { $0.action == check }?.title.contains("9.9.9") == true)   // 后台查到新版本：菜单里提醒
    }

    @Test func Sparkle报的错按类认() {
        #expect(Updater.trouble(2001) == .unreachable)                  // 实测：清单连不上、404 都是这一个
        #expect(Updater.trouble(1002) == .unreachable)
        #expect(Updater.trouble(1000) == .unreachable)                  // 清单读不懂（拿到的是一张网页）
        #expect(Updater.trouble(3001) == .verify)
        #expect(Updater.trouble(3002) == .verify)
        #expect(Updater.trouble(4005) == nil)                           // 实测：签名对不上报这个，Sparkle 的原话已经说清「未正确签名」
        #expect(Updater.trouble(1001) == nil)                           // 已是最新：不算出错
        #expect(Updater.trouble(4007) == nil)                           // 用户自己取消：照 Sparkle 原话
        #expect(Updater.trouble(-1) == nil)
    }

    @Test func 给用户看的话中英各一句() {
        for trouble in [Updater.Trouble.unreachable, .verify] {
            let zh = Updater.words(trouble, in: .zh)                    // 语言显式传，不改全局（单测并行跑）
            let en = Updater.words(trouble, in: .en)
            #expect(!zh.title.isEmpty && !zh.detail.isEmpty && !en.title.isEmpty && !en.detail.isEmpty)
            #expect(zh.detail != en.detail)
            #expect(!zh.detail.contains("Error") && !en.detail.contains("error"))      // 不出现看不懂的错误字样
        }
    }
}
