// [INPUT]: FlodeaApp 的 Shortcuts / KeysGrid（快捷键卡片）/ CaptureBar（真的输入条窗口与界面）/ BarLook（尺寸）/ KeyPanel（offstage：不真摆出来）/ Model；临时数据目录与单独的偏好域
// [OUTPUT]: 输入条工具行的回归测试（1.5.0 定稿）：钉住前后输入条一样高（1.8.0）· Aa 在下方展开一行、再点收起（卡片往下长 4 + 26 点，新的一行画在最下面一行下面）· 展开收起时最下面一行除了 Aa 自己亮起来，一个像素都不变（比左右各 16 点以内的内容区：1.9.2 下边留白 12 后，贴边的几列落在圆角的弧里，展开后卡片变高本来就会变）· 选事时排版行变灰（不可用）· 快捷键卡片（KeysCardTests：说明中文 ≤ 7 个字、英文 ≤ 3 个词 · 不写按键 · 有 ⌘↑ ⌘↓ · 分两栏不拆节、读法先左后右 · 380 宽的浮窗里中文两栏、高度不到一栏的六成，300 宽退成一栏 · 输入条中英都两栏）
//           · 快捷键卡片的悬停（KeysHoverTests：键盘按钮自带只盖它的 AppKit 跟踪区、本程序不在前台也报，一进卡片挂在输入条下面 8 点、一出就收 · 输入条很高时卡片底边贴窗口底边）
// [POS]: 不摆窗口、不发按键：界面在内存里画成位图来量。进程里按不到 SwiftUI 的按钮（鼠标事件直接交给窗口它不认；无障碍树只在读屏一类的辅助程序连着时才建），
//        所以 Aa 调的是按钮点的同一个函数 toggleFormatting；真鼠标点 Aa、点排版按钮要实测
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import FlodeaCore
import SwiftUI
import Testing
@testable import FlodeaApp

@MainActor @Suite struct ToolbarTests {
    @MainActor final class Rig {
        let bar: CaptureBar
        let view: NSView
        init() throws {
            KeyPanel.offstage = true                             // 窗口不真摆出来
            Lang.shared.language = .zh
            let store = NoteStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("flodea-toolbar-\(UUID().uuidString)"), language: .zh)
            try store.add(thing: "读书笔记", words: "复利")
            let model = Model(store: store, defaults: scratchDefaults(), board: NSPasteboard(name: NSPasteboard.Name("flodea-test-toolbar")))
            bar = CaptureBar(model: model)
            bar.state.thing = "读书笔记"
            bar.state.things = store.recentThings()
            view = try #require(bar.panel.contentView)
            bar.panel.setFrameOrigin(NSPoint(x: -20_000, y: -20_000))  // SwiftUI 的悬停按真鼠标的位置算：窗口挪到所有屏幕外面，有人正在用鼠标也落不进来
            bar.panel.makeKeyAndOrderFront(nil)                 // offstage：只记成「显示着」，窗口不真摆出来
            settle()
        }

        func settle() {
            RunLoop.main.run(until: Date().addingTimeInterval(0.15))
            view.layoutSubtreeIfNeeded()
        }

        /// 在内存里画一遍整个窗口。
        func picture() throws -> NSBitmapImageRep {
            settle()
            let rep = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: rep)
            return rep
        }

        /// 卡片（输入条）多高，单位是点：沿正中那一列找最后一个属于卡片的像素。内存里画的玻璃底不透明度约 0.55，阴影不到 0.2，取 0.45 为界。
        func cardHeight(_ rep: NSBitmapImageRep) -> CGFloat {
            let scale = CGFloat(rep.pixelsWide) / view.bounds.width
            let x = rep.pixelsWide / 2
            let last = (0..<rep.pixelsHigh).last { (rep.colorAt(x: x, y: $0)?.alphaComponent ?? 0) > 0.45 } ?? 0
            return CGFloat(last + 1) / scale - CaptureBar.margin
        }

        /// 最下面一行那一条（卡片底部内边距之上的 26 点高）的像素，Aa 那一格除外，用来比较展开前后是不是一模一样。
        func bottomRowStrip(_ rep: NSBitmapImageRep, collapsedHeight: CGFloat) -> [UInt32] {
            let scale = CGFloat(rep.pixelsWide) / view.bounds.width
            let top = Int((CaptureBar.margin + collapsedHeight - BarLook.bottom - BarLook.hit) * scale), bottom = Int((CaptureBar.margin + collapsedHeight - BarLook.bottom) * scale)
            // 左右只取按钮所在的内容区：下边留白 12 点时，这一条最底几行落在 22 点圆角的弧里，展开后卡片变高、圆角挪走，角上的像素本来就会变（1.9.2）
            let left = Int((CaptureBar.margin + BarLook.pad) * scale), right = Int((CaptureBar.margin + 440 - BarLook.pad) * scale)
            var pixels: [UInt32] = []
            let aa = Int((CaptureBar.margin + BarLook.pad + 3 * (BarLook.hit + BarLook.gap)) * scale)..<Int((CaptureBar.margin + BarLook.pad + 3 * (BarLook.hit + BarLook.gap) + BarLook.hit) * scale)
            for y in top..<bottom { for x in left..<right where !aa.contains(x) {      // Aa 自己展开时会亮起来，不算
                var p = [Int](repeating: 0, count: 4); rep.getPixel(&p, atX: x, y: y)
                pixels.append(UInt32(p[0]) << 24 | UInt32(p[1]) << 16 | UInt32(p[2]) << 8 | UInt32(p[3]))
            } }
            return pixels
        }

        /// 卡片里一块方形区域（从卡片左上角量，单位是点）里「墨」有多少：每个像素和这块区域里最常见的颜色（底色）差多少，加起来。
        func ink(_ rep: NSBitmapImageRep, x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) -> Double {
            let scale = CGFloat(rep.pixelsWide) / view.bounds.width
            var pixels: [[Int]] = []
            for py in Int((CaptureBar.margin + y) * scale)..<Int((CaptureBar.margin + y + height) * scale) {
                for px in Int((CaptureBar.margin + x) * scale)..<Int((CaptureBar.margin + x + width) * scale) {
                    var p = [Int](repeating: 0, count: 4); rep.getPixel(&p, atX: px, y: py); pixels.append(p)
                }
            }
            let base = Dictionary(grouping: pixels, by: { $0 }).max { $0.value.count < $1.value.count }?.key ?? [0, 0, 0, 0]
            return pixels.reduce(0) { sum, p in sum + Double(zip(p, base).map { abs($0 - $1) }.reduce(0, +)) }
        }
    }

    /// Aa 在最下面一行里的位置（从卡片左边量）：# @ 图片 之后的第四个。
    private var aaLeft: CGFloat { BarLook.pad + 3 * (BarLook.hit + BarLook.gap) }

    @Test func Aa_在下方展开一行_再点收起() throws {
        let rig = try Rig()
        let collapsed = rig.cardHeight(try rig.picture())
        #expect(collapsed > 60 && collapsed < 140, "卡片高度量得不对：\(collapsed)")
        #expect(!rig.bar.state.formatting)                       // 每次叫出都是收起的
        rig.bar.toggleFormatting()
        #expect(rig.bar.state.formatting)
        let open = try rig.picture()
        let expanded = rig.cardHeight(open)
        #expect(abs(expanded - collapsed - (4 + BarLook.hit)) < 1, "展开后卡片该往下长一行（4 + 26 点）：收起 \(collapsed) · 展开 \(expanded)")
        // 新的一行画在最下面一行的下面：原来卡片底部内边距那一截往下，现在有按钮（墨）
        let row = rig.ink(open, x: BarLook.pad, y: collapsed - BarLook.bottom + 4, width: 6 * (BarLook.hit + BarLook.gap), height: BarLook.hit)
        #expect(row > 50_000, "最下面一行下方没有画出排版按钮（墨 \(row)）")
        rig.bar.toggleFormatting()
        #expect(!rig.bar.state.formatting)
        #expect(abs(rig.cardHeight(try rig.picture()) - collapsed) < 0.5, "收起后卡片没回到原来的高度")
    }

    @Test func 展开收起时_最下面一行除了Aa亮起来_一个像素都不变() throws {
        let rig = try Rig()
        let before = try rig.picture()
        let collapsed = rig.cardHeight(before)
        #expect(collapsed > 60 && collapsed < 140, "卡片高度量得不对：\(collapsed)")
        let strip = rig.bottomRowStrip(before, collapsedHeight: collapsed)
        rig.bar.state.formatting = true
        let open = try rig.picture()
        let after = rig.bottomRowStrip(open, collapsedHeight: collapsed)
        // 下限按点算（2500 平方点 × 屏幕倍数的平方）：Retina 上正是原来的 1 万像素，GitHub 运行器那种 1 倍屏上是 2500，量错了照样红
        let scale = CGFloat(before.pixelsWide) / rig.view.bounds.width
        #expect(strip.count == after.count && CGFloat(strip.count) > 2_500 * scale * scale, "这一条量得不对：\(strip.count) / \(after.count) 像素（\(scale) 倍屏）")
        let changed = zip(strip, after).filter { $0 != $1 }.count
        #expect(changed == 0, "展开排版后，最下面一行有 \(changed) 个像素变了（按钮被挤动，或排版按钮插进了这一行）")
        let lit = rig.ink(open, x: aaLeft, y: collapsed - BarLook.bottom - BarLook.hit, width: BarLook.hit, height: BarLook.hit)
        let dark = rig.ink(before, x: aaLeft, y: collapsed - BarLook.bottom - BarLook.hit, width: BarLook.hit, height: BarLook.hit)
        #expect(lit != dark, "展开时 Aa 该亮起来，表示这一行是它展开的")
    }

    @Test func 选事时_排版行变灰不可用() throws {
        let rig = try Rig()
        let collapsed = rig.cardHeight(try rig.picture())
        rig.bar.state.formatting = true
        let usable = rig.ink(try rig.picture(), x: BarLook.pad, y: collapsed - BarLook.bottom + 4, width: 6 * (BarLook.hit + BarLook.gap), height: BarLook.hit)
        rig.bar.state.picking = true                                 // 选事时卡片里多出胶囊，排版行跟着往下挪：重新量
        let picking = try rig.picture()
        let shift = rig.cardHeight(picking) - collapsed - 4 - BarLook.hit
        let dimmed = rig.ink(picking, x: BarLook.pad, y: collapsed - BarLook.bottom + 4 + shift, width: 6 * (BarLook.hit + BarLook.gap), height: BarLook.hit)
        #expect(usable > 50_000)
        #expect(dimmed < usable * 0.8, "选事时排版行应变灰（不可用）：平时 \(usable) · 选事时 \(dimmed)")
    }

    /// 1.8.0：钉住不再在最上面多一行「已钉住」，输入条的高度在钉住前后一样；钉住只靠图钉亮起来、读屏说「已钉住」。
    @Test func 钉住前后_输入条一样高() throws {
        let rig = try Rig()
        let loose = rig.cardHeight(try rig.picture())
        #expect(loose > 60 && loose < 200)                     // 先确认量得对，免得变成两个零相等
        rig.bar.state.pinned = true
        let pinned = rig.cardHeight(try rig.picture())
        #expect(pinned == loose)
        rig.bar.state.pinned = false
        #expect(rig.cardHeight(try rig.picture()) == loose)
    }
}

/// 快捷键卡片里有什么（Shortcuts.swift）：每条说明的长度有上限，以后加新快捷键也跑不掉；说明里不再写一遍按键。
/// 中英两种直接从 Words 读，不改全局语言。
@MainActor @Suite struct KeysCardTests {
    private var cards: [(String, [KeySection])] {
        let keymap = Keymap(defaults: scratchDefaults())
        return [("浮窗", Shortcuts.panel(keymap)), ("输入条", Shortcuts.bar(keymap))]
    }

    @Test func 每条说明_中文不超过7个字_英文不超过3个词() {
        for (card, sections) in cards {
            for row in sections.flatMap(\.rows) {
                #expect(row.what.zh.count <= Words.zhLimit, "\(card)：「\(row.what.zh)」\(row.what.zh.count) 个字")
                #expect(row.what.en.split(separator: " ").count <= Words.enWords, "\(card)：「\(row.what.en)」")
                #expect(!row.what.zh.isEmpty && !row.what.en.isEmpty)
            }
        }
    }

    @Test func 说明里不再写一遍按键() {
        let glyphs = Set("⌘⌥⇧⌃↩↑↓←→⌫⇥⎋")
        for (card, sections) in cards {
            for row in sections.flatMap(\.rows) {
                #expect(Set(row.what.zh + row.what.en).isDisjoint(with: glyphs), "\(card)：「\(row.what.zh)」「\(row.what.en)」")
            }
        }
    }

    @Test func 浮窗卡片里有到开头和到末尾() {
        let keys = Shortcuts.panel(Keymap(defaults: scratchDefaults())).flatMap(\.rows).map(\.keys)
        #expect(keys.contains(["⌘↑", "⌘↓"]))
    }

    /// 卡片内容在这么宽里排出来多大（ViewThatFits 按给的宽度挑两栏还是一栏）。
    private func size(_ sections: [KeySection], width: CGFloat) -> CGSize {
        NSHostingController(rootView: KeysGrid(sections: sections)).sizeThatFits(in: CGSize(width: width, height: 5000))
    }

    @Test func 浮窗默认宽度下中文两栏放得下_高度差不多减半_窄了退成一栏() {
        Lang.shared.language = .zh
        let panel = Shortcuts.panel(Keymap(defaults: scratchDefaults()))
        let room = { (panelWidth: CGFloat) in panelWidth - 28 - 28 }          // 浮窗左右各留 14，卡片里左右各 14
        let one = size(panel, width: 100), two = size(panel, width: room(380))
        #expect(one.height > 400 && one.height < 700)                         // 量得到东西，不是空比较
        #expect(two.width <= room(380) && two.height < one.height * 0.6, "380 宽：\(two) · 一栏 \(one)")
        #expect(size(panel, width: room(300)).height == one.height)          // 拉到 300 宽：退成一栏
    }

    @Test func 英文放得下才两栏_输入条两种语言都是两栏() {
        defer { Lang.shared.language = .zh }                                  // 整个函数没有挂起点，别的测试插不进来
        for language in [Language.zh, .en] {
            Lang.shared.language = language
            let keymap = Keymap(defaults: scratchDefaults())
            let bar = Shortcuts.bar(keymap), panel = Shortcuts.panel(keymap)
            #expect(size(bar, width: 440 - 32).height < size(bar, width: 100).height * 0.6, "\(language) 输入条")
            #expect(size(panel, width: 440 - 56).height < size(panel, width: 100).height * 0.6, "\(language) 浮窗 440 宽")
        }
    }

    @Test func 两栏的读法_先左栏后右栏_按节念_浮窗是选和移动浮窗对条目任意App() {
        Lang.shared.language = .zh
        let panel = Shortcuts.panel(Keymap(defaults: scratchDefaults()))
        let (left, right) = KeysGrid.split(panel)
        #expect(left.map(\.title.zh) == ["选和移动", "浮窗"])
        #expect(right.map(\.title.zh) == ["对条目", "任意 App 里"])
        let order = panel.map(\.title.zh)
        for column in [left, right] {                                         // 每栏里节的先后和原来一样
            let indices = column.map { order.firstIndex(of: $0.title.zh)! }
            #expect(indices == indices.sorted())
        }
    }

    @Test func 分两栏_节不拆开不丢_两栏行数尽量接近() {
        for (_, sections) in cards {
            let (left, right) = KeysGrid.split(sections)
            #expect(left.count + right.count == sections.count)
            #expect(Set((left + right).map(\.title.zh)) == Set(sections.map(\.title.zh)))
            let size = { (s: [KeySection]) in s.reduce(0) { $0 + $1.rows.count + 1 } }
            #expect(abs(size(left) - size(right)) <= 3)
        }
    }
}

/// 快捷键卡片的悬停（1.9.0 实测 38j 查实）：Flodea 的窗口收不到「鼠标移动」事件，SwiftUI 的悬停只在跨过跟踪区边界时更新，
/// 输入条窗口里键盘按钮那儿没有自己的边界，真悬停时卡片弹不出来。所以键盘按钮自带只盖它的 AppKit 跟踪区。
/// 进程里发不出真悬停：这里找到那块跟踪区，直接调它的进出（系统真发事件时调的同一对函数），卡片在内存里画成位图量。
@MainActor @Suite struct KeysHoverTests {
    /// 窗口正中偏右那一列（卡片右半边、键帽那一侧），从上往下每一段「属于卡片」的像素在哪（单位：点，窗口坐标）。
    private func runs(_ rig: ToolbarTests.Rig, _ rep: NSBitmapImageRep) -> [ClosedRange<CGFloat>] {
        let scale = CGFloat(rep.pixelsWide) / rig.view.bounds.width
        let x = Int((CaptureBar.margin + 400) * scale)
        var out: [ClosedRange<CGFloat>] = [], start: Int?
        for y in 0...rep.pixelsHigh {
            let on = y < rep.pixelsHigh && (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.45
            if on, start == nil { start = y }
            if !on, let s = start { out.append(CGFloat(s) / scale...CGFloat(y) / scale); start = nil }
        }
        return out
    }

    private func areas(in view: NSView) -> [TrackingArea.Area] {
        (view as? TrackingArea.Area).map { [$0] } ?? view.subviews.flatMap(areas)
    }

    private func edge(_ type: NSEvent.EventType) -> NSEvent {
        NSEvent.enterExitEvent(with: type, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)!
    }

    @Test func 键盘按钮自带只盖它的跟踪区_一进卡片挂在输入条下面8点_一出就收() throws {
        let rig = try ToolbarTests.Rig()
        let closed = runs(rig, try rig.picture())
        let bar = try #require(closed.first)
        #expect(closed.count == 1)                          // 只有输入条
        let found = areas(in: rig.view)
        #expect(found.count == 1)
        let area = try #require(found.first)
        let frame = area.convert(area.bounds, to: rig.view)
        #expect(frame.width == 26 && frame.height == 26 && frame.minY > bar.lowerBound && frame.maxY < bar.upperBound, "跟踪区 \(frame)")      // 只盖键盘按钮，在输入条里
        area.updateTrackingAreas()
        let options = try #require(area.trackingAreas.first).options
        #expect(area.trackingAreas.count == 1 && options.contains(.mouseEnteredAndExited) && options.contains(.activeAlways))   // 本程序不在前台时也要报
        #expect(!options.contains(.inVisibleRect) && area.trackingAreas.first?.rect == area.bounds)        // 按矩形登记：在窗口里挪到按钮上也有事件
        area.mouseEntered(with: edge(.mouseEntered))
        let open = runs(rig, try rig.picture())
        #expect(open.count == 2)
        if open.count == 2 {
            #expect(abs(open[1].lowerBound - (bar.upperBound + BarLook.keysGap)) <= 1)      // 挂在输入条下面隔 8 点
            #expect(open[1].upperBound < rig.view.bounds.height - 10)
        }
        area.mouseExited(with: edge(.mouseExited))
        #expect(runs(rig, try rig.picture()).count == 1, "鼠标出了按钮，卡片该收")
    }

    @Test func 输入条很高时_卡片底边贴着窗口底边_不被切掉() throws {
        let rig = try ToolbarTests.Rig()
        rig.bar.state.height = 560                          // 长摘录 + 七八行字那么高
        let bar = try #require(runs(rig, try rig.picture()).first)
        rig.bar.keys.hover(true)
        let bottom = try #require(runs(rig, try rig.picture()).last).upperBound
        let floor = rig.view.bounds.height - 10             // 窗口底边留 10 点给阴影（坐标都是窗口的，从上往下量）
        #expect(bar.upperBound + BarLook.keysGap + 150 > floor)     // 确实放不下：照常挂会伸出窗口
        #expect(abs(bottom - floor) <= 1, "底边 \(bottom)")
        rig.bar.keys.hover(false)
    }
}
