// [INPUT]: 1-安全与按键（idleSeconds · lastOwn / markOwn · topOwner · axAttribute · control · source · K）· 2-观察与共用（ourFrames · check · skip · failures）· 3-记与浮窗（finish）
//          开发版须用 build.sh 装（带 -DDEV_HOOKS：启动时给 FLODEA_DEV_OPEN_SETTINGS=1 就打开设置窗口；e2e.sh 在 E2E_ONLY=settings 时这样启动它）
// [OUTPUT]: settingsSection()：设置窗口的真鼠标实测（1.9.1 顶上分页），E2E_ONLY=settings 只跑这一节：
//           甲 内建屏上打开整个可见 · 乙 抓页头空处 / 分页下面的缝 / 卡片之间 / 左边留白 / 回执那一条拖得动，点分段和开关照常是点击、窗口不动，从分段上按下去拖窗口不动 ·
//           丙 四页逐一点过去高度不跳、每页内容对 · 丁 每个控件点一次（用过的排到最后 · 界面语言切 English 再切回 · 开机启动 · 录一个新组合再恢复默认 · 正在录键时换页录键停下 ·
//           在访达中显示〔开的访达窗口自己关〕· 再看一遍引导〔引导窗口也拖一下再关〕），「更改…」只悬停不点 · 戊 鼠标在外接屏上时打开，整个落在那块屏里（只有一块屏就记成跳过）
//           截图只截开发版自己的窗口，放 E2E_SHOTS 指的目录
// [POS]: scripts/e2e/ 的第 6 片，只有定义（第 3 片在 E2E_ONLY=settings 时调 settingsSection，整份跑不跑这一节）。
//        被打断不中止：每一步开始前等键盘鼠标空闲满 20 秒（第一步 60 秒），步骤中途有人动了键盘鼠标、前台换了、要点的地方不是开发版的窗口，
//        就放弃这一步已发的动作，等空闲后从这一步开头重来；每一步开头先把开关、语言、快捷键摆回开始时的样子，重来不会越改越偏
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
// 注意：第 3 片在这一片的顶层代码跑之前就调到这里，所以这里只放函数和计算属性，不放顶层常量（见 4之二 的 barKeyWhats）

struct Interrupted: Error { let why: String }
/// 找不到该有的控件：这一步算没过、记下来接着往下，不当成被打断重来（重来也找不到）。
struct Missing: Error { let why: String }

/// 设置窗口 = 卡片 468 + 四周 26；引导 = 440 + 四周 26。
func settingsFrame() -> CGRect? { ourFrames().first { Int($0.width) == 520 } }
func guideFrame() -> CGRect? { ourFrames().first { Int($0.width) == 492 } }
var shotsDir: URL { URL(fileURLWithPath: env["E2E_SHOTS"] ?? NSTemporaryDirectory()) }
var devApp: String { NSHomeDirectory() + "/Applications/Flodea Dev.app" }
var settingsPrefs: String { "com.axe.flodea.e2e" }

// MARK: - 被打断就重来的闸门（判断和第 1 片的 ensureFront / ensureTarget 一样，只是不中止，抛出去让这一步重来）

func gate(_ point: CGPoint? = nil, front: Bool = true) throws {
    if idleSeconds() + 1.0 < Date().timeIntervalSince(lastOwn) { throw Interrupted(why: "有人动了键盘鼠标") }
    if front, NSWorkspace.shared.frontmostApplication?.bundleIdentifier != appID {
        throw Interrupted(why: "前台是 \(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "?")，不是开发版")
    }
    if let point, topOwner(at: point) != appPID() { throw Interrupted(why: "(\(Int(point.x)), \(Int(point.y))) 上最上面不是开发版的窗口") }
}
func mouse(_ type: CGEventType, _ point: CGPoint) {
    CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
    markOwn()
}
func tap(_ point: CGPoint) throws {
    try gate(point)
    mouse(.leftMouseDown, point); pause(0.08)
    mouse(.leftMouseUp, point); pause(0.6)
}
func hoverOver(_ point: CGPoint) throws {
    try gate(point)
    mouse(.mouseMoved, point); pause(0.6)
}
/// 真鼠标拖：按下 → 十步挪过去 → 松开。中途被打断也先松开再抛出，不留一个按着的鼠标。
func haul(from start: CGPoint, by delta: CGVector) throws {
    try gate(start)
    mouse(.mouseMoved, start); pause(0.15)
    try gate(start)
    mouse(.leftMouseDown, start); pause(0.15)
    var end = start
    for i in 1...10 {
        end = CGPoint(x: start.x + delta.dx * CGFloat(i) / 10, y: start.y + delta.dy * CGFloat(i) / 10)
        do { try gate() } catch { mouse(.leftMouseUp, end); throw error }
        mouse(.leftMouseDragged, end); pause(0.04)
    }
    pause(0.25); mouse(.leftMouseDragged, end); pause(0.25)            // 像人一样停一下再松手：最后一步刚发出就松开，窗口只来得及挪九成（1.9.1 实测）
    mouse(.leftMouseUp, end); pause(0.6)
}
func chord(_ key: CGKeyCode, cmd: Bool = false, opt: Bool = false, ctrl: Bool = false) throws {
    let held: [(Bool, CGKeyCode, CGEventFlags)] = [(cmd, K.cmd, .maskCommand), (ctrl, 59, .maskControl), (opt, K.opt, .maskAlternate)]
    var flags: CGEventFlags = []
    func send(_ code: CGKeyCode, _ down: Bool) throws {
        try gate()
        let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)
        event?.flags = flags
        event?.post(tap: .cghidEventTap)
        markOwn(); pause(0.03)
    }
    for (on, code, flag) in held where on { flags.insert(flag); try send(code, true) }
    try send(key, true); try send(key, false)
    for (on, code, flag) in held.reversed() where on { flags.remove(flag); try send(code, false) }
    pause(0.5)
}

// MARK: - 看界面（辅助功能，只读）

/// 开发版窗口里名字以 prefix 开头的控件（role 给了就只认这种）：位置、值。隐藏的页不在辅助功能树里。
func element(_ prefix: String, role: String? = nil) -> (frame: CGRect, value: String)? {
    var hit: (CGRect, String)?
    func walk(_ e: AXUIElement, _ depth: Int) {
        guard hit == nil else { return }
        let r = axAttribute(e, kAXRoleAttribute) as? String
        let said = [kAXDescriptionAttribute, kAXTitleAttribute].compactMap { axAttribute(e, $0) as? String }.first { !$0.isEmpty }
        let name = said ?? (r == kAXStaticTextRole ? (axAttribute(e, kAXValueAttribute) as? String) ?? "" : "")
        if !name.isEmpty, name.hasPrefix(prefix), role == nil || r == role {
            var origin = CGPoint.zero, size = CGSize.zero
            if let v = axAttribute(e, kAXPositionAttribute) { AXValueGetValue(v as! AXValue, .cgPoint, &origin) }
            if let v = axAttribute(e, kAXSizeAttribute) { AXValueGetValue(v as! AXValue, .cgSize, &size) }
            let raw = axAttribute(e, kAXValueAttribute)
            if size.width > 0 { hit = (CGRect(origin: origin, size: size), (raw as? String) ?? (raw as? NSNumber)?.stringValue ?? "") }
        }
        guard depth < 18 else { return }
        for c in axAttribute(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] { walk(c, depth + 1) }
    }
    for w in axAttribute(AXUIElementCreateApplication(appPID()), kAXWindowsAttribute) as? [AXUIElement] ?? [] { walk(w, 0) }
    return hit
}
func button(_ prefix: String) -> (frame: CGRect, value: String)? { element(prefix, role: kAXButtonRole) }
/// 墨色开关在辅助功能里是复选框，值 1 = 开、0 = 关。
func toggle(_ prefix: String) -> (frame: CGRect, value: String)? { element(prefix, role: kAXCheckBoxRole) }
func center(_ r: CGRect) -> CGPoint { CGPoint(x: r.midX, y: r.midY) }
/// 窗口跟着拖了没有：方向对，和鼠标挪的差不超过头一步（haul 分十步）。拖动手势从第一个拖动事件才开始算，
/// 按下后的头一步不算在内（1.9.1 实测每次正好挪九成；真鼠标的头一步只有一两个像素）。
func followed(_ moved: CGVector, _ by: CGVector) -> Bool {
    let slack = max(abs(by.dx), abs(by.dy)) / 10 + 3
    return abs(moved.dx - by.dx) <= slack && abs(moved.dy - by.dy) <= slack && moved.dx * by.dx >= 0 && moved.dy * by.dy >= 0
}
var mouseNow: CGPoint { CGEvent(source: nil)?.location ?? .zero }
/// 窗口里所有的字（静态文字的值和名字），找回执用。
func texts() -> [String] {
    var all: [String] = []
    func walk(_ e: AXUIElement, _ depth: Int) {
        for key in [kAXValueAttribute, kAXDescriptionAttribute, kAXTitleAttribute] { if let s = axAttribute(e, key) as? String, !s.isEmpty { all.append(s) } }
        guard depth < 18 else { return }
        for c in axAttribute(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] { walk(c, depth + 1) }
    }
    for w in axAttribute(AXUIElementCreateApplication(appPID()), kAXWindowsAttribute) as? [AXUIElement] ?? [] { walk(w, 0) }
    return all
}
/// 回执出现了没有（最多等 2 秒）。
func receipt(_ words: String) -> Bool {
    for _ in 0..<20 { if texts().contains(where: { $0.contains(words) }) { return true }; pause(0.1) }
    return false
}
func pref(_ key: String) -> String {
    let p = Process(), out = Pipe()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/defaults"); p.arguments = ["read", settingsPrefs, key]
    p.standardOutput = out; p.standardError = Pipe()
    try? p.run(); p.waitUntilExit()
    return String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
}
/// 只截开发版自己的这个窗口（连阴影）。
func shoot(_ name: String, width: Int = 520) {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    guard let w = list.first(where: { isOurs($0) && Int((($0[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) })?.width ?? 0) == width }),
          let number = w[kCGWindowNumber as String] as? Int else { print("（截图 \(name)：没找到窗口）"); return }
    try? FileManager.default.createDirectory(at: shotsDir, withIntermediateDirectories: true)
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    p.arguments = ["-x", "-o", "-l\(number)", shotsDir.appendingPathComponent("\(name).png").path]
    try? p.run(); p.waitUntilExit()
}
/// 屏幕的可见范围，换成左上为原点的坐标（和窗口列表、辅助功能、鼠标事件一致）。
func cgVisible(_ screen: NSScreen) -> CGRect {
    let top = NSScreen.screens.first?.frame.maxY ?? 0
    let v = screen.visibleFrame
    return CGRect(x: v.minX, y: top - v.maxY, width: v.width, height: v.height)
}
func screenName(_ frame: CGRect) -> String {
    NSScreen.screens.first { cgVisible($0).insetBy(dx: -1, dy: -1).contains(CGPoint(x: frame.midX, y: frame.midY)) }?.localizedName ?? "?"
}
func margins(_ frame: CGRect, _ screen: NSScreen) -> String {
    let v = cgVisible(screen)
    return "窗口 \(Int(frame.width))×\(Int(frame.height)) 在 \(screen.localizedName)（可见 \(Int(v.width))×\(Int(v.height))）· 离上 \(Int(frame.minY - v.minY)) · 离下 \(Int(v.maxY - frame.maxY)) · 离左 \(Int(frame.minX - v.minX)) · 离右 \(Int(v.maxX - frame.maxX))（卡片再往里 26）"
}

// MARK: - 开设置 · 摆回原样

/// 开发版到前台、设置窗口提到最上面（辅助功能设属性，不发按键不点）。
func focusSettings() {
    let app = AXUIElementCreateApplication(appPID())
    AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
    for w in axAttribute(app, kAXWindowsAttribute) as? [AXUIElement] ?? [] {
        var size = CGSize.zero
        if let v = axAttribute(w, kAXSizeAttribute) { AXValueGetValue(v as! AXValue, .cgSize, &size) }
        if Int(size.width) == 520 { AXUIElementPerformAction(w, kAXRaiseAction as CFString) }
    }
    pause(0.5)
    if settingsFrame() != nil { keepClear({ Int($0.width) == 520 }, "设置窗口") }
}
/// 鼠标挪到 point，再带着打开设置的口子重开开发版：设置窗口摆在鼠标所在的那块屏上。
func reopenSettings(mouseAt point: CGPoint) throws {
    try gate(front: false)
    mouse(.mouseMoved, point); pause(0.3)
    let kill = Process(); kill.executableURL = URL(fileURLWithPath: "/usr/bin/pkill"); kill.arguments = ["-x", "FlodeaDev"]
    try? kill.run(); kill.waitUntilExit(); pause(1.2)
    let open = Process(); open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    open.arguments = ["--env", "FLODEA_DATA=\(root.path)", "--env", "FLODEA_DEFAULTS=\(settingsPrefs)", "--env", "FLODEA_DEV_OPEN_SETTINGS=1", devApp]
    try? open.run(); open.waitUntilExit()
    for _ in 0..<60 where settingsFrame() == nil { pause(0.2) }
    guard settingsFrame() != nil else { throw Interrupted(why: "重开开发版后设置窗口没出来") }
    pause(0.8)
}
/// 开始时的样子：每一步开头先摆回去，被打断重来也不会越改越偏。
/// 顶层的 var 在第 3 片调过来时还没初始化：放进静态属性（第一次用到才初始化）。
enum Kept {
    static var baseline: (sink: String, login: String, language: String) = ("", "", "")
    static var pending: [(String, Bool, String)] = []
}
func toggleValue(_ prefix: String) -> String { toggle(prefix)?.value ?? "?" }
func page(_ title: String) throws { if let tab = button(title) { try tap(center(tab.frame)) } }
func settle() throws {
    try page("通用")
    if pref("language") != Kept.baseline.language, let zh = button("中文") { try tap(center(zh.frame)) }
    try page("通用")
    for (prefix, want) in [("用过的排到最后", Kept.baseline.sink), ("开机后自动启动", Kept.baseline.login)] where toggleValue(prefix) != want {
        if let t = toggle(prefix) { try tap(CGPoint(x: t.frame.maxX - 20, y: t.frame.midY)) }
    }
    try page("快捷键")
    if button("记一条的快捷键")?.value != "⌃⇧⌘I", let reset = button("恢复默认") { try tap(center(reset.frame)) }
}

// MARK: - 一步：等空闲 → 摆回原样 → 做；被打断就从这一步开头重来

func note(_ name: String, _ ok: Bool, _ evidence: String = "") { Kept.pending.append((name, ok, evidence)) }
func waitIdleSoft(_ seconds: Double, _ label: String) -> Bool {
    let deadline = Date().addingTimeInterval(3 * 3600)                  // 有上限：一轮一轮等，最多等三小时
    var said = Date.distantPast
    while idleSeconds() < seconds {
        if Date() > deadline { return false }
        if Date().timeIntervalSince(said) > 300 { print("（「\(label)」等键盘鼠标空闲满 \(Int(seconds)) 秒……）"); said = Date() }
        pause(1)
    }
    lastOwn = Date(timeIntervalSinceNow: -idleSeconds())
    return true
}
func step(_ name: String, idle: Double = 20, reset: Bool = true, _ body: () throws -> Void) {
    for round in 1...20 {
        guard waitIdleSoft(idle, name) else { check(name, false, "等了三小时键盘鼠标都没空闲"); return }
        print("\n== \(name)\(round > 1 ? "（第 \(round) 次）" : "") ==")
        Kept.pending = []
        do {
            if settingsFrame() == nil { try reopenSettings(mouseAt: center(cgVisible(NSScreen.screens[0]))) }
            focusSettings()
            // 前台被别的程序占着（比如上一步开出的访达），辅助功能拉不回来：带着打开设置的口子重开开发版，它自己会到前台
            if NSWorkspace.shared.frontmostApplication?.bundleIdentifier != appID { try reopenSettings(mouseAt: mouseNow); focusSettings() }
            if reset { try settle() }
            try body()
            for (n, ok, e) in Kept.pending { check(n, ok, e) }
            return
        } catch let missing as Missing {
            for (n, ok, e) in Kept.pending { check(n, ok, e) }
            check(name, false, missing.why); return
        } catch let stop as Interrupted {
            print("（被打断：\(stop.why)。等空闲后从这一步开头重来）")
        } catch { print("（出错：\(error)）") }
    }
    check(name, false, "重来了 20 次都没做完")
}

// MARK: - 这一节

func settingsSection() -> Never {
    let start = CGEvent(source: nil)?.location ?? .zero                     // 结束时把鼠标放回原处
    guard waitIdleSoft(Double(env["E2E_IDLE_START"] ?? "") ?? 60, "开始") else { finish() }
    for _ in 0..<40 where settingsFrame() == nil { pause(0.25) }
    let main = NSScreen.screens[0]

    step("甲 · 内建屏上打开", idle: 0, reset: false) {
        if let f = settingsFrame(), cgVisible(main).contains(CGPoint(x: f.midX, y: f.midY)) {} else { try reopenSettings(mouseAt: center(cgVisible(main))) }
        focusSettings()
        Kept.baseline = (toggleValue("用过的排到最后"), toggleValue("开机后自动启动"), pref("language"))
        print("（开始时：用过的排到最后 \(Kept.baseline.sink) · 开机启动 \(Kept.baseline.login) · 语言 \(Kept.baseline.language) · 记一条 \(button("记一条的快捷键")?.value ?? "（不在这一页）")）")
        guard let f = settingsFrame() else { throw Interrupted(why: "设置窗口不见了") }
        let v = cgVisible(main)
        note("甲 内建屏上整个窗口在可见范围里、上下都有余量", v.contains(f) && f.minY - v.minY > 20 && v.maxY - f.maxY > 20, margins(f, main))
        shoot("1-内建屏打开")
    }

    step("乙 · 拖空处挪") {
        func dragCheck(_ name: String, _ at: CGPoint, _ by: CGVector) throws {
            guard let before = settingsFrame() else { throw Interrupted(why: "设置窗口不见了") }
            try haul(from: at, by: by)
            let after = settingsFrame() ?? .zero
            let dx = after.minX - before.minX, dy = after.minY - before.minY
            note("乙 拖\(name)：窗口跟着挪", followed(CGVector(dx: dx, dy: dy), by), "拖了 (\(Int(by.dx)), \(Int(by.dy)))，窗口挪了 (\(Int(dx)), \(Int(dy)))")
        }
        try page("通用")
        guard let f = settingsFrame(), let tab = button("通用"), let close = button("关闭") else { throw Missing(why: "找不到页头或分页") }
        try dragCheck("页头的空处", CGPoint(x: (f.minX + close.frame.minX) / 2 + 40, y: close.frame.midY), CGVector(dx: -60, dy: 40))
        guard let tab2 = button("通用") else { throw Missing(why: "找不到分页") }
        try dragCheck("分页那一排下面的缝", CGPoint(x: settingsFrame()!.midX, y: tab2.frame.maxY + 9), CGVector(dx: 60, dy: -40))
        _ = tab
        if let title = element("数据目录", role: kAXStaticTextRole), let g = settingsFrame() {
            try dragCheck("两张卡片之间", CGPoint(x: g.midX, y: title.frame.minY - 7), CGVector(dx: -50, dy: 30))
        } else { note("乙 拖两张卡片之间", false, "找不到「数据目录」那一组的组名") }
        guard let h = settingsFrame() else { throw Interrupted(why: "设置窗口不见了") }
        try dragCheck("左边的留白", CGPoint(x: h.minX + 26 + 8, y: h.midY), CGVector(dx: 50, dy: -30))
        guard let k = settingsFrame() else { throw Interrupted(why: "设置窗口不见了") }
        try dragCheck("最下面回执那一条", CGPoint(x: k.midX, y: k.maxY - 26 - 10 - 17), CGVector(dx: -40, dy: -30))
        guard let m = settingsFrame() else { throw Interrupted(why: "设置窗口不见了") }
        try dragCheck("右边的留白（拖回原处）", CGPoint(x: m.maxX - 26 - 8, y: m.midY), CGVector(dx: 40, dy: 30))   // 几次拖加起来回到原处：重来时窗口不越漂越远
        shoot("2-拖过之后")
    }

    step("乙 · 点分段和开关不挪") {
        // 点分段和开关：照常是点击，窗口一个点都不挪
        guard let before = settingsFrame(), let seg = button("快捷键") else { throw Missing(why: "找不到分段") }
        try tap(center(seg.frame))
        note("乙 点分段「快捷键」：换到那一页、窗口不挪", button("记一条的快捷键") != nil && settingsFrame() == before, "窗口 \(before.integral) → \((settingsFrame() ?? .zero).integral)")
        try page("通用")
        guard let sw = toggle("用过的排到最后") else { throw Missing(why: "找不到开关") }
        let was = sw.value, at = settingsFrame()
        try tap(CGPoint(x: sw.frame.maxX - 20, y: sw.frame.midY))
        let now = toggleValue("用过的排到最后")
        note("乙 点开关：开关变了、窗口不挪", now != was && settingsFrame() == at, "\(was) → \(now)")
        try tap(CGPoint(x: sw.frame.maxX - 20, y: sw.frame.midY))                               // 拨回去
        // 从分段上按下去拖：分段先接走按下，窗口不挪
        guard let seg2 = button("关于"), let b2 = settingsFrame() else { throw Missing(why: "找不到分段") }
        try haul(from: center(seg2.frame), by: CGVector(dx: 0, dy: 60))
        note("乙 从分段上按下去拖：窗口不挪", settingsFrame() == b2, "窗口 \(b2.integral) → \((settingsFrame() ?? .zero).integral)")
    }

    step("丙 · 四页逐一点过去") {
        let height = settingsFrame()?.height ?? 0
        var heights: [Int] = []
        let pages: [(String, () -> Bool, String)] = [
            ("通用", { toggle("用过的排到最后") != nil && button("在访达中显示") != nil && button("记一条的快捷键") == nil }, "用过的排到最后 · 界面语言 · 开机启动 · 数据目录"),
            ("快捷键", { button("记一条的快捷键") != nil && button("记一条并钉住的快捷键") != nil && button("叫出 / 收起浮窗的快捷键") != nil && button("恢复默认") != nil }, "三个快捷键 · 恢复默认"),
            ("AI 会话", { texts().contains { $0.hasPrefix("命令行 flodea-dev") } && texts().contains("Claude Code 的 skill") && toggle("用过的排到最后") == nil }, "命令行 · skill"),
            ("关于", { button("再看一遍引导") != nil && texts().contains { $0.hasPrefix("Flodea Dev 1.9.1") } }, "版本 · 再看一遍引导"),
        ]
        for (index, (title, ok, what)) in pages.enumerated() {
            try page(title); pause(0.3)
            heights.append(Int(settingsFrame()?.height ?? 0))
            note("丙 第 \(index + 1) 页「\(title)」内容对（\(what)）", ok())
            shoot("3-\(index + 1)-\(title)")
        }
        note("丙 四页窗口一样高、换页不跳", Set(heights).count == 1 && heights.first == Int(height), "各页窗口高 \(heights)")
        // 「更改…」只悬停、不点（会改数据目录指针）；开发版的命令行和 skill 已装好，所以没有「安装」；开发版没有「更新」一组，所以没有「检查更新…」
        try page("通用")
        if let change = button("更改…") { try hoverOver(center(change.frame)); shoot("3-5-悬停在更改上"); note("丙 「更改…」在、能悬停（没点）", true) }
        else { note("丙 「更改…」在", false, "没找到") }
        try page("AI 会话")
        let ai = texts()
        note("丙 AI 会话页：开发版的命令行和 skill 已装好，所以不出「安装」按钮（没点）", button("安装") == nil && ai.contains { $0.hasPrefix("已安装") },
             ai.filter { $0.hasPrefix("已安装") || $0.hasPrefix("还没装") }.joined(separator: " ｜ "))
    }

    step("丁 · 用过的排到最后") {
        try page("通用")
        guard let sw = toggle("用过的排到最后") else { throw Missing(why: "找不到开关") }
        let p0 = pref("sinkUsed")
        try tap(CGPoint(x: sw.frame.maxX - 20, y: sw.frame.midY))
        let v1 = toggleValue("用过的排到最后"), p1 = pref("sinkUsed")
        shoot("4-1-用过的排到最后-拨过")
        try tap(CGPoint(x: sw.frame.maxX - 20, y: sw.frame.midY))
        let v2 = toggleValue("用过的排到最后")
        note("丁 「用过的排到最后」点一下就变、记进偏好，再点回到原样（这一项没有回执，1.8.0 起就这样，反应是开关本身）",
             v1 != Kept.baseline.sink && p1 != p0 && v2 == Kept.baseline.sink, "开关 \(Kept.baseline.sink) → \(v1) → \(v2) · 偏好 sinkUsed「\(p0)」→「\(p1)」")
    }

    step("丁 · 界面语言切到 English 再切回") {
        try page("通用")
        guard let en = button("English") else { throw Missing(why: "找不到 English") }
        try tap(center(en.frame))
        let said = receipt("Language set to English."), tabs = button("General") != nil, p1 = pref("language")
        shoot("4-2-界面语言-English")
        guard let zh = button("中文") else { throw Missing(why: "找不到中文") }
        try tap(center(zh.frame))
        let back = receipt("界面改为中文。"), p2 = pref("language")
        note("丁 界面语言切到 English：整个窗口换成英文、回执「Language set to English.」", said && tabs && p1 == "en", "偏好 language「\(p1)」")
        note("丁 再切回中文：回执「界面改为中文。」、回到原样", back && button("通用") != nil && p2 == Kept.baseline.language, "偏好 language「\(p2)」")
    }

    step("丁 · 开机后自动启动") {
        try page("通用")
        guard let sw = toggle("开机后自动启动") else { throw Missing(why: "找不到开关") }
        try tap(CGPoint(x: sw.frame.maxX - 20, y: sw.frame.midY))
        let v1 = toggleValue("开机后自动启动")
        let said1 = receipt(v1 == "1" ? "开机后会自动启动。" : "开机后不再自动启动。")
        shoot("4-3-开机启动-拨过")
        try tap(CGPoint(x: sw.frame.maxX - 20, y: sw.frame.midY))
        let v2 = toggleValue("开机后自动启动")
        let said2 = receipt(v2 == "1" ? "开机后会自动启动。" : "开机后不再自动启动。")
        note("丁 开机启动点一下就变、有回执，再点回到原样", v1 != Kept.baseline.login && said1 && v2 == Kept.baseline.login && said2, "\(Kept.baseline.login) → \(v1) → \(v2)")
    }

    step("丁 · 录一个新组合再恢复默认") {
        try page("快捷键")
        guard let key = button("记一条的快捷键") else { throw Missing(why: "找不到快捷键按钮") }
        try tap(center(key.frame))
        shoot("4-4-正在录键")
        try chord(38, cmd: true, opt: true, ctrl: true)                 // ⌃⌥⌘J：少见的组合
        let changed = button("记一条的快捷键")?.value ?? "", said = receipt("记一条改为 ⌃⌥⌘J。")
        shoot("4-5-录成新组合")
        guard let reset = button("恢复默认") else { throw Missing(why: "找不到恢复默认") }
        try tap(center(reset.frame))
        let back = button("记一条的快捷键")?.value ?? "", said2 = receipt("快捷键已恢复默认。")
        note("丁 点「记一条」录新组合 ⌃⌥⌘J：改成了、有回执", changed == "⌃⌥⌘J" && said, "按钮显示「\(changed)」")
        note("丁 「恢复默认」：回到 ⌃⇧⌘I、有回执", back == "⌃⇧⌘I" && said2, "按钮显示「\(back)」")
    }

    step("丁 · 正在录键时换页，录键停下") {
        try page("快捷键")
        guard let key = button("记一条的快捷键") else { throw Missing(why: "找不到快捷键按钮") }
        try tap(center(key.frame))                                       // 开始录
        try page("通用")                                                 // 换页
        try chord(38, cmd: true, opt: true, ctrl: true)                  // 还在录的话，这一下会把「记一条」改掉
        try page("快捷键")
        let now = button("记一条的快捷键")?.value ?? ""
        shoot("4-6-换页后回来")
        note("丁 正在录键时换页：录键停下（换页后按 ⌃⌥⌘J 没有改掉「记一条」）", now == "⌃⇧⌘I" && !texts().contains { $0.contains("记一条改为") }, "回来后按钮显示「\(now)」")
    }

    step("丁 · 在访达中显示") {
        try page("通用")
        guard let reveal = button("在访达中显示") else { throw Missing(why: "找不到按钮") }
        let folder = root.deletingLastPathComponent().lastPathComponent
        try tap(center(reveal.frame))
        var opened: AXUIElement?
        let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first
        shoot("4-7a-点了在访达中显示")
        for _ in 0..<60 where opened == nil {                             // 最多等 12 秒
            pause(0.2)
            for w in axAttribute(AXUIElementCreateApplication(finder?.processIdentifier ?? -1), kAXWindowsAttribute) as? [AXUIElement] ?? []
            where (axAttribute(w, kAXTitleAttribute) as? String) == folder { opened = w }
        }
        var closed = false
        if let opened, let closeButton = axAttribute(opened, kAXCloseButtonAttribute) {     // 自己开的访达窗口自己关（辅助功能按它的关闭钮）
            closed = AXUIElementPerformAction(closeButton as! AXUIElement, kAXPressAction as CFString) == .success
        }
        pause(0.5)
        // 这台系统上访达开出窗口、但不切到前台（1.9.1 直接调同一个系统接口实测），所以只看窗口开没开出来
        note("丁 「在访达中显示」：访达开出数据目录所在的文件夹「\(folder)」，这个窗口已关掉", opened != nil && closed,
             opened == nil ? "12 秒内没看到这个访达窗口" : "前台 \(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "")")
        focusSettings()
        if NSWorkspace.shared.frontmostApplication?.bundleIdentifier != appID { try reopenSettings(mouseAt: mouseNow) }    // 访达占着前台：重开开发版拿回来
    }

    step("丁 · 再看一遍引导") {
        try page("关于")
        guard let open = button("再看一遍引导") else { throw Missing(why: "找不到按钮") }
        try tap(center(open.frame))
        for _ in 0..<20 where guideFrame() == nil { pause(0.1) }
        guard let g = guideFrame() else { note("丁 「再看一遍引导」打开引导窗口", false, "没出来"); return }
        let screen = NSScreen.screens.first { cgVisible($0).contains(CGPoint(x: g.midX, y: g.midY)) } ?? main
        note("丁 「再看一遍引导」打开引导窗口、整个在屏幕里", cgVisible(screen).contains(g), margins(g, screen))
        shoot("4-7-引导", width: 492)
        let by = CGVector(dx: 70, dy: 50)
        try haul(from: CGPoint(x: g.midX, y: g.minY + 26 + 16 + 3), by: by)       // 第几步那排点和关闭钮之间的空处
        let after = guideFrame() ?? .zero
        note("丁 引导窗口也拖得动", followed(CGVector(dx: after.minX - g.minX, dy: after.minY - g.minY), by), "窗口挪了 (\(Int(after.minX - g.minX)), \(Int(after.minY - g.minY)))")
        guard let skip = button("跳过引导") else { throw Missing(why: "找不到引导的关闭钮") }
        try tap(center(skip.frame))
        for _ in 0..<10 where guideFrame() != nil { pause(0.1) }
        note("丁 引导窗口关掉了", guideFrame() == nil)
    }

    step("戊 · 鼠标在外接屏上时打开") {
        guard let other = NSScreen.screens.dropFirst().first(where: { abs($0.frame.height - 802) < 2 }) ?? NSScreen.screens.dropFirst().first else {
            skip("戊 外接屏上打开", "只接着一块屏，没法验（没动显示器设置）"); return
        }
        try reopenSettings(mouseAt: center(cgVisible(other)))
        focusSettings()
        guard let f = settingsFrame() else { throw Interrupted(why: "设置窗口没出来") }
        note("戊 鼠标在 \(other.localizedName)（\(Int(other.frame.width))×\(Int(other.frame.height))）上时打开：整个窗口落在那块屏的可见范围里", cgVisible(other).contains(f), margins(f, other))
        shoot("5-外接屏打开")
    }

    step("收尾 · 关掉设置、鼠标放回原处", reset: true) {
        try page("通用")
        if let close = button("关闭") { try tap(center(close.frame)) }
        try gate(front: false)
        mouse(.mouseMoved, start)
        let state = (toggleValue("用过的排到最后"), pref("language"))
        note("收尾 设置窗口关掉了、偏好回到开始时的样子", settingsFrame() == nil && state.1 == Kept.baseline.language, "语言 \(state.1)")
    }
    finish()
}
