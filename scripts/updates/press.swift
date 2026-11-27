// [INPUT]: 更新演练里那一份试用副本的进程号 · 辅助功能接口（终端要有辅助功能权限）
// [OUTPUT]: button <pid> <标题…>：按下它自己窗口里标题对得上的按钮（菜单栏图标按不了：这台系统的辅助功能不给任何程序的 AXExtrasMenuBar）
//           · texts <pid>：打印它每个窗口的标题和字（当证据）· windows <pid>：打印它屏幕上的窗口号和大小
// [POS]: 只给 scripts/updates/trial.sh 用。只对那一个进程自己的窗口做辅助功能的「按下」，不合成按键、不移动鼠标、不碰别的程序。
//        两道门：键盘鼠标空闲满 5 秒才动手（最多等 2 分钟，等不到就放弃）；按窗口里的按钮前，前台必须正是这个进程，不是就不按
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import ApplicationServices

let args = Array(CommandLine.arguments.dropFirst())
func fail(_ message: String, _ code: Int32 = 1) -> Never { FileHandle.standardError.write(Data((message + "\n").utf8)); exit(code) }
guard args.count >= 2, let pid = pid_t(args[1]) else { fail("用法：press.swift button|texts|windows <pid> [标题…]") }
let titles = Set(args.dropFirst(2))
let app = AXUIElementCreateApplication(pid)

func attr<T>(_ element: AXUIElement, _ name: String) -> T? {
    var value: CFTypeRef?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value as? T : nil
}
func children(_ element: AXUIElement) -> [AXUIElement] { attr(element, kAXChildrenAttribute) ?? [] }
func walk(_ element: AXUIElement, depth: Int = 0, _ visit: (AXUIElement) -> Void) {
    visit(element)
    if depth < 12 { for child in children(element) { walk(child, depth: depth + 1, visit) } }
}
func label(_ element: AXUIElement) -> String { attr(element, kAXTitleAttribute) ?? attr(element, kAXDescriptionAttribute) ?? "" }

/// 等用户的手离开键盘鼠标满 5 秒。
func waitIdle() {
    let any = CGEventType(rawValue: ~0)!
    for _ in 0..<240 {
        if CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: any) >= 5 { return }
        Thread.sleep(forTimeInterval: 0.5)
    }
    fail("两分钟里键盘鼠标一直有人在用，不按", 4)
}

/// 找到标题对得上的元素就按下；最多等 timeout 秒（窗口可能还没摆出来）。
func press(role: String, in root: () -> [AXUIElement], timeout: Double) -> String? {
    let end = Date().addingTimeInterval(timeout)
    repeat {
        var hit: AXUIElement?
        for top in root() { walk(top) { e in if hit == nil, attr(e, kAXRoleAttribute) == role, titles.contains(label(e)) { hit = e } } }
        if let hit {
            let name = label(hit)
            return AXUIElementPerformAction(hit, kAXPressAction as CFString) == .success ? name : nil
        }
        Thread.sleep(forTimeInterval: 0.5)
    } while Date() < end
    return nil
}

switch args[0] {
case "button":
    waitIdle()
    let wait = Double(ProcessInfo.processInfo.environment["PRESS_WAIT"] ?? "") ?? 60          // 按钮最多等几秒才出现
    let deadline = Date().addingTimeInterval(min(max(wait, 2), 20))                            // 等它到最前面也不超过这么久
    while NSWorkspace.shared.frontmostApplication?.processIdentifier != pid {
        if Date() > deadline { fail("它不在最前面（前台是 \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "?")），不按", 5) }
        Thread.sleep(forTimeInterval: 0.5)
    }
    guard let hit = press(role: kAXButtonRole, in: { attr(app, kAXWindowsAttribute) ?? [] }, timeout: wait) else { fail("窗口里没有按钮 \(titles)") }
    print("按下按钮「\(hit)」")
case "texts":
    for window in attr(app, kAXWindowsAttribute) as [AXUIElement]? ?? [] {
        var lines = ["窗口「\(label(window))」"]
        walk(window) { e in
            let role: String = attr(e, kAXRoleAttribute) ?? ""
            if role == kAXStaticTextRole, let v: String = attr(e, kAXValueAttribute), !v.isEmpty { lines.append("  字：\(v)") }
            if role == kAXButtonRole, !label(e).isEmpty { lines.append("  按钮：\(label(e))") }
        }
        print(lines.joined(separator: "\n"))
    }
case "windows":
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    for w in list where (w[kCGWindowOwnerPID as String] as? Int32) == pid {
        let b = w[kCGWindowBounds as String] as? [String: Any] ?? [:]
        print("\(w[kCGWindowNumber as String] ?? 0)\t\(b["Width"] ?? 0)x\(b["Height"] ?? 0)")
    }
default:
    fail("不认识的命令 \(args[0])")
}
