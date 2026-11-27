// [INPUT]: 1-安全与按键（按键、点击、安全阀、辅助功能查询）
// [OUTPUT]: 观察（files · read · doneLine · 窗口位置 · 剪贴板）· check（打印通过 / 失败并计数）· skip（环境原因做不了的，结尾单列）· keepClear / afterShow（开发版的窗口被别的程序的窗口盖着就用辅助功能挪开）· docPoint（「点别处」挑文本编辑自己在最上面的一点）· 各节共用的动作（capture · 图片 · 输入法 use / spell · 搜狗探针 probe · section）
//           · 文本编辑的窗口（只关自己开的）· dialogSection（第十二节）· drag / moved（真鼠标拖：第七节和第十节共用）· sogouBeforeTab（30e：先切到搜狗再按 Tab 选事，第八节和 E2E_ONLY=topic 共用）
// [POS]: scripts/e2e/ 的第 2 片；只有定义，不跑任何动作
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
// MARK: - 观察

func files() -> Set<String> {
    let all = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
    return Set(all.filter { $0.pathExtension == "md" }.map { $0.pathComponents.suffix(2).joined(separator: "/") })   // 事/文件名
}
func read(_ relative: String) -> String {
    (try? String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)) ?? ""
}
func doneLine(_ relative: String) -> String {
    read(relative).components(separatedBy: "\n").first { $0.hasPrefix("done:") } ?? "(无 done 行)"
}
/// 输入条的窗口宽度：卡片 440 + 四周各 26 的留白（给卡片自己画的阴影留地方）。浮窗是别的宽度。
let barWidth = 492
/// Flodea 当前显示在屏幕上的窗口（屏幕坐标，左上为原点）。
func ourFrames() -> [CGRect] {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    return list.filter(isOurs).compactMap { ($0[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } }
}
/// 宽 barWidth = 输入条；浮窗最小 300×320；别的（贴到前台的提示是屏幕下方一个矮胶囊、快捷键表）都不算浮窗（1.7.1 起提示也是 Flodea 的窗口）。
func isPanel(_ frame: CGRect) -> Bool { Int(frame.width) != barWidth && frame.width >= 280 && frame.height >= 300 }
/// 各窗口的宽度，只用来打印证据。
func windows() -> [Int] { ourFrames().map { Int($0.width) } }
var barShown: Bool { ourFrames().contains { Int($0.width) == barWidth } }
var panelShown: Bool { ourFrames().contains(where: isPanel) }
func clipboard() -> String { NSPasteboard.general.string(forType: .string) ?? "" }

var failures = 0
func check(_ name: String, _ ok: Bool, _ evidence: String = "") {
    if !ok { failures += 1 }
    print("\(ok ? "✅ 通过" : "❌ 失败")  \(name)\(evidence.isEmpty ? "" : "\n        \(evidence.replacingOccurrences(of: "\n", with: "\n        "))")")
}
/// 环境原因做不了的检查：不算通过也不算失败，结尾单独列出来、写明原因。
var skipped: [String] = []
func skip(_ name: String, _ why: String) {
    skipped.append(name)
    print("⏭  跳过  \(name)\n        \(why)")
}
/// 做一个动作，返回它新增的文件。
func added(_ action: () -> Void) -> [String] {
    let before = files(); action(); pause(0.8)
    return files().subtracting(before).sorted()
}

// MARK: - 各节共用的动作

/// 开输入条 → 做一串动作 → 返回新增那一条的全文。
func capture(_ body: () -> Void) -> String {
    let new = added { pressCapture(); pause(1.2); body() }
    return new.count == 1 ? read(new[0]) : "新增了 \(new.count) 个文件：\(new)"
}
func setClipboard(_ plain: String, html: String? = nil) {
    let board = NSPasteboard.general
    board.clearContents()
    if let html { board.setString(html, forType: .html) }
    board.setString(plain, forType: .string)
}
/// 一张 4×4 的纯色 PNG，放进剪贴板，模拟「截图到剪贴板」。
func copyPicture() {
    let image = NSImage(size: NSSize(width: 4, height: 4))
    image.lockFocus(); NSColor.systemBlue.setFill(); NSRect(x: 0, y: 0, width: 4, height: 4).fill(); image.unlockFocus()
    let png = NSBitmapImageRep(data: image.tiffRepresentation!)!.representation(using: .png, properties: [:])!
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setData(png, forType: .png)
}
func attachments() -> [String] {
    (try? FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("_附件").path)) ?? []
}
func inputSources() -> [TISInputSource] { (TISCreateInputSourceList(nil, false).takeRetainedValue() as? [TISInputSource]) ?? [] }
func inputID(_ source: TISInputSource) -> String {
    guard let raw = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { return "" }
    return Unmanaged<CFString>.fromOpaque(raw).takeUnretainedValue() as String
}
let pinyin = inputSources().first { inputID($0).lowercased().contains("pinyin") }
let abc = inputSources().first { inputID($0) == "com.apple.keylayout.ABC" }
/// 切输入法并等它真的接管（第一次激活第三方输入法要一两秒，等不够字母会被当英文直接打进去）。
func use(_ input: TISInputSource) {
    TISSelectInputSource(input)
    for _ in 0..<20 where inputID(TISCopyCurrentKeyboardInputSource().takeRetainedValue()) != inputID(input) { pause(0.1) }
    pause(1.5)
}
/// 走真实输入法：按字母键组字，空格选第一个候选上屏。
func spell(_ keys: [CGKeyCode]) { for key in keys { press(key) }; pause(0.6); press(K.space); pause(0.8) }
let nihao: [CGKeyCode] = [45, 34, 4, 0, 31], shijie: [CGKeyCode] = [1, 4, 34, 38, 34, 14]
/// 正文里（frontmatter 之后）的图，按出现的先后。
func imageLinks(_ text: String) -> [String] {
    let regex = try! NSRegularExpression(pattern: #"!\[\]\(\.\./_附件/[^)]+\)"#)
    return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text).map { String(text[$0]) } }
}
/// 把正文里的每张图换成 ▣，好比较字和图的先后。
func shape(_ text: String) -> String {
    let body = text.components(separatedBy: "\n---\n").dropFirst().joined(separator: "\n---\n").trimmingCharacters(in: .whitespacesAndNewlines)
    return body.replacingOccurrences(of: #"!\[\]\(\.\./_附件/[^)]+\)"#, with: "▣", options: .regularExpression)
}
/// 开发版日志里「贴到前台」的行（只读）。
func pasteLog() -> [String] {
    let log = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Flodea Dev.log")
    return ((try? String(contentsOf: log, encoding: .utf8)) ?? "").components(separatedBy: "\n").filter { $0.contains("贴到前台") }
}
/// 某个 App 键盘所在的输入框里现在的字（只读的辅助功能查询）。图片附件是 U+FFFC。
func focusedText(_ pid: pid_t) -> String {
    var element: CFTypeRef?, value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(AXUIElementCreateApplication(pid), kAXFocusedUIElementAttribute as CFString, &element) == .success, let element else { return "<读不到>" }
    AXUIElementCopyAttributeValue(element as! AXUIElement, kAXValueAttribute as CFString, &value)
    return (value as? String) ?? "<读不到>"
}
func frontText() -> String { NSWorkspace.shared.frontmostApplication.map { focusedText($0.processIdentifier) } ?? "<读不到>" }
func visible(_ s: String) -> String { s.replacingOccurrences(of: "\u{FFFC}", with: "▣").replacingOccurrences(of: "\n", with: "⏎") }

/// 30e（1.9.0）：先切到搜狗、再按 Tab 选事打名字（30c 是按 Tab 之后才切）。输入框里先写带字母数字的字，
/// 输入条开着时切到搜狗，搜狗有时只接上一半，拼音直接上屏成字母：不修的版本上 27 次里 6 次。默认连做 8 次（E2E_TOPIC_TRIES 可改），有一次不是「你好」就算红；每次从 ABC 开始、新开输入条。
func sogouBeforeTab() {
    guard let pinyin, let abc else { skip("30e 先切到搜狗再按 Tab 选事", "没有启用拼音输入法"); return }
    var got: [String] = []
    let tries = Int(env["E2E_TOPIC_TRIES"] ?? "") ?? 8
    for i in 1...tries {
        use(abc)
        let new = added {
            pressCapture(); pause(1.2); type("先切再选\(i)")
            use(pinyin); press(K.tab); pause(0.4); spell(nihao)
            use(abc); press(K.ret); press(K.ret)
        }
        got.append(new.first?.components(separatedBy: "/").first ?? "（没有新条目）")
        if barShown { press(K.esc); pause(0.5) }
    }
    check("30e 先切到搜狗再按 Tab 选事打名字（连做 \(tries) 次）：每次都记到「你好」", got.allSatisfy { $0 == "你好" }, "\(tries) 次记到的事：\(got)")
    TISSelectInputSource(originalInput)
}

/// 搜狗探针：开输入条、用拼音输入法打 nihao␣、读输入框，再全选删掉、Esc 收起（不记下、不留草稿）。只记录，不算进通过 / 失败。
var probes: [(label: String, got: String)] = []
func probe(_ label: String) {
    guard env["E2E_PROBE"] != "0", let pinyin else { return }
    let before = files()
    pressCapture(); pause(1.2)
    guard barShown else { probes.append((label, "输入条没出来")); print("🔎 探针 \(label)：输入条没出来"); return }
    use(pinyin); spell(nihao)
    let got = focusedText(appPID())
    TISSelectInputSource(originalInput); pause(0.5)
    press(K.a, cmd: true); press(K.delete); press(K.esc); pause(0.6)
    probes.append((label, got))
    print("🔎 探针 \(label)：输入框里「\(visible(got))」\(got.contains("你好") ? " → 中文" : " → ⚠️ 不是「你好」")\(files() == before ? "" : " · ⚠️ 多了条目")")
}
/// 一节开始：先给上一节做探针，再等键盘鼠标空闲满 20 秒。
var currentSection = ""
func section(_ name: String) {
    if !currentSection.isEmpty { probe("「\(currentSection)」之后") }
    waitIdle(Double(env["E2E_IDLE_SECTION"] ?? "") ?? 20, name)
    if panelShown { keepClear(isPanel, "浮窗") }
    if barShown { keepClear({ Int($0.width) == barWidth }, "输入条") }
    currentSection = name
    print("\n== \(name) ==")
}

// MARK: - 开发版的窗口摆到没被盖住的地方
// 别的程序常驻的浮动小窗（日程面板、行情小窗一类）浮在屏幕右边，层级比浮窗高，盖住了浮窗的顶栏（1.7.3、1.8.0 两次实测被它挡住）。
// 只读地看窗口列表，自己的窗口被盖着就用辅助功能把它挪开（设位置，不发按键、不点）；挪到哪都被盖着才停下。安全阀照旧：每次点之前核对那一点最上面是不是开发版。

func screenArea() -> CGRect {
    guard let main = NSScreen.screens.first else { return .zero }
    let visible = (NSScreen.main ?? main).visibleFrame                         // 换成左上为原点的屏幕坐标，和窗口列表一致
    return CGRect(x: visible.minX, y: main.frame.maxY - visible.maxY, width: visible.width, height: visible.height)
}
/// 窗口列表里排在这个窗口前面（更靠上）、又和这个矩形相交的别人的窗口。
func coverers(of rect: CGRect, above number: Int) -> [String] {
    var names: [String] = []
    for window in CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? [] {
        if (window[kCGWindowNumber as String] as? Int) == number { break }        // 从前往后排：到它自己为止，前面的才盖得住它
        guard !isOurs(window), (window[kCGWindowAlpha as String] as? Double ?? 1) > 0, !passThrough(window),
              let r = (window[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }), r.intersects(rect) else { continue }
        names.append(window[kCGWindowOwnerName as String] as? String ?? "?")
    }
    return names
}
func afterShow(_ shown: () -> Bool, _ isTarget: (CGRect) -> Bool, _ name: String) {
    for _ in 0..<12 where !shown() { pause(0.1) }
    if shown() { pause(0.2); keepClear(isTarget, name) }
}
/// 开发版的这个窗口被盖着：原地不行，就在同一高度从右往左找，再换高度找，挪到第一处谁都盖不着的地方。
func keepClear(_ isTarget: (CGRect) -> Bool, _ name: String) {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    guard let mine = list.first(where: { isOurs($0) && ((($0[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) }).map(isTarget) ?? false) }),
          let number = mine[kCGWindowNumber as String] as? Int,
          let frame = (mine[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }) else { return }
    let over = coverers(of: frame, above: number)
    guard !over.isEmpty else { return }
    let area = screenArea()
    let rows = [frame.minY] + Array(stride(from: area.minY + 8, through: max(area.minY + 8, area.maxY - frame.height), by: 40))
    let columns = Array(stride(from: area.maxX - frame.width - 8, through: area.minX + 8, by: -20))
    guard let spot = rows.lazy.flatMap({ y in columns.map { CGPoint(x: $0, y: y) } })
            .first(where: { coverers(of: CGRect(origin: $0, size: frame.size), above: number).isEmpty }) else {
        stop("开发版的\(name)被 \(over) 盖着，屏幕上找不到一处谁都盖不着的地方")
    }
    for window in axAttribute(AXUIElementCreateApplication(appPID()), kAXWindowsAttribute) as? [AXUIElement] ?? [] {
        var origin = CGPoint.zero, size = CGSize.zero
        if let v = axAttribute(window, kAXPositionAttribute) { AXValueGetValue(v as! AXValue, .cgPoint, &origin) }
        if let v = axAttribute(window, kAXSizeAttribute) { AXValueGetValue(v as! AXValue, .cgSize, &size) }
        guard abs(origin.x - frame.minX) < 2, abs(origin.y - frame.minY) < 2, abs(size.width - frame.width) < 2 else { continue }
        var target = spot
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &target)!)
        pause(0.3)
        print("（开发版的\(name)被 \(over) 盖着：从 (\(Int(frame.minX)), \(Int(frame.minY))) 挪到 (\(Int(spot.x)), \(Int(spot.y)))）")
        return
    }
    stop("开发版的\(name)被 \(over) 盖着，辅助功能里找不到它的窗口，挪不开")
}
/// 「点别处」：前台 App（文本编辑）窗口里一处最上面就是它自己的点。开发版的窗口挪过来以后，原来固定的那一点可能正好在浮窗底下。
func docPoint() -> CGPoint {
    let doc = frontWindow().frame, front = NSWorkspace.shared.frontmostApplication?.processIdentifier
    for fy in [0.5, 0.35, 0.65, 0.8] {
        for fx in stride(from: 0.1, through: 0.9, by: 0.1) {
            let point = CGPoint(x: doc.minX + doc.width * fx, y: doc.minY + doc.height * fy)
            if topOwner(at: point) == front { return point }
        }
    }
    let windows = (CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []).prefix(12).map { w -> String in
        let r = (w[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } ?? .zero
        return "\(w[kCGWindowOwnerName as String] as? String ?? "?") 层 \(w[kCGWindowLayer as String] as? Int ?? 0) (\(Int(r.minX)), \(Int(r.minY)), \(Int(r.width))×\(Int(r.height)))"
    }
    stop("文本编辑的窗口整个被别的窗口盖着，找不到能「点别处」的地方（文本编辑窗口 \(doc.integral)；最上面的窗口：\(windows.joined(separator: " ｜ "))）")
}

/// 前台 App 的焦点窗口（辅助功能元素，用来事后只关这一个）。
func focusedWindow() -> AXUIElement? {
    guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
    var window: CFTypeRef?
    guard AXUIElementCopyAttributeValue(AXUIElementCreateApplication(app.processIdentifier), kAXFocusedWindowAttribute as CFString, &window) == .success, let window else { return nil }
    return (window as! AXUIElement)
}
/// 文稿窗口里正文的字（第一个文本区）。
func windowText(_ window: AXUIElement) -> String {
    func find(_ e: AXUIElement, _ d: Int) -> AXUIElement? {
        if (axAttribute(e, kAXRoleAttribute) as? String) == kAXTextAreaRole { return e }
        guard d < 8 else { return nil }
        for c in axAttribute(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] { if let h = find(c, d + 1) { return h } }
        return nil
    }
    return find(window, 0).flatMap { axAttribute($0, kAXValueAttribute) as? String } ?? "<读不到>"
}
func hasSheet(_ window: AXUIElement) -> Bool {
    (axAttribute(window, kAXChildrenAttribute) as? [AXUIElement] ?? []).contains { (axAttribute($0, kAXRoleAttribute) as? String) == kAXSheetRole }
}
/// 在这个窗口挂着的表单上按名字是这些之一的按钮（辅助功能的按下，不发按键）。返回按下的那个的名字。
@discardableResult
func pressSheetButton(_ window: AXUIElement, _ titles: [String]) -> String? {
    for sheet in axAttribute(window, kAXChildrenAttribute) as? [AXUIElement] ?? [] where (axAttribute(sheet, kAXRoleAttribute) as? String) == kAXSheetRole {
        func walk(_ e: AXUIElement, _ d: Int) -> AXUIElement? {
            if (axAttribute(e, kAXRoleAttribute) as? String) == kAXButtonRole, titles.contains(axAttribute(e, kAXTitleAttribute) as? String ?? "") { return e }
            guard d < 8 else { return nil }
            for c in axAttribute(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] { if let h = walk(c, d + 1) { return h } }
            return nil
        }
        if let button = walk(sheet, 0) {
            AXUIElementPerformAction(button, kAXPressAction as CFString); pause(0.8)
            return titles.first { $0 == (axAttribute(button, kAXTitleAttribute) as? String) } ?? "?"
        }
    }
    return nil
}
/// 只关自己开的这个文稿窗口，不存：挂着的表单先按「取消」，再按窗口的关闭按钮，问存不存就按「不存储」。
func closeWithoutSaving(_ window: AXUIElement, _ name: String) {
    if hasSheet(window) { pressSheetButton(window, ["取消", "Cancel"]) }
    guard let close = axAttribute(window, kAXCloseButtonAttribute) else { print("（「\(name)」没找到关闭按钮，没关）"); return }
    AXUIElementPerformAction(close as! AXUIElement, kAXPressAction as CFString); pause(0.9)
    let answer = hasSheet(window) ? pressSheetButton(window, ["不存储", "删除", "Don't Save", "Delete"]) : nil
    print("（已关自己开的「\(name)」\(answer.map { "，按了「\($0)」" } ?? "")）")
}
func textEditWindows() -> [AXUIElement] {
    guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.TextEdit").first else { return [] }
    return axAttribute(AXUIElementCreateApplication(app.processIdentifier), kAXWindowsAttribute) as? [AXUIElement] ?? []
}
/// 文本编辑里标题以这些开头的窗口（只认我们自己建的样例文件名）。
func ownTextEditWindows(_ prefixes: [String]) -> [AXUIElement] {
    textEditWindows().filter { w in prefixes.contains { ((axAttribute(w, kAXTitleAttribute) as? String) ?? "").hasPrefix($0) } }
}
/// 开发版屏幕下方那条提示（矮窗口）上现在写的字。
func tipText() -> String {
    var texts: [String] = []
    func walk(_ e: AXUIElement, _ d: Int) {
        for name in [kAXValueAttribute, kAXDescriptionAttribute, kAXTitleAttribute] {
            if let s = axAttribute(e, name) as? String, !s.isEmpty, !texts.contains(s) { texts.append(s) }
        }
        guard d < 20 else { return }
        for c in axAttribute(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] { walk(c, d + 1) }
    }
    for w in axAttribute(AXUIElementCreateApplication(appPID()), kAXWindowsAttribute) as? [AXUIElement] ?? [] {
        var size = CGSize.zero
        if let v = axAttribute(w, kAXSizeAttribute) { AXValueGetValue(v as! AXValue, .cgSize, &size) }
        if size.height > 0, size.height < 80 { walk(w, 0) }
    }
    return texts.joined(separator: " | ")
}

/// 第十二节：贴到前台时目标弹出对话框（1.7.3）。自己建一个 .rtf 文稿，贴进第一张图时文本编辑会弹「将此文稿转换成RTFD格式吗？」：
/// 应停在第 2 段（后面不贴）、回执说停在第 2 段且原因是对话框、剪贴板还是贴之前那样。E2E_DIALOG_PROOF=1 换成不弹对话框的 .rtfd，这一项应当红。
func dialogSection() {
    let proof = env["E2E_DIALOG_PROOF"] == "1"
    let made = capture {
        type("对话框甲"); copyPicture(); press(K.v, cmd: true); pause(0.5)
        type("对话框乙"); copyPicture(); press(K.v, cmd: true); pause(0.5)
        type("对话框丙"); press(K.ret)
    }
    guard shape(made) == "对话框甲▣对话框乙▣对话框丙" else { check("35g 准备：记一条「字 图 字 图 字」", false, made); return }
    let target = sample.deletingLastPathComponent().appendingPathComponent(proof ? "e2e-dialog-proof.rtfd" : "e2e-dialog.rtf")
    try? FileManager.default.removeItem(at: target)
    if proof {
        let empty = NSAttributedString(string: "")
        try? empty.fileWrapper(from: NSRange(location: 0, length: 0), documentAttributes: [.documentType: NSAttributedString.DocumentType.rtfd])
            .write(to: target, options: .atomic, originalContentsURL: nil)
    } else {
        try? #"{\rtf1\ansi\deff0{\fonttbl{\f0 Helvetica;}}\f0\fs28 RTF sample.\par}"#.write(to: target, atomically: true, encoding: .utf8)
    }
    guard bringToFront("TextEdit", opening: target, bundle: "com.apple.TextEdit") else { check("35g 准备：文本编辑打开 \(target.lastPathComponent)", false); return }
    for _ in 0..<15 where !frontWindow().title.hasPrefix("e2e-dialog") { pause(0.2) }
    guard frontWindow().title.hasPrefix("e2e-dialog"), let window = focusedWindow() else {
        check("35g 准备：\(target.lastPathComponent) 到了前台", false, "前台窗口「\(frontWindow().title)」"); return
    }
    defer { closeWithoutSaving(window, target.lastPathComponent) }
    // 浮窗里点第一张卡片（刚记的这一条）→ ⌥↩ 备好
    pressPanel(); pause(0.8)
    let pf = panelFrame()
    guard pf != .zero else { check("35g 准备：浮窗出来", false); return }
    click(CGPoint(x: pf.minX + 200, y: pf.minY + 116))
    let logArm = pasteLog().count
    press(K.ret, opt: true); pause(1.0)
    let armLog = Array(pasteLog().dropFirst(logArm))
    guard armLog.contains(where: { $0.contains("备好 1 条") }), !panelShown, frontWindow().title.hasPrefix("e2e-dialog") else {
        check("35g 准备：浮窗里 ⌥↩ 备好、回到文稿", false, "日志 \(armLog) · 浮窗还在 \(panelShown) · 前台窗口「\(frontWindow().title)」"); return
    }
    // 剪贴板里放一样认得出的东西，贴完核对它还在、类型也没变
    let sentinel = "Flodea e2e 剪贴板哨兵 \(UUID().uuidString)"
    setClipboard(sentinel)
    let typesBefore = NSPasteboard.general.types ?? []
    let logPaste = pasteLog().count
    press(K.ret, opt: true)
    var result: [String] = [], tips: [String] = []
    for _ in 0..<80 {                                            // 按下后一个键都不发，最多等 12 秒；边等边记提示上的字（回执 2.6 秒后收起）
        pause(0.15)
        let tip = tipText()
        if !tip.isEmpty, !tips.contains(tip) { tips.append(tip) }
        result = Array(pasteLog().dropFirst(logPaste))
        if result.contains(where: { $0.contains(" 段 · ") }), tips.contains(where: { $0.contains("贴到第") || $0.contains("已贴到") }) { break }
    }
    pause(0.8)
    markOwn()                                                    // Flodea 自己发的 ⌘V 也让系统空闲计时清零：算作我们这边的
    let inDoc = windowText(window)
    let typesAfter = NSPasteboard.general.types ?? []
    let stoppedAt2 = result.contains { $0.contains("stopped(step: 2,") && $0.contains("dialog") }
    let receipt = tips.contains { $0.contains("贴到第 2 段") && $0.contains("对话框") }
    let docOK = inDoc.contains("对话框甲[图 1]") && !inDoc.contains("对话框乙")
    let clipOK = clipboard() == sentinel && typesAfter == typesBefore
    check("35g 贴到前台时目标弹出对话框（.rtf 贴进图 1 弹「转换成 RTFD」）：停在第 2 段、后面没贴，回执说停在第 2 段是因为对话框，剪贴板和贴之前一样\(proof ? "（反证：目标换成不弹对话框的 .rtfd，这一项应当红）" : "")",
          stoppedAt2 && receipt && docOK && clipOK && hasSheet(window),
          "日志：\(result)\n提示：\(tips)\n文稿「\(visible(inDoc))」 · 挂着对话框：\(hasSheet(window))\n剪贴板是哨兵：\(clipboard() == sentinel) · 类型 \(typesBefore.map(\.rawValue)) → \(typesAfter.map(\.rawValue))")
}
// MARK: - 真鼠标拖（第十节和卡片那一节共用）

/// 这个点上最上面的是不是 Flodea 的窗口（拖之前核对，不往别的窗口上按）。
func oursOnTop(_ point: CGPoint) -> Bool {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    let top = list.first { window in
        guard (window[kCGWindowAlpha as String] as? Double ?? 1) > 0, !passThrough(window),
              let rect = (window[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }) else { return false }
        return rect.contains(point)
    }
    return top.map(isOurs) ?? false
}
/// 真鼠标按下、分十步拖过去、松开。
func drag(from start: CGPoint, by delta: CGVector) -> Bool {
    guard oursOnTop(start) else { return false }
    ensureFront()
    CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: start, mouseButton: .left)?.post(tap: .cghidEventTap); markOwn(); pause(0.15)
    ensureFront()
    CGEvent(mouseEventSource: source, mouseType: .leftMouseDown, mouseCursorPosition: start, mouseButton: .left)?.post(tap: .cghidEventTap); markOwn(); pause(0.15)
    var end = start
    for i in 1...10 {
        end = CGPoint(x: start.x + delta.dx * CGFloat(i) / 10, y: start.y + delta.dy * CGFloat(i) / 10)
        ensureFront()
        CGEvent(mouseEventSource: source, mouseType: .leftMouseDragged, mouseCursorPosition: end, mouseButton: .left)?.post(tap: .cghidEventTap); markOwn(); pause(0.04)
    }
    CGEvent(mouseEventSource: source, mouseType: .leftMouseUp, mouseCursorPosition: end, mouseButton: .left)?.post(tap: .cghidEventTap); markOwn()
    pause(0.6)
    return true
}
func moved(_ a: CGRect, _ b: CGRect) -> String { "(\(Int(b.minX - a.minX)), \(Int(b.minY - a.minY)))" }
