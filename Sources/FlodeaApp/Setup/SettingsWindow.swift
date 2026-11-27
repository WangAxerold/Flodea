// [INPUT]: Setup（状态与动作）· SettingsPage / SettingsBody（顶上分页）· Lang / t() · GlassWindow（fit：屏幕给多大）/ Placement · Receipt / IconButton / Ink · dragsWindow / glass / outerShadow
// [OUTPUT]: SettingsWindow：设置窗口（页头「设置」+ 关闭 · 分页那一排和选中的那一页 · 回执单独占最下面一条）；打开时整个摆进鼠标所在屏幕的可见范围，内容放不下就在窗口里滚；整张卡片除了按钮和开关都能抓着挪
//           · SettingsView：窗口里的内容（room = 这块屏幕最多给多大，按它收住高度）
// [POS]: FlodeaApp/Setup 的设置窗口；从菜单栏菜单「设置…」打开。和输入条、浮窗同一种玻璃底，颜色只用 Ink
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import FlodeaCore
import SwiftUI

final class SettingsWindow {
    private let window: GlassWindow
    private let setup: Setup
    private let host: FirstClickView<SettingsView>

    /// page：打开时停在哪一页（预览用），不给 = 第一页。
    init(setup: Setup, page: String? = nil) {
        let window = GlassWindow(size: NSSize(width: 520, height: 600))
        self.window = window
        self.setup = setup
        let close: () -> Void = { [weak window] in window?.close() }
        let room = NSScreen.screens.map(\.visibleFrame.size).max { $0.height < $1.height } ?? NSSize(width: 1440, height: 900)
        host = FirstClickView(rootView: SettingsView(setup: setup, room: room, page: page, close: close))
        window.contentView = host
        window.fit = { [host, setup] size in host.rootView = SettingsView(setup: setup, room: size, page: page, close: close) }
        window.onKey = { [weak self] event in self?.key(event) ?? false }
        // 窗口不在前面了就别再录：按键已经去了别处
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak setup] _ in
            setup?.stopRecording()
        }
    }

    var isVisible: Bool { window.isVisible }

    /// visible：摆进这块可见范围（预览模拟别的屏幕用），不给 = 鼠标所在的屏幕。
    func show(preview: Bool = false, in visible: NSRect? = nil) {
        setup.refresh()
        window.present(preview: preview, in: visible)
    }

    /// 只按这块屏幕收住大小、摆好位置，不摆到屏幕上（单测）。
    func place(in visible: NSRect) { window.place(in: visible) }
    var frame: NSRect { window.frame }
    var content: NSView { host }

    private func key(_ event: NSEvent) -> Bool {
        if setup.take(event) { return true }
        if event.keyCode == Key.escape { window.close(); return true }
        if event.keyCode == 13, event.modifierFlags.contains(.command) { window.close(); return true }   // ⌘W
        return false
    }
}

struct SettingsView: View {
    @ObservedObject var setup: Setup
    let room: CGSize
    let close: () -> Void
    @State private var page: String

    init(setup: Setup, room: CGSize, page: String?, close: @escaping () -> Void) {
        self.setup = setup
        self.room = room
        self.close = close
        _page = State(initialValue: page ?? SettingsPage.all(updates: setup.updates != nil).first?.id ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(t("设置", "Settings")).font(.system(size: 15, weight: .semibold))
                Spacer()
                IconButton(symbol: "xmark", name: t("关闭", "Close"), help: t("关闭（Esc）", "Close (Esc)"), action: close)
            }
            .padding(.bottom, 12)
            SettingsBody(setup: setup, pages: SettingsPage.all(updates: setup.updates != nil), page: $page)
            // 回执单独占最下面一条，不盖住任何一行
            ZStack {
                if let receipt = setup.receipt { Receipt(message: receipt.message, failed: receipt.failed) }
            }
            .frame(maxWidth: .infinity, minHeight: 34)
            .padding(.top, 8)
        }
        .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 10)
        .frame(width: SettingsPage.cardWidth)
        .glass(radius: 22)
        .dragsWindow(RoundedRectangle(cornerRadius: 22))  // 页头的空处、四周留白都能抓着挪；按钮、开关、分段照常
        .outerShadow(radius: 22)
        .padding(26)                                    // 给自己画的阴影留地方
        .frame(maxHeight: room.height)                  // 不比屏幕的可见范围高：多出来的在中间那块里滚
        .fixedSize()
        .tint(Ink.tint)
        .animation(.easeOut(duration: 0.15), value: setup.receipt?.message)
        .onChange(of: page) { setup.stopRecording() }   // 换页时还在录快捷键就停下，免得录到看不见的那一行
    }
}
