// [INPUT]: FlodeaCore 的 CopyFormat.pasteSteps（拆成字和图）· 辅助功能（只读地看前台的焦点窗口和表单）· Model（选中的条目、钉住、回执）· FloatPanel（收起）· Keymap（hold / release：备好期间临时占用 ⌥↩）· EditorTextView（输入条里照旧换行）· Receipt / Ink / dragsWindow / t() · 辅助功能权限
// [OUTPUT]: PasteRunner：一段一段贴的执行器（剪贴板、前台、焦点窗口、发 ⌘V、等待、有没有被打断都能注入，单测用；1.7.3 起每段贴完核对窗口没换、没弹对话框，并等目标读走）· Handover：剪贴板里的一段，目标来读时才交出内容（读走 = 接住了）· PasteArm：备好的内容（按名字记、到贴时取最新的；10 分钟作废；提示的话；⌥↩ 占不上时照实说的话〔1.7.4〕；⌥↩ 按下时归谁）·
//           PasteToFront：浮窗的「贴到前台」，1.7.1 起分两步：浮窗里备好 → 到要贴的地方按 ⌥↩（只在备好期间是全局快捷键）· PasteHUD：备好提示和回执
// [POS]: FlodeaApp/Panel 的动作。⌘C 一次放进剪贴板，Claude 桌面版、网页聊天拿不到「文字 + 多张图」（11-19 实测），
//        这里由 Flodea 替你一段一段贴：文字、图、文字、图……贴完把剪贴板放回开始前的样子
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import Carbon.HIToolbox
import FlodeaCore
import SwiftUI

/// 一段一段贴：每段放进剪贴板 → 按一次 ⌘V → 等目标把它读走 → 下一段。
/// 每段之前核对前台应用没换、没人动键盘鼠标；每段贴完核对前台的焦点窗口还是开始时那个、上面没弹出对话框（1.7.3）。不对就停。
/// 不管贴完、停下还是出错，都把剪贴板放回开始前的样子；只有中途别人往剪贴板里放了东西（比如你按了 ⌘C）才不放回，免得盖掉你的。
@MainActor final class PasteRunner {
    struct Env {
        var board: NSPasteboard
        var frontPID: () -> pid_t?
        var look: () -> Look                    // 前台应用的焦点窗口此刻的样子（只读）
        var send: () -> Void                    // 向前台按一次 ⌘V
        var wait: (Double) async -> Void
        var interrupted: () -> Bool             // 开始以后有人动过键盘或鼠标按键（不算我们自己按的）
    }
    /// 前台应用的焦点窗口。读不到（这个应用不给辅助功能读窗口，或一时没回话）就是 unknown：
    /// 这一回不靠窗口判断，靠「这一段有没有被读走」——读不到窗口的应用照样能贴。
    enum Look: Equatable {
        case unknown
        case window(AnyHashable, covered: Bool)     // covered：窗口上挂着对话框（表单）
    }
    enum Stop: Equatable { case frontChanged, userInput, windowChanged, dialog, notTaken }
    enum Outcome: Equatable {
        case done(images: Int)                              // 每一段都被目标读走了；张数只数读走的
        case stopped(step: Int, of: Int, why: Stop)         // 停在第几段（从 1 数）：这一段和后面的都不算贴进去了
    }

    /// 11-19 实测（Claude 桌面版、Ghostex、文本编辑、Chrome）：读走之后文字再等 0.25 秒、图再等 0.5 秒，顺序都对、不漏
    static let textGap = 0.25, imageGap = 0.5
    /// 按了 ⌘V 之后最多等这么久让目标来读；过了还没读，就是它没接住（焦点不在能贴的地方、被什么挡住了）
    static let patience = 2.0

    let env: Env
    init(env: Env) { self.env = env }

    /// 返回结果，以及剪贴板放回了没有。
    func run(_ steps: [CopyFormat.PasteStep], target: pid_t, files: URL) async -> (outcome: Outcome, restored: Bool) {
        let original = snapshot()
        let start = env.look()
        var lastOwn = env.board.changeCount
        var outcome = Outcome.done(images: 0)
        var images = 0
        for (index, step) in steps.enumerated() {
            let stop = { (why: Stop) in outcome = .stopped(step: index + 1, of: steps.count, why: why) }
            if env.frontPID() != target { stop(.frontChanged); break }
            if env.interrupted() { stop(.userInput); break }
            if index == 0, let why = Self.trouble(from: start, to: start) { stop(why); break }     // 一开始就挂着对话框：一段都不贴
            guard let handover = Handover(step, files: files) else { continue }                 // 图读不出来就跳过，字里的 [图 N] 还在
            env.board.clearContents()
            env.board.writeObjects([handover.item])
            lastOwn = env.board.changeCount
            env.send()
            guard await taken(handover) else { stop(.notTaken); break }
            if handover.isImage { images += 1 }
            await env.wait(handover.isImage ? Self.imageGap : Self.textGap)
            if let why = Self.trouble(from: start, to: env.look()) { stop(why); break }            // 这一段贴进去以后弹了对话框、换了窗口
        }
        if case .done = outcome { outcome = .done(images: images) }
        await env.wait(0.15)
        let untouched = env.board.changeCount == lastOwn
        if untouched { put(original) }
        return (outcome, untouched)
    }

    /// 窗口不对的两种：挂着对话框 · 不是开始时那个窗口。哪一头读不到都不算不对（交给「有没有被读走」）。
    static func trouble(from start: Look, to now: Look) -> Stop? {
        guard case .window(let was, _) = start, case .window(let id, let covered) = now else { return nil }
        if covered { return .dialog }
        return id == was ? nil : .windowChanged
    }

    private func taken(_ handover: Handover) async -> Bool {
        var waited = 0.0
        while !handover.taken && waited < Self.patience { await env.wait(0.02); waited += 0.02 }
        return handover.taken
    }

    private func snapshot() -> [[(NSPasteboard.PasteboardType, Data)]] {
        (env.board.pasteboardItems ?? []).map { item in item.types.compactMap { type in item.data(forType: type).map { (type, $0) } } }
    }

    private func put(_ items: [[(NSPasteboard.PasteboardType, Data)]]) {
        env.board.clearContents()
        env.board.writeObjects(items.map { pairs in
            let item = NSPasteboardItem(); pairs.forEach { item.setData($0.1, forType: $0.0) }; return item
        })
    }
}

/// 剪贴板里的一段，内容由我们在目标来读时才交出去（1.7.3）。
/// 「被读走了」是这一段被接住的唯一证据：⌘V 被对话框吃掉、焦点不在能贴的地方、目标不收这种内容（纯文字的地方贴图），都不会来读。
/// 一张图：同一项里有 PNG 数据和一个带编号文件名的临时副本的文件地址——
/// 只认图像数据的（Ghostex、文本编辑）和只认文件的（网页拿到的文件名就是「图 1.png」）都接得住。
final class Handover: NSObject, NSPasteboardItemDataProvider {
    let item = NSPasteboardItem()
    let isImage: Bool
    private(set) var taken = false
    private let payload: [NSPasteboard.PasteboardType: Data]

    init?(_ step: CopyFormat.PasteStep, files dir: URL) {
        switch step {
        case .text(let text):
            isImage = false
            payload = [.string: Data(text.utf8)]
        case .image(let path, let name):
            let source = URL(fileURLWithPath: path)
            guard let data = try? Data(contentsOf: source) else { return nil }
            let png: Data? = source.pathExtension.lowercased() == "png" ? data
                : NSImage(data: data).flatMap { $0.tiffRepresentation }.flatMap { NSBitmapImageRep(data: $0) }.flatMap { $0.representation(using: .png, properties: [:]) }
            let copy = dir.appendingPathComponent(name)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: copy)
            try? data.write(to: copy)
            isImage = true
            payload = [.fileURL: Data(copy.absoluteString.utf8)].merging(png.map { [.png: $0] } ?? [:]) { a, _ in a }
        }
        super.init()
        item.setDataProvider(self, forTypes: Array(payload.keys))
    }

    func pasteboard(_ pasteboard: NSPasteboard?, item: NSPasteboardItem, provideDataForType type: NSPasteboard.PasteboardType) {
        taken = true
        if let data = payload[type] { item.setData(data, forType: type) }
    }
}

/// 「备好」的内容（1.7.1）：记的是条目的名字，不是当时的内容——到真贴的时候按名字取最新的那份：
/// 改过的贴改过的，勾掉的照贴，换了事的照样找得到，进了废纸篓的跳过。
struct PasteArm: Equatable {
    let ids: [String]
    let until: Date

    /// 备好多久没用就自动作废，⌥↩ 还给各个应用原来的用途（很多应用里它是换行）。
    static let lifetime: TimeInterval = 10 * 60

    init(_ notes: [Note], now: Date = Date()) {
        ids = notes.map(\.id)
        until = now.addingTimeInterval(Self.lifetime)
    }

    func expired(at now: Date) -> Bool { now >= until }

    /// 按备好时的先后，取现在还在的那几条。
    func resolve(in notes: [Note]) -> [Note] {
        let byID = Dictionary(notes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return ids.compactMap { byID[$0] }
    }

    /// 提示上那一句。
    static func label(_ count: Int) -> String {
        t("已备好 \(FlodeaApp.count(count, "条", "note", "notes")) · 到要贴的地方按 ⌥↩", "\(FlodeaApp.count(count, "条", "note", "notes")) ready · press ⌥↩ where you want it")
    }

    /// ⌥↩ 占不上时说的话（1.7.4：只说查得到的原因；别的程序占着 ⌥↩ 时照样占得上，按下时两边都会响应，查不到）。
    static func refusal(_ why: HotKeyRefusal) -> String {
        switch why {
        case .ownDuplicate: t("⌥↩ 已经是 Flodea 的另一个快捷键，备不好：先在设置里把那个换掉", "⌥↩ is already one of Flodea's shortcuts, so it can't be used here. Change that shortcut in Settings first.")
        case .system: t("⌥↩ 是系统设置里开着的快捷键，备不好", "⌥↩ is a macOS shortcut that's on in System Settings, so Flodea can't use it.")
        case .error(let status): t("⌥↩ 没注册上（系统返回 \(status)），备不好", "Couldn't set up ⌥↩ (error \(status)), so it isn't ready.")
        }
    }

    /// 备好期间按下 ⌥↩ 时，键盘在谁那里：Flodea 自己的输入条（照旧换行）、自己的浮窗（换备选中的这几条），还是别的应用（真贴）。
    enum Route: Equatable { case newlineInBar, rearm, paste }
    static func route(barHasKeyboard: Bool, panelHasKeyboard: Bool) -> Route {
        barHasKeyboard ? .newlineInBar : panelHasKeyboard ? .rearm : .paste
    }
}

/// 浮窗的「贴到前台」（1.7.1 改成两步）：在浮窗里「备好」→ 你自己到要贴的地方把光标放好 → 按 ⌥↩ 才一段一段贴进去。
/// ⌥↩ 只在备好期间是全局快捷键；贴完、取消、作废都立刻还回去。
final class PasteToFront {
    private let model: Model
    private let panel: FloatPanel
    private let keymap: Keymap
    private let ownKeyboard: () -> (bar: EditorTextView?, panel: Bool)     // 键盘此刻在 Flodea 自己哪个窗口里
    private var armed: PasteArm?
    private var expiry: DispatchWorkItem?
    private var running = false
    private let hud = PasteHUD()
    private static let hotKeyID: UInt32 = 9
    static let shortcut = Shortcut(key: kVK_Return, modifiers: optionKey)
    /// 我们自己发的按键带着这个记号，监听用户输入时认得出、不当成「你动了键盘」。
    private static let marker: Int64 = 0x464C4F44             // "FLOD"

    init(model: Model, panel: FloatPanel, keymap: Keymap, ownKeyboard: @escaping () -> (bar: EditorTextView?, panel: Bool)) {
        self.model = model
        self.panel = panel
        self.keymap = keymap
        self.ownKeyboard = ownKeyboard
        hud.onCancel = { [weak self] in self?.disarm(t("已取消，⌥↩ 回到原来的用途", "Cancelled. ⌥↩ works as usual again."), tone: .undone) }
    }

    var isArmed: Bool { armed != nil }

    /// 备好：浮窗里的「贴到前台」（右键菜单、「…」、多选操作条、浮窗里的 ⌥↩）都走这里。再备另一批就换成新的。
    func arm(_ notes: [Note]) {
        guard !running else { return }
        guard !CopyFormat.pasteSteps(notes, resolve: { self.model.imageURL($1, of: $0).path }).isEmpty else {
            model.flash(t("没有可贴的内容：先选中要贴的条目", "Nothing to paste. Select the notes first."), tone: .failed); return
        }
        guard AXIsProcessTrusted() else {
            model.flash(t("要先在系统设置里给 Flodea 辅助功能权限，才能替你按粘贴", "Flodea needs Accessibility permission in System Settings to paste for you."), tone: .failed); return
        }
        if armed == nil {
            if let refusal = keymap.hold(Self.hotKeyID, Self.shortcut, { [weak self] in self?.pressed() }) {
                Log.write("贴到前台：⌥↩ 占不上（\(refusal)）")
                model.flash(PasteArm.refusal(refusal), tone: .failed)
                return
            }
        }
        armed = PasteArm(notes)
        restartExpiry()
        Log.write("贴到前台：备好 \(notes.count) 条，⌥↩ 已注册")
        hud.showArmed(PasteArm.label(notes.count))
        if model.pinned { model.flash(PasteArm.label(notes.count), tone: .ready) } else { panel.hide() }     // 没钉住就收起，让你去放光标
    }

    /// 取消 / 作废：还回 ⌥↩，提示说一句就收起。
    func disarm(_ message: String?, tone: Receipt.Tone = .undone) {
        guard armed != nil else { return }
        armed = nil
        expiry?.cancel(); expiry = nil
        keymap.release(Self.hotKeyID)
        Log.write("贴到前台：⌥↩ 已还回去（\(message ?? "贴了")）")
        if let message { hud.show(message, tone: tone, hideAfter: 2.2) }
    }

    private func restartExpiry() {
        expiry?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.disarm(t("备好的内容 10 分钟没用，已作废，⌥↩ 回到原来的用途", "Not used for 10 minutes, so it's no longer ready. ⌥↩ works as usual again."))
        }
        expiry = work
        DispatchQueue.main.asyncAfter(deadline: .now() + PasteArm.lifetime, execute: work)
    }

    /// 备好期间按下 ⌥↩。
    private func pressed() {
        guard let arm = armed, !running else { return }
        if arm.expired(at: Date()) {                            // 睡眠醒来时定时器可能还没走到：按下时再看一眼
            disarm(t("备好的内容 10 分钟没用，已作废，⌥↩ 回到原来的用途", "Not used for 10 minutes, so it's no longer ready. ⌥↩ works as usual again."))
            return
        }
        let own = ownKeyboard()
        switch PasteArm.route(barHasKeyboard: own.bar != nil, panelHasKeyboard: own.panel) {
        case .newlineInBar: own.bar?.insertNewlineIgnoringFieldEditor(nil)       // 在自己的输入条里：照旧是换行
        case .rearm: model.pasteToFront()                                        // 在浮窗里：换备选中的这几条
        case .paste: paste(arm)
        }
    }

    private func paste(_ arm: PasteArm) {
        model.reload()
        let notes = arm.resolve(in: model.notes)
        guard !notes.isEmpty else { disarm(t("备好的条目都不在了（进了废纸篓）", "The notes you got ready are gone (moved to the Trash)."), tone: .failed); return }
        guard let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != getpid() else {
            hud.show(t("前台是 Flodea 自己：到要贴的应用里再按 ⌥↩", "Flodea is in front. Press ⌥↩ in the app you want."), tone: .failed, hideAfter: 2.2)
            return
        }
        let steps = CopyFormat.pasteSteps(notes) { self.model.imageURL($1, of: $0).path }
        disarm(nil)                                             // 一次性：先把 ⌥↩ 还回去，贴的过程中你再按就是那个应用自己的 ⌥↩
        running = true
        let name = front.localizedName ?? t("前台应用", "the app")
        hud.show(t("正在贴到 \(name)…", "Pasting into \(name)…"), tone: .busy)

        let flag = Flag()
        var monitor: Any?
        let files = FileManager.default.temporaryDirectory.appendingPathComponent("flodea-paste-\(UUID().uuidString)")
        Task { @MainActor in
            // 等你松开 ⌥：还按着的话，我们发的 ⌘V 会被当成 ⌥⌘V
            for _ in 0..<40 where CGEventSource.flagsState(.combinedSessionState).contains(.maskAlternate) {
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
            monitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]) { event in
                if event.cgEvent?.getIntegerValueField(.eventSourceUserData) != Self.marker { flag.raised = true }
            }
            let runner = PasteRunner(env: .init(
                board: .general,
                frontPID: { NSWorkspace.shared.frontmostApplication?.processIdentifier },
                look: { Self.look(front.processIdentifier) },
                send: { Self.pressPaste() },
                wait: { seconds in try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) },
                interrupted: { flag.raised }))
            let (outcome, restored) = await runner.run(steps, target: front.processIdentifier, files: files)
            if let monitor { NSEvent.removeMonitor(monitor) }
            let (message, failed) = Self.receipt(outcome, restored: restored, app: name)
            Log.write("贴到前台：\(name) · \(steps.count) 段 · \(outcome) · 剪贴板\(restored ? "已放回" : "没放回（中途有别的内容放进来）")")
            hud.show(message, tone: failed ? .failed : .done, hideAfter: 2.6)
            running = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 120) { try? FileManager.default.removeItem(at: files) }     // 有的应用晚一点才读图
        }
    }

    static func receipt(_ outcome: PasteRunner.Outcome, restored: Bool, app: String) -> (String, Bool) {
        var message: String
        var failed = false
        switch outcome {
        case .done(let images):
            message = images > 0 ? t("已贴到 \(app) · \(count(images, "张图", "image", "images"))", "Pasted into \(app) · \(count(images, "张图", "image", "images"))")
                                 : t("已贴到 \(app)", "Pasted into \(app)")
        case .stopped(let step, let total, let why):
            failed = true
            message = t("贴到第 \(step) 段（共 \(total) 段）时停了：\(reason(why))", "Stopped at part \(step) of \(total): \(reason(why))")
        }
        if !restored { message += t(" · 剪贴板里是你刚放进去的内容，没有动它", " · Your clipboard has what you just copied; it wasn't changed back") }
        return (message, failed)
    }

    private static func reason(_ why: PasteRunner.Stop) -> String {
        switch why {
        case .frontChanged: t("前台换成了别的应用", "you switched to another app")
        case .userInput: t("你动了键盘或鼠标", "you used the keyboard or mouse")
        case .dialog: t("前台弹出了对话框", "a dialog came up")
        case .windowChanged: t("前台换了窗口", "the window changed")
        case .notTaken: t("它没有接住这一段", "the app didn't take it")
        }
    }

    /// 前台应用的焦点窗口，只读地看一眼：是哪个窗口、上面挂没挂对话框（表单）。
    /// 文本编辑的「转换成 RTFD」这类表单弹出来时，焦点窗口读出来就是表单本身（1.7.3 实测），两种都认。
    /// 一次最多等 0.3 秒：目标正忙着处理刚贴的图时宁可当「读不到」，也不卡住。
    static func look(_ pid: pid_t) -> PasteRunner.Look {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.3)
        func read(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
            var value: CFTypeRef?
            return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
        }
        guard let value = read(app, kAXFocusedWindowAttribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return .unknown }
        let window = value as! AXUIElement
        let isSheet = { (element: AXUIElement) in read(element, kAXRoleAttribute) as? String == kAXSheetRole }
        let children = read(window, kAXChildrenAttribute) as? [AXUIElement] ?? []
        return .window(AnyHashable(window), covered: isSheet(window) || children.contains(where: isSheet))
    }

    /// 向前台按一次 ⌘V。按键带着记号，监听用户输入时跳过。
    static func pressPaste() {
        for (code, down) in [(CGKeyCode(55), true), (9, true), (9, false), (55, false)] {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down) else { continue }
            if code == 9 || down { event.flags = .maskCommand }
            event.setIntegerValueField(.eventSourceUserData, value: marker)
            event.post(tap: .cghidEventTap)
        }
    }
}

/// 「有人动过键盘鼠标」：监听回调里置上，执行器每段之前看一眼。
private final class Flag: @unchecked Sendable { var raised = false }

/// 贴到前台的提示（1.7.1）：一个小胶囊，放在鼠标所在屏幕的下方正中（Dock 上面一点），不挡要操作的地方，能拖开。
/// 备好期间常驻：「已备好 3 条 · 到要贴的地方按 ⌥↩」+ 取消的叉；贴的时候和贴完换成回执，过一会儿自己收起。
/// 不拿键盘、不抢前台；只有备好时接鼠标（点叉、拖动），回执不接。
final class PasteHUD {
    var onCancel: () -> Void = {}
    private var window: NSPanel?
    private var turn = 0
    private var placed: NSPoint?                        // 拖过就记住，这次运行里后面的提示都出在那儿

    func showArmed(_ message: String) { present(PasteTip(message: message, armed: true, tone: .ready, cancel: { [weak self] in self?.onCancel() }), interactive: true, hideAfter: nil) }

    func show(_ message: String, tone: Receipt.Tone, hideAfter: Double? = nil) {
        present(PasteTip(message: message, armed: false, tone: tone, cancel: {}), interactive: false, hideAfter: hideAfter)
    }

    private func present(_ tip: PasteTip, interactive: Bool, hideAfter: Double?) {
        let host = FirstClickView(rootView: tip)
        let size = host.fittingSize
        let panel = window ?? {
            let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false
            p.level = .statusBar
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            return p
        }()
        if let old = window, old.isVisible { placed = NSPoint(x: old.frame.midX, y: old.frame.minY) }     // 拖开过就留在那儿
        window = panel
        panel.ignoresMouseEvents = !interactive
        panel.contentView = host
        let mouse = NSEvent.mouseLocation
        let screen = (NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main)?.visibleFrame ?? .zero
        let anchor = placed ?? NSPoint(x: screen.midX, y: screen.minY + 28)
        panel.setFrame(NSRect(x: anchor.x - size.width / 2, y: anchor.y, width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless()
        turn += 1
        let mine = turn
        if let hideAfter { DispatchQueue.main.asyncAfter(deadline: .now() + hideAfter) { if self.turn == mine { panel.orderOut(nil) } } }
    }
}

/// 提示的样子：和回执同一种胶囊（材质底、细阴影），备好时多一个键帽和一个叉。
private struct PasteTip: View {
    let message: String
    let armed: Bool
    let tone: Receipt.Tone
    let cancel: () -> Void

    var body: some View {
        SwiftUI.Group {
            if armed {
                HStack(spacing: 8) {
                    Image(systemName: "doc.on.clipboard").foregroundStyle(.secondary)
                    Text(message).lineLimit(1)
                    Button(action: cancel) {
                        Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                            .frame(width: 18, height: 18).background(Ink.veil, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help(t("取消，⌥↩ 回到原来的用途", "Cancel. ⌥↩ goes back to what it normally does."))
                    .accessibilityLabel(t("取消贴到前台", "Cancel paste"))
                }
                .font(.system(size: 11.5, weight: .medium))
                .padding(.leading, 12).padding(.trailing, 6).padding(.vertical, 6)
                .background(.regularMaterial, in: Capsule())
                .shadow(color: .black.opacity(0.2), radius: 8, y: 3)
                .dragsWindow(Capsule())
            } else {
                Receipt(message: message, tone: tone)
            }
        }
        .padding(12)
        .fixedSize()
    }
}
