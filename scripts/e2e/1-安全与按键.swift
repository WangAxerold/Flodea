// [INPUT]: 已安装并正在运行的开发版 Flodea Dev（com.axe.flodea.dev，须用 FLODEA_DATA 指向一个临时数据目录启动）· 本终端的辅助功能权限
// [OUTPUT]: 端到端实测：从系统层面真按快捷键、真打字、真拖鼠标，核对落盘文件、剪贴板、窗口和开发版日志里「贴到前台」的行；逐项打印 通过 / 失败。
//           第九节：图插在光标处、退格删整张、⌘Z 拿回 · 真搜狗在胶囊前后和两张图之间上屏 · 浮窗 ⌘C 的 [Image #N](完整路径) + HTML · 两步的贴到前台（浮窗 ⌥↩ 备好 → 文本编辑新文档 ⌥↩ 贴，备好期间自己的输入条里 ⌥↩ 换行、搜狗照旧中文，贴完 ⌥↩ 还给文本编辑）；第十节：输入条和浮窗真鼠标拖空处挪、拖输入框 / 卡片不挪；
//           第十二节：贴到前台时目标弹出对话框（自己建的 .rtf 文稿贴进图就弹「转换成 RTFD」）→ 停在第 2 段、回执如实、剪贴板不变（1.7.3）
//           搜狗探针：开始时和每节之后在输入条里打 nihao␣，读输入框看上屏的是不是「你好」，不记下（E2E_PROBE=0 关掉）
//           E2E_ONLY=dialog 只跑第十二节；E2E_DIALOG_PROOF=1 把第十二节的目标换成不会弹对话框的 .rtfd（用来证明这一项会红）
//           E2E_ONLY=topic 只跑 30e（先切到搜狗再按 Tab 选事，1.9.0）（修之前在关掉修法的开发版上证明过会红）
//           E2E_ONLY=popover 只跑第七节（两张卡片 + 1.8.0 的已用、撤回、归档、设置、固定入口、钉住，在 4-卡片与1.8.0.swift）
//           E2E_ONLY=jump 只跑第七节之三（到开头 / 到末尾 · 两张快捷键卡片，在 4之二-跳转与快捷键卡片.swift）
// [POS]: scripts/e2e/ 的第 1 片（入口、安全阀、发按键和点击；e2e.sh 按文件名顺序把 1–5 拼成一份再跑）。发版前的真实回归，测的是装好的开发版本身（快捷键按开发版的默认 ⌃⇧⌘I / ⌃⇧⌘0）；正式版不受影响；由 scripts/e2e.sh 准备数据并调用，不要对着真实数据目录跑
//        安全门：开始前键盘鼠标真实空闲满 60 秒、每节开始前满 20 秒（E2E_IDLE_START / E2E_IDLE_SECTION 可改）；每个按键和点击之前核对
//        前台没换、从上一个自己发的事件之后没人动过键盘鼠标；每次点击前核对那一点上最上面的窗口是开发版或测试用的那个 App；不对就中止
//        只关自己开的文稿（按窗口认，不按标题、不退出文本编辑），别的文稿一概不动
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import Carbon
import CoreGraphics
import Foundation
import IOKit

guard CommandLine.arguments.count == 4 else { print("用法: e2e.swift <临时数据目录> <样例.rtf> <样例.html>"); exit(2) }
let root = URL(fileURLWithPath: CommandLine.arguments[1])

/// 测的是开发版（com.axe.flodea.dev），绝不碰正式版。它的全局快捷键默认是 ⌃⌃⇧⌘I / ⌃⌃⇧⌘0，和正式版错开。
let appID = "com.axe.flodea.dev"
func appPID() -> pid_t { NSRunningApplication.runningApplications(withBundleIdentifier: appID).first?.processIdentifier ?? -1 }
func isOurs(_ window: [String: Any]) -> Bool { (window[kCGWindowOwnerPID as String] as? Int).map { pid_t($0) == appPID() } ?? false }
/// 叫出输入条 / 浮窗：窗口出来后看一眼有没有被别的程序的窗口盖着，盖着就挪开（keepClear，在 2-观察与共用）；收起时什么都不做。
func pressCapture() { press(K.i, cmd: true, shift: true, ctrl: true); afterShow({ barShown }, { Int($0.width) == barWidth }, "输入条") }
func pressPanel() {
    let wasShown = panelShown
    press(K.zero, cmd: true, shift: true, ctrl: true)
    if !wasShown { afterShow({ panelShown }, isPanel, "浮窗") }
}
let sample = URL(fileURLWithPath: CommandLine.arguments[2])
let page = URL(fileURLWithPath: CommandLine.arguments[3])
guard AXIsProcessTrusted() else { print("本终端没有辅助功能权限，无法发按键"); exit(2) }

// MARK: - 发按键

enum K {
    static let a: CGKeyCode = 0, c: CGKeyCode = 8, f: CGKeyCode = 3, i: CGKeyCode = 34, zero: CGKeyCode = 29
    static let ret: CGKeyCode = 36, tab: CGKeyCode = 48, space: CGKeyCode = 49, delete: CGKeyCode = 51
    static let esc: CGKeyCode = 53, right: CGKeyCode = 124, down: CGKeyCode = 125, up: CGKeyCode = 126
    static let shift: CGKeyCode = 56, cmd: CGKeyCode = 55, opt: CGKeyCode = 58, w: CGKeyCode = 13
    static let v: CGKeyCode = 9, z: CGKeyCode = 6, b: CGKeyCode = 11, e: CGKeyCode = 14, h: CGKeyCode = 4
    static let seven: CGKeyCode = 26, eight: CGKeyCode = 28, left: CGKeyCode = 123, n: CGKeyCode = 45, x: CGKeyCode = 7
}
let source = CGEventSource(stateID: .hidSystemState)
func pause(_ seconds: Double) { usleep(UInt32(seconds * 1_000_000)) }

// MARK: - 安全阀：每发一个按键或点击之前，前台必须还是测试用的那个 App

/// 测试靠「文本编辑」或 Chrome 在前台来接住按键。只要前台被切走（多半是用户正在用电脑），
/// 立刻中止，绝不把按键打到他正在用的窗口里。
var expectedFront = ""
let originalInput = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
let env = ProcessInfo.processInfo.environment
/// 键盘鼠标的真实空闲秒数（系统的 HIDIdleTime）。我们自己发的事件也会把它清零，所以要和「我们最后一次发事件」对着看。
func idleSeconds() -> Double {
    var iterator: io_iterator_t = 0
    guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOHIDSystem"), &iterator) == KERN_SUCCESS else { return 0 }
    defer { IOObjectRelease(iterator) }
    let entry = IOIteratorNext(iterator)
    defer { IOObjectRelease(entry) }
    guard entry != 0, let value = IORegistryEntryCreateCFProperty(entry, "HIDIdleTime" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? NSNumber else { return 0 }
    return value.doubleValue / 1_000_000_000
}
/// 我们自己最后一次发键盘鼠标事件的时间。空闲时间比「离它过去了多久」明显短 = 中间有人动过。
var lastOwn = Date()
func markOwn() { lastOwn = Date() }
/// 剪贴板：开始前把每一项的每一种类型存成文件，结束（包括中止）时原样放回并核对。
typealias Clip = [[String: Data]]
func clipSnapshot() -> Clip {
    (NSPasteboard.general.pasteboardItems ?? []).map { item in
        Dictionary(uniqueKeysWithValues: item.types.compactMap { t in item.data(forType: t).map { (t.rawValue, $0) } })
    }
}
let clipFile = URL(fileURLWithPath: CommandLine.arguments[2]).deletingLastPathComponent().appendingPathComponent("clipboard-before.plist")
let clipBefore = clipSnapshot()
try? PropertyListSerialization.data(fromPropertyList: clipBefore, format: .binary, options: 0).write(to: clipFile)
print("（剪贴板开始前 \(clipBefore.count) 项，已存到 \(clipFile.path)）")
func restoreClipboard() {
    let board = NSPasteboard.general
    board.clearContents()
    let items = clipBefore.map { kinds -> NSPasteboardItem in
        let item = NSPasteboardItem()
        for (type, data) in kinds { item.setData(data, forType: NSPasteboard.PasteboardType(type)) }
        return item
    }
    if !items.isEmpty { board.writeObjects(items) }
    print("（剪贴板已放回：\(clipSnapshot() == clipBefore ? "和开始前逐项一致" : "⚠️ 和开始前不一致") · \(clipBefore.count) 项）")
}
var cleanup: () -> Void = {}                              // 中止时也只关自己开的文稿（第十二节前面定义好之后换成真的）
func stop(_ why: String) -> Never {
    cleanup()
    restoreClipboard()
    TISSelectInputSource(originalInput)
    print("\n⛔️ \(why)：测试中止，后面的按键一个都不发。")
    exit(3)
}
/// 等键盘鼠标真实空闲满 seconds 秒（最多等 20 分钟）。开始前 60 秒、每节开始前 20 秒。
func waitIdle(_ seconds: Double, _ label: String) {
    let deadline = Date().addingTimeInterval(1200)
    while idleSeconds() < seconds {
        guard Date() < deadline else { stop("「\(label)」之前等了 20 分钟键盘鼠标都没空闲满 \(Int(seconds)) 秒") }
        pause(1.0)
    }
    lastOwn = Date(timeIntervalSinceNow: -idleSeconds())
    print("（空闲 \(Int(idleSeconds())) 秒，开始「\(label)」）")
}
func ensureFront() {
    if idleSeconds() + 1.0 < Date().timeIntervalSince(lastOwn) {
        stop("上一个自己发的事件之后，键盘或鼠标被人动过（空闲 \(String(format: "%.1f", idleSeconds())) 秒，距上次自己发 \(String(format: "%.1f", Date().timeIntervalSince(lastOwn))) 秒）")
    }
    guard !expectedFront.isEmpty else { return }
    let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
    guard front != expectedFront else { return }
    stop("前台从 \(expectedFront) 变成了 \(front)：有人在用电脑")
}
func post(_ key: CGKeyCode, down: Bool, flags: CGEventFlags) {
    ensureFront()
    let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down)
    event?.flags = flags
    event?.post(tap: .cghidEventTap)
    markOwn()
    pause(0.03)
}
/// 点击穿得过去、不算「盖在上面」的窗口：鼠标指针本身（Window Server 的最高层小窗口）· 层号 ≥ 1000 的系统叠层 ·
/// Cua Driver 的全屏透明叠层（画代理光标用，1.7.3 实测它在 0 层盖满整块屏）· 程序坞、通知中心盖满整块屏的透明容器层（程序坞那一条、通知横幅本身不算，照样拦）。
func passThrough(_ window: [String: Any]) -> Bool {
    let owner = window[kCGWindowOwnerName as String] as? String ?? ""
    let size = (window[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) }?.size ?? .zero
    let dockCover = ["Dock", "程序坞", "通知中心", "Notification Center"].contains(owner) && size.width >= 1000 && size.height >= 700
    return (window[kCGWindowLayer as String] as? Int ?? 0) >= 1000 || owner == "Window Server" || owner == "Cua Driver" || dockCover
}
/// 这一点上最上面的窗口属于哪个进程（跳过全透明的、点击穿得过去的窗口）。
func topOwner(at point: CGPoint) -> pid_t? {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    let top = list.first { window in
        guard (window[kCGWindowAlpha as String] as? Double ?? 1) > 0, !passThrough(window),
              let rect = (window[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }) else { return false }
        return rect.contains(point)
    }
    return (top?[kCGWindowOwnerPID as String] as? Int).map { pid_t($0) }
}
/// 点之前：这一点上最上面的必须是开发版的窗口，或测试用的那个前台 App 的窗口（比如正式版钉着的输入条盖在这里，就不点）。
func ensureTarget(_ point: CGPoint) {
    func ok() -> (Bool, pid_t?) {
        let owner = topOwner(at: point)
        let front = NSWorkspace.shared.frontmostApplication
        return (owner.map { $0 == appPID() || (front?.bundleIdentifier == expectedFront && $0 == front?.processIdentifier) } ?? false, owner)
    }
    for _ in 0..<20 { if ok().0 { return }; pause(0.1) }       // 窗口刚摆出来时可能还在淡入：最多等 2 秒
    let name = ok().1.flatMap { NSRunningApplication(processIdentifier: $0)?.bundleIdentifier } ?? "没有窗口"
    stop("要点的 (\(Int(point.x)), \(Int(point.y))) 上最上面是 \(name)，不是开发版也不是 \(expectedFront)（开发版窗口 \(ourFrames().map { "\(Int($0.minX)),\(Int($0.minY)) \(Int($0.width))×\(Int($0.height))" })）")
}
/// 像人一样按组合键：修饰键逐个按下 → 主键按下松开 → 修饰键逐个松开。
func press(_ key: CGKeyCode, cmd: Bool = false, shift: Bool = false, opt: Bool = false, ctrl: Bool = false) {
    let held: [(Bool, CGKeyCode, CGEventFlags)] = [(cmd, K.cmd, .maskCommand), (ctrl, 59, .maskControl), (opt, K.opt, .maskAlternate), (shift, K.shift, .maskShift)]
    var flags: CGEventFlags = []
    for (on, code, flag) in held where on { flags.insert(flag); post(code, down: true, flags: flags) }
    post(key, down: true, flags: flags)
    post(key, down: false, flags: flags)
    for (on, code, flag) in held.reversed() where on { flags.remove(flag); post(code, down: false, flags: flags) }
    pause(0.25)
}
func click(_ point: CGPoint) {
    ensureFront(); ensureTarget(point)
    for type in [CGEventType.leftMouseDown, .leftMouseUp] {
        CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
        markOwn(); pause(0.08)
    }
    pause(0.5)
}
func rightClick(_ point: CGPoint) {
    ensureFront(); ensureTarget(point)
    for type in [CGEventType.rightMouseDown, .rightMouseUp] {
        CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .right)?.post(tap: .cghidEventTap)
        markOwn(); pause(0.08)
    }
    pause(0.7)
}
/// 浮窗在屏幕上的位置（左上为原点）。
func panelFrame() -> CGRect { ourFrames().first(where: isPanel) ?? .zero }
func barFrame() -> CGRect { ourFrames().first { Int($0.width) == barWidth } ?? .zero }
func pinned() -> Bool {
    let reader = Process(), pipe = Pipe()
    reader.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
    reader.arguments = ["read", "com.axe.flodea.e2e", "pinned"]
    reader.standardOutput = pipe; reader.standardError = Pipe()
    try? reader.run(); reader.waitUntilExit()
    return String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) == "1"
}
func doneMap() -> [String: String] { Dictionary(uniqueKeysWithValues: files().map { ($0, doneLine($0)) }) }
func changed(since old: [String: String]) -> [String] { files().filter { doneLine($0) != old[$0] }.sorted() }

/// 在 Flodea 的窗口里按无障碍标签找一个控件。buttonOnly = 只认按钮（菜单按钮、文字等不算）。
func control(_ label: String, buttonOnly: Bool) -> AXUIElement? {
    guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: appID).first else { return nil }
    func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }
    func find(_ element: AXUIElement, depth: Int) -> AXUIElement? {
        let named = (attribute(element, kAXDescriptionAttribute) as? String) == label || (attribute(element, kAXTitleAttribute) as? String) == label
        if named, !buttonOnly || (attribute(element, kAXRoleAttribute) as? String) == kAXButtonRole { return element }
        guard depth < 14, let children = attribute(element, kAXChildrenAttribute) as? [AXUIElement] else { return nil }
        for child in children { if let hit = find(child, depth: depth + 1) { return hit } }
        return nil
    }
    let root = AXUIElementCreateApplication(app.processIdentifier)
    for window in attribute(root, kAXWindowsAttribute) as? [AXUIElement] ?? [] {
        if let hit = find(window, depth: 0) { return hit }
    }
    return nil
}
func axAttribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}
/// 浮窗里最上面那个带这些无障碍标签之一的按钮在屏幕上的位置（左上为原点）。卡片的圆圈会随排版挪地方，按标签找，不写死坐标。
func topButtonFrame(_ labels: [String]) -> CGRect? {
    guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: appID).first else { return nil }
    var hits: [CGRect] = []
    func walk(_ element: AXUIElement, depth: Int) {
        let label = (axAttribute(element, kAXDescriptionAttribute) as? String) ?? (axAttribute(element, kAXTitleAttribute) as? String) ?? ""
        if labels.contains(label), (axAttribute(element, kAXRoleAttribute) as? String) == kAXButtonRole {
            var origin = CGPoint.zero, size = CGSize.zero
            if let v = axAttribute(element, kAXPositionAttribute) { AXValueGetValue(v as! AXValue, .cgPoint, &origin) }
            if let v = axAttribute(element, kAXSizeAttribute) { AXValueGetValue(v as! AXValue, .cgSize, &size) }
            hits.append(CGRect(origin: origin, size: size))
        }
        guard depth < 16 else { return }
        for child in axAttribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] { walk(child, depth: depth + 1) }
    }
    for window in axAttribute(AXUIElementCreateApplication(app.processIdentifier), kAXWindowsAttribute) as? [AXUIElement] ?? [] { walk(window, depth: 0) }
    return hits.filter { $0.width > 0 }.min { $0.minY < $1.minY }
}
/// 正弹着的右键菜单：返回各项的名字（分隔线是空串），title 不为空时按下名字相同的那一项。
/// 不数 ↓ 的次数：菜单弹在鼠标底下，悬停可能先点亮某一项，数出来的落点不稳（1.4.0 实测 15e 失败、1.4.2 照样按法又能过）。
@discardableResult
func contextMenu(press title: String = "") -> (items: [String], pressed: Bool) {
    guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: appID).first else { return ([], false) }
    func menu(_ element: AXUIElement, depth: Int) -> AXUIElement? {
        if (axAttribute(element, kAXRoleAttribute) as? String) == kAXMenuRole { return element }
        guard depth < 6 else { return nil }
        for child in axAttribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] { if let hit = menu(child, depth: depth + 1) { return hit } }
        return nil
    }
    guard let open = menu(AXUIElementCreateApplication(app.processIdentifier), depth: 0) else { return ([], false) }
    let rows = axAttribute(open, kAXChildrenAttribute) as? [AXUIElement] ?? []
    let items = rows.map { (axAttribute($0, kAXTitleAttribute) as? String) ?? "" }
    guard !title.isEmpty, let row = rows.first(where: { (axAttribute($0, kAXTitleAttribute) as? String) == title }) else { return (items, false) }
    let ok = AXUIElementPerformAction(row, kAXPressAction as CFString) == .success
    pause(0.8)
    return (items, ok)
}
/// 按下某个按钮。返回是否找到并按下。
func pressButton(_ label: String) -> Bool {
    guard let button = control(label, buttonOnly: true) else { return false }
    let ok = AXUIElementPerformAction(button, kAXPressAction as CFString) == .success
    pause(0.4)
    return ok
}
/// 界面上有没有这个控件（不按它）。
func hasControl(_ label: String) -> Bool { control(label, buttonOnly: false) != nil }

/// 把某个 App 开到前台并等它真的到前台。
func bringToFront(_ app: String, opening file: URL, bundle: String) -> Bool {
    expectedFront = ""                                   // 切换期间先不设防，到位后再设
    for _ in 0..<5 {                                     // 冷启动偶尔抢不到前台：重开，最多 5 轮、每轮等 3 秒
        let opener = Process()
        opener.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        opener.arguments = ["-a", app, file.path]
        try? opener.run(); opener.waitUntilExit()
        for _ in 0..<15 {
            if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == bundle { expectedFront = bundle; pause(1.0); return true }
            pause(0.2)
        }
    }
    return false
}
/// 前台 App 当前窗口的标题和位置（屏幕坐标，左上为原点）。
func frontWindow() -> (title: String, frame: CGRect) {
    guard let app = NSWorkspace.shared.frontmostApplication else { return ("", .zero) }
    var window: CFTypeRef?, title: CFTypeRef?
    let element = AXUIElementCreateApplication(app.processIdentifier)
    guard AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &window) == .success, let window else { return ("", .zero) }
    AXUIElementCopyAttributeValue(window as! AXUIElement, kAXTitleAttribute as CFString, &title)
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    let mine = list.first { ($0[kCGWindowOwnerPID as String] as? pid_t) == app.processIdentifier && ($0[kCGWindowLayer as String] as? Int) == 0 }
    let frame = (mine?[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } ?? .zero
    return ((title as? String) ?? "", frame)
}
func type(_ text: String) {
    for down in [true, false] {
        ensureFront()
        let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down)
        var units = Array(text.utf16)
        event?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: &units)
        event?.flags = []
        event?.post(tap: .cghidEventTap)
        markOwn()
        pause(0.05)
    }
    pause(0.3)
}
