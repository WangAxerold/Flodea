// [INPUT]: Model / KeyPanel / PanelView
// [OUTPUT]: FloatPanel：浮窗的窗口行为。叫出、收起、钉住、点别处收起（钉住时不收，但分组、筛选的卡片收起；预览窗口不跟着点击）、卡片开着时的按键（方向键在卡片里走、↩ 空格选、Esc 先收卡片）、键盘操作（⌘↑ ⌘↓ 到开头 / 到末尾、Home End 只滚 · ⌘E 归档 / 放回 · ⌘Z 撤回刚才的勾掉或归档 · ⌥↩ 贴到前台 · 列表有焦点时第一响应者是 KeySink，带 Shift 的键先过输入法再回到 handle）
// [POS]: FlodeaApp 的「看和用」的窗口壳；内容在 PanelView，状态在 Model
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import SwiftUI

final class FloatPanel {
    private let model: Model
    let panel = KeyPanel(size: NSSize(width: 380, height: 660))      // 不设 private：单测要往里送按键
    let sink = KeySink()                                            // 列表有焦点时接键（见 KeySink）
    private var clicks: Any?
    private static let frameName = "FlodeaPanel"

    /// remembersFrame = false 用于预览和实测：位置不读也不写进偏好。
    init(model: Model, remembersFrame: Bool = true) {
        self.model = model
        panel.contentView = FirstClickView(rootView: PanelView(model: model))
        panel.minSize = NSSize(width: 300, height: 320)
        panel.onKey = { [weak self] in self?.handle($0) ?? false }
        panel.sink = sink
        sink.onKey = { [weak self] in self?.handle($0) ?? false }
        model.onHide = { [weak self] in self?.hide() }
        guard remembersFrame else { placeAtRightEdge(); return }
        if !panel.setFrameUsingName(Self.frameName) { placeAtRightEdge() }
        panel.setFrameAutosaveName(Self.frameName)
    }

    func toggle() {
        panel.isVisible ? hide() : show(takeKeyboard: true)
    }

    /// takeKeyboard = false 用于开机时恢复钉住的浮窗：只显示，不打断正在打的字。
    func show(takeKeyboard: Bool) {
        model.reload()
        if takeKeyboard {
            panel.makeKeyAndOrderFront(nil)
            panel.focusList()                       // 焦点在列表上，空格是勾掉而不是往搜索框里打字
        } else {
            panel.orderFrontRegardless()
        }
        guard clicks == nil, !MainActor.assumeIsolated({ KeyPanel.inert }) else { return }       // 预览窗口是给人看的一张图：不跟着别处的点击收起卡片
        clicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self else { return }
            self.model.popover = nil                    // 点了别的 App：悬浮卡片先收起（钉住时浮窗留着）
            if !self.model.pinned { self.hide() }
        }
    }

    var frame: NSRect { panel.frame }

    /// 输入条收起后，浮窗还开着就把键盘拿回来，方向键和空格接着能用。
    func takeKeyboardBack() {
        if panel.isVisible { panel.makeKey() }
    }

    func hide() {
        if let clicks { NSEvent.removeMonitor(clicks) }
        clicks = nil
        panel.orderOut(nil)
        model.naming = nil
        model.popover = nil
    }

    private func placeAtRightEdge() {
        let mouse = NSEvent.mouseLocation
        let bounds = (NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main)?.visibleFrame ?? .zero
        let height = min(panel.frame.height, bounds.height - 40)
        panel.setFrame(NSRect(x: bounds.maxX - panel.frame.width - 16, y: bounds.midY - height / 2,
                              width: panel.frame.width, height: height), display: false)
    }

    // MARK: - 键盘
    // 空格 勾掉 · ↩ 修改 · ⌥↩ 贴到前台 · ↑↓ 移动 · ⇧↑↓ 连选 · → 展开 · ← 收起 · ⌘A 全选
    // ⌘↑ ⌘↓ 到开头 / 到末尾（选中跟过去，⇧ 连选）· Home End 只滚
    // ⌘C 复制 · ⌥⌘C 复制成编号列表 · ⌘E 归档 / 放回 · ⌘Z 撤回刚才的勾掉或归档 · ⌘⌫ 移到废纸篓 · ⌘F 搜索 · Esc 逐层退出
    // 分组或筛选的卡片开着时：↑↓ ←→ 在卡片里走 · ↩ 或空格选 · Esc 先收卡片（popoverKey）

    private func handle(_ event: NSEvent) -> Bool {
        let code = event.keyCode
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if panel.isTyping {                          // 正在某个输入框里打字：只接管 Esc，退出这一层
            guard code == Key.escape else { return false }
            if model.naming != nil { model.naming = nil } else { model.filter.text = "" }
            panel.focusList()
            return true
        }
        if model.popover != nil, flags.isEmpty, popoverKey(code) { return true }
        switch (code, flags) {
        case (Key.c, .command): model.copy(asList: false)
        case (Key.c, [.command, .option]): model.copy(asList: true)     // 不用 ⇧⌘C：实测它被别的程序全局占用，送不到这里
        case (Key.a, .command): model.selectAll()
        case (Key.e, .command): model.archive()
        case (Key.z, .command): return model.undo()
        case (Key.delete, .command): model.trash()
        case (Key.f, .command): model.searchTick += 1
        case (Key.space, []): model.toggleDone()
        case (Key.down, []): model.step(1)
        case (Key.up, []): model.step(-1)
        case (Key.down, .shift): model.step(1, extend: true)
        case (Key.up, .shift): model.step(-1, extend: true)
        case (Key.down, .command): model.jump(.bottom, select: true)          // ⌘↓ 到末尾、⌘↑ 到开头：选中跟过去，接着按空格 ⌘E 处理的是落下的那条
        case (Key.up, .command): model.jump(.top, select: true)
        case (Key.down, [.command, .shift]): model.jump(.bottom, select: true, extend: true)
        case (Key.up, [.command, .shift]): model.jump(.top, select: true, extend: true)
        case (Key.end, []): model.jump(.bottom)                                 // Home / End（含 fn← fn→）：照 Mac 的列表习惯只滚、选中不动
        case (Key.home, []): model.jump(.top)
        case (Key.right, []): model.unfold(nil, true)
        case (Key.left, []): model.unfold(nil, false)
        case (_, []) where Key.enter.contains(code): model.editSelected()
        case (_, .option) where Key.enter.contains(code): model.pasteToFront()      // ⌥↩ 贴到前台（1.7.0）
        case (Key.escape, []): hide()
        default: return false
        }
        return true
    }

    /// 分组或筛选的卡片开着时：方向键在卡片里的项之间走（不动列表的选中），↩ 或空格选它，Esc 只收卡片。别的键照旧给列表。
    private func popoverKey(_ code: UInt16) -> Bool {
        switch code {
        case Key.down, Key.right: model.moveCursor(1)
        case Key.up, Key.left: model.moveCursor(-1)
        case Key.space: model.pickCursor()
        case _ where Key.enter.contains(code): model.pickCursor()
        case Key.escape: model.popover = nil
        default: return false
        }
        return true
    }
}
