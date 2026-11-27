// [INPUT]: FlodeaApp 的 CaptureBar / KeyPanel（offstage：叫出收起只记一笔，窗口不真摆出来）/ Model；临时数据目录与单独的偏好域
// [OUTPUT]: 输入条钉住的回归测试（1.5.0）：以钉住的状态打开 · 钉住后点别处不收起、打的字还在（对照：没钉住、没写字点别处就收起）· 钉住时再按打开输入条的快捷键只把键盘拿回来、不存不另开 · 没钉住时按「记一条并钉住」就地钉住 · 记下后收起且钉住复位 · Esc 和关闭也复位、草稿照留 · 拖过之后这次打开期间位置不跳、下次打开摆在拖到的地方、改已有的照旧贴着浮窗（1.5.1）· 跨桌面、盖在全屏 App 上
// [POS]: 驱动真的 CaptureBar，不发按键、不摆窗口；真实键盘和鼠标那一段（失去焦点、切 App、拖动、全屏和换桌面）要真按键实测
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import FlodeaCore
import Testing
@testable import FlodeaApp

@MainActor @Suite struct PinTests {
    /// 真的 CaptureBar + 临时数据目录 + 单独的偏好域；收起一次 closes 加一。
    @MainActor final class Rig {
        let bar: CaptureBar
        let store: NoteStore
        var closes = 0
        init() {
            KeyPanel.offstage = true                     // 单测跑在有人在用的桌面上：窗口不真摆出来
            Lang.shared.language = .zh
            store = NoteStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("flodea-pin-\(UUID().uuidString)"), language: .zh)
            let model = Model(store: store, defaults: scratchDefaults(), board: NSPasteboard(name: NSPasteboard.Name("flodea-test-pin")))
            bar = CaptureBar(model: model)
            bar.onClose = { [unowned self] in self.closes += 1 }
        }
        var saved: [String] { store.all().map(\.words) }
    }

    private var escape: NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                         characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: Key.escape)!
    }

    @Test func 记一条并钉住_以钉住的状态打开_记一条照旧不钉住() {
        let rig = Rig()
        rig.bar.show(excerpt: "", source: Source(), pinned: true)
        #expect(rig.bar.isVisible)
        #expect(rig.bar.state.pinned)
        rig.bar.commit()
        rig.bar.show(excerpt: "", source: Source())
        #expect(!rig.bar.state.pinned)
    }

    @Test func 钉住后点别处_不收起_打的字还在() {
        let rig = Rig()
        rig.bar.show(excerpt: "", source: Source(), pinned: true)
        rig.bar.clickedElsewhere()                       // 还没写字：没钉住时这一下就收起了
        #expect(rig.bar.isVisible)
        rig.bar.state.words = "读到一半想到的"
        rig.bar.clickedElsewhere()
        #expect(rig.bar.isVisible)
        #expect(rig.closes == 0)
        #expect(rig.bar.state.words == "读到一半想到的")
        #expect(rig.saved.isEmpty)                       // 不替他存
    }

    @Test func 对照_没钉住_没写字点别处就收起() {
        let rig = Rig()
        rig.bar.show(excerpt: "", source: Source())
        rig.bar.clickedElsewhere()
        #expect(!rig.bar.isVisible)
        #expect(rig.closes == 1)
    }

    @Test func 钉住时再按任一个打开输入条的快捷键_只把键盘拿回来_不存不另开() {
        let rig = Rig()
        rig.bar.show(excerpt: "", source: Source(), pinned: true)
        rig.bar.state.words = "接着写"
        #expect(rig.bar.refocus(pinning: false))         // 「记一条」
        #expect(rig.bar.refocus(pinning: true))          // 「记一条并钉住」
        #expect(rig.bar.isVisible && rig.bar.state.pinned)
        #expect(rig.bar.state.words == "接着写")
        #expect(rig.saved.isEmpty)
        #expect(rig.closes == 0)
    }

    @Test func 没钉住时_记一条照原来的流程_记一条并钉住就地钉住() {
        let rig = Rig()
        #expect(!rig.bar.refocus(pinning: true))         // 输入条没开：照原来的流程开一条新的
        rig.bar.show(excerpt: "", source: Source())
        rig.bar.state.words = "写了一半"
        #expect(!rig.bar.refocus(pinning: false))        // 「记一条」：照原来的流程（存下这条、开一条新的）
        #expect(rig.bar.refocus(pinning: true))          // 「记一条并钉住」：就地钉住，字不动
        #expect(rig.bar.state.pinned)
        #expect(rig.bar.state.words == "写了一半")
        #expect(rig.saved.isEmpty)
    }

    @Test func 记下后收起_钉住复位() {
        let rig = Rig()
        rig.bar.show(excerpt: "", source: Source(), pinned: true)
        rig.bar.state.words = "一边读一边记"
        rig.bar.commit()
        #expect(!rig.bar.isVisible)
        #expect(!rig.bar.state.pinned)
        #expect(rig.saved == ["一边读一边记"])
        #expect(!rig.bar.refocus(pinning: false))        // 收起之后再按「记一条」是开一条新的、不钉住
    }

    @Test func 钉住时Esc_收起_没写完的留作草稿_钉住复位() {
        let rig = Rig()
        rig.bar.show(excerpt: "", source: Source(), pinned: true)
        rig.bar.state.words = "没写完"
        #expect(rig.bar.handle(escape))
        #expect(!rig.bar.isVisible)
        #expect(!rig.bar.state.pinned)
        rig.bar.show(excerpt: "", source: Source())
        #expect(rig.bar.state.words == "没写完")
        #expect(rig.bar.state.fromDraft)
    }

    /// 窗口左上角现在在哪。
    private func corner(_ bar: CaptureBar) -> NSPoint { NSPoint(x: bar.panel.frame.minX, y: bar.panel.frame.maxY) }

    /// 离 from 远的一个角上、摆得下整张卡片的位置（窗口左上角），当作「拖到了那里」。
    /// 输入条整个窗口不出屏幕（CaptureBar.place）：卡片顶只能在 [minY + 最高 + 8, maxY - 8] 里。矮屏幕上（GitHub 运行器的可见范围约 684 点高）
    /// 「离上沿 40 点」摆不下，会被正当地挪回屏幕里，所以两头都收进这个范围再挑，挑出来的地方一定是真拖得到、也该原样摆回来的
    private func farCorner(from: NSPoint) -> NSPoint {
        let bounds = (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main)?.visibleFrame ?? .zero
        let left = bounds.minX + 40 - CaptureBar.margin, right = bounds.maxX - 460 - CaptureBar.margin
        let x = abs(from.x - left) > abs(from.x - right) ? left : right
        let lowest = bounds.minY + CaptureBar.height + 8, highest = bounds.maxY - 8
        let high = max(bounds.maxY - 40, lowest) + CaptureBar.margin, low = min(bounds.minY + CaptureBar.height + 40, highest) + CaptureBar.margin
        let y = abs(from.y - high) > abs(from.y - low) ? high : low
        return NSPoint(x: x, y: y)
    }

    @Test func 拖过之后_这次打开期间位置不跳() {
        let rig = Rig()
        rig.bar.show(excerpt: "", source: Source(), pinned: true)
        let target = farCorner(from: corner(rig.bar))
        rig.bar.panel.setFrameTopLeftPoint(target)                // 相当于拖到了那里
        rig.bar.clickedElsewhere()                                // 钉住时切走
        #expect(rig.bar.refocus(pinning: false))                  // 再按快捷键回来
        rig.bar.toggleFormatting(); rig.bar.toggleFormatting()    // 展开、收起排版
        rig.bar.state.words = (1...8).map { "第 \($0) 行" }.joined(separator: "\n")      // 输入条变高
        rig.bar.state.picking = true; rig.bar.state.picking = false
        #expect(rig.bar.isVisible)
        #expect(corner(rig.bar) == target, "这次打开期间位置跳了：\(corner(rig.bar)) ≠ \(target)")
    }

    @Test func 拖过之后_下次打开摆在拖到的地方() {
        let rig = Rig()
        rig.bar.show(excerpt: "", source: Source())
        let nearMouse = corner(rig.bar)
        rig.bar.commit()
        rig.bar.show(excerpt: "", source: Source())
        #expect(corner(rig.bar) == nearMouse)                     // 没拖过：照旧贴着鼠标
        let target = farCorner(from: nearMouse)
        rig.bar.panel.setFrameTopLeftPoint(target)
        rig.bar.state.words = "挪开了"
        rig.bar.commit()
        rig.bar.show(excerpt: "", source: Source(), pinned: true)
        #expect(corner(rig.bar) == target, "拖过之后再开没摆在拖到的地方：\(corner(rig.bar)) ≠ \(target)")
        rig.bar.handle(escape)
        rig.bar.show(excerpt: "", source: Source())
        #expect(corner(rig.bar) == target)                        // Esc 收起后再开也一样
    }

    @Test func 拖过之后_改已有的照旧贴着浮窗() {
        let rig = Rig()
        rig.bar.show(excerpt: "", source: Source())
        rig.bar.panel.setFrameTopLeftPoint(farCorner(from: corner(rig.bar)))
        rig.bar.state.words = "一条"
        rig.bar.commit()
        let note = try! #require(rig.store.all().first)
        let screen = (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main)?.visibleFrame ?? .zero
        let float = NSRect(x: screen.maxX - 400, y: screen.minY + 40, width: 380, height: 660)
        rig.bar.edit(note, beside: float)
        #expect(abs(rig.bar.panel.frame.maxX - CaptureBar.margin - (float.minX - 6)) < 1, "改已有的该贴在浮窗左边")
    }

    @Test func 窗口跨桌面_盖在全屏App上() {
        let rig = Rig()
        let panel = rig.bar.panel
        #expect(panel.collectionBehavior.contains(.canJoinAllSpaces))
        #expect(panel.collectionBehavior.contains(.fullScreenAuxiliary))
        #expect(panel.level == .statusBar)
        #expect(!panel.hidesOnDeactivate)               // 切到别的 App 不藏起来
    }
}
