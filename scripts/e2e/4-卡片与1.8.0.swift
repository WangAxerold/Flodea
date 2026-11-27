// [INPUT]: 1-安全与按键（click · press · rightClick · type · ensureFront · source）· 2-观察与共用（check · files · read · doneLine · doneMap · changed · hasControl · topButtonFrame · contextMenu · drag · bringToFront · use · spell）
// [OUTPUT]: cardSections()：第七节「分组和筛选的悬浮卡片」（33a–33n：真鼠标点按钮开关、点外面收起、开着一张点另一个换过去、↑↓←→ ↩ 空格 Esc、选完不收、
//           点开前后列表不动、卡片里滚动不带动列表、开着卡片拖浮窗和改大小）+ 第七节之二「1.8.0」（37a–37i：勾掉后排到最后 · ⌘Z 只撤回最近一次 ·
//           搜索框里 ⌘Z 撤回打的字 · ⌘E 归档后在「已归档」里放回 · 设置里关掉「用过的排到最后」浮窗立刻跟着变 · 卡片里用搜狗给固定入口起名 ·
//           钉住时点别的 App 卡片收起 · 钉住着打开输入条来回点图钉位置不跳）
// [POS]: scripts/e2e/ 的第 4 片（e2e.sh 按文件名顺序拼成一份再跑）；整份跑时在第六节之后，E2E_ONLY=popover 只跑这两节
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
extension K { static let nine: CGKeyCode = 25 }
/// 开发版的「记一条并钉住」：⌃⇧⌘9（正式版是 ⇧⌘9，不碰）。
func pressCapturePinned() { press(K.nine, cmd: true, shift: true, ctrl: true) }

// MARK: - 按标签找控件、读控件上的字

/// Flodea 所有窗口里满足条件的辅助功能元素。
func elements(_ match: (AXUIElement) -> Bool) -> [AXUIElement] {
    var hits: [AXUIElement] = []
    func walk(_ e: AXUIElement, _ depth: Int) {
        if match(e) { hits.append(e) }
        guard depth < 20 else { return }
        for child in axAttribute(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] { walk(child, depth + 1) }
    }
    for window in axAttribute(AXUIElementCreateApplication(appPID()), kAXWindowsAttribute) as? [AXUIElement] ?? [] { walk(window, 0) }
    return hits
}
func axLabel(_ e: AXUIElement) -> String {
    let description = axAttribute(e, kAXDescriptionAttribute) as? String ?? ""
    return description.isEmpty ? (axAttribute(e, kAXTitleAttribute) as? String ?? "") : description
}
func axRole(_ e: AXUIElement) -> String { axAttribute(e, kAXRoleAttribute) as? String ?? "" }
func axFrame(_ e: AXUIElement) -> CGRect {
    var origin = CGPoint.zero, size = CGSize.zero
    if let v = axAttribute(e, kAXPositionAttribute) { AXValueGetValue(v as! AXValue, .cgPoint, &origin) }
    if let v = axAttribute(e, kAXSizeAttribute) { AXValueGetValue(v as! AXValue, .cgSize, &size) }
    return CGRect(origin: origin, size: size)
}
/// 无障碍标签正好是 label 的按钮，在屏幕上的位置，从上往下。
func buttonFrames(_ label: String) -> [CGRect] {
    elements { axRole($0) == kAXButtonRole && axLabel($0) == label }.map(axFrame).filter { $0.width > 0 }.sorted { $0.minY < $1.minY }
}
/// 真鼠标点这个按钮的正中（最上面那个）。找不到就不点，返回 false。
/// 真鼠标点顶栏的筛选按钮：有条件在生效时它的读屏名字是「筛选：N 项在生效」，按开头认。
func clickFilter() -> Bool {
    guard let frame = elements({ axRole($0) == kAXButtonRole && (axLabel($0) == "筛选" || axLabel($0).hasPrefix("筛选：")) }).map(axFrame).first(where: { $0.width > 0 }) else { return false }
    click(CGPoint(x: frame.midX, y: frame.midY))
    return true
}
func clickButton(_ label: String) -> Bool {
    guard let frame = buttonFrames(label).first else { return false }
    click(CGPoint(x: frame.midX, y: frame.midY))
    return true
}
/// 界面上有没有哪段字（标签、标题或值）包含 text。
func shows(_ text: String) -> Bool {
    !elements { e in [kAXDescriptionAttribute, kAXTitleAttribute, kAXValueAttribute].contains { (axAttribute(e, $0) as? String)?.contains(text) == true } }.isEmpty
}
/// 顶栏分组按钮现在的读屏名字，如「分组和排序：不分组，新的在前」。
func layoutName() -> String { elements { axRole($0) == kAXButtonRole && axLabel($0).hasPrefix("分组和排序：") }.first.map(axLabel) ?? "" }
/// 浮窗搜索框里的字。
func searchText() -> String {
    let panel = panelFrame()
    return elements { axRole($0) == kAXTextFieldRole && panel.contains(axFrame($0).origin) }.first.flatMap { axAttribute($0, kAXValueAttribute) as? String } ?? "<读不到>"
}
/// 开发版这次实测用的偏好域里存着的固定入口名字（只读：defaults export）。
func savedViews() -> [String] {
    let reader = Process(), pipe = Pipe()
    reader.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
    reader.arguments = ["export", "com.axe.flodea.e2e", "-"]
    reader.standardOutput = pipe; reader.standardError = Pipe()
    try? reader.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    reader.waitUntilExit()
    guard let plist = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any], let blob = plist["views"] as? Data,
          let list = (try? JSONSerialization.jsonObject(with: blob)) as? [[String: Any]] else { return [] }
    return list.compactMap { $0["name"] as? String }
}
/// 列表第一张卡片上点了只选中它的地方：最下面一行圆圈右边、来历文字之后的空处（不是标签、引用、图片这些点了会跳走的字，也不是右端的「…」）。
func firstCardBlank() -> CGPoint? {
    let pf = panelFrame()
    guard let circle = topButtonFrame(["勾掉", "取消勾选"]), pf.contains(CGPoint(x: circle.midX, y: circle.midY)) else { return nil }
    return CGPoint(x: min(circle.maxX + 230, pf.maxX - 80), y: circle.midY)
}
/// 有一张卡片开着（分组卡片里有「按日期」，筛选卡片里有「已归档」）。没开着时按 Esc 会把整个浮窗收起，所以先看再按。
func cardOpen() -> Bool { !buttonFrames("按日期").isEmpty || !buttonFrames("已归档").isEmpty }
func closeCard() { if cardOpen() { press(K.esc); pause(0.4) } }
/// 失败时留证据：只截开发版自己的窗口（浮窗或输入条），存到这次的临时目录。
func snap(_ name: String) {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    for (i, window) in list.filter(isOurs).enumerated() {
        guard let id = window[kCGWindowNumber as String] as? Int,
              let rect = (window[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }), rect.height > 100 else { continue }
        let out = sample.deletingLastPathComponent().appendingPathComponent("证据-\(name)-\(i).png").path
        let shot = Process(); shot.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); shot.arguments = ["-x", "-o", "-l\(id)", out]
        try? shot.run(); shot.waitUntilExit()
        print("（截了开发版的窗口：\(out)）")
    }
}
/// 拖下沿把浮窗改到这么高：系统吃掉开头一小段拖动，差多少再拖一次，最多三次。下沿被别的窗口盖着就不拖。
func resizePanel(toHeight height: CGFloat) {
    for _ in 0..<3 {
        let p = panelFrame()
        guard abs(p.height - height) > 1, oursOnTop(CGPoint(x: p.midX, y: p.maxY - 2)) else { return }
        _ = drag(from: CGPoint(x: p.midX, y: p.maxY - 2), by: CGVector(dx: 0, dy: height - p.height))
    }
}
/// 按住顶栏上边的留白把浮窗挪到这个位置，差多少再挪一次，最多三次。
func movePanel(to origin: CGPoint) {
    for _ in 0..<3 {
        let p = panelFrame()
        guard abs(p.minX - origin.x) > 0.5 || abs(p.minY - origin.y) > 0.5 else { return }
        _ = drag(from: CGPoint(x: p.midX, y: p.minY + 5), by: CGVector(dx: origin.x - p.minX, dy: origin.y - p.minY))
    }
}
func isDone(_ file: String) -> Bool { doneLine(file).count > "done:".count + 1 }
func isArchived(_ file: String) -> Bool { read(file).contains("\narchived: ") }
/// 在这一点上滚动（像触控板往下推：内容往上走）。滚之前核对这一点上最上面的是开发版的窗口。
func scroll(at point: CGPoint, by dy: Int32) {
    ensureFront(); ensureTarget(point)
    CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap); markOwn(); pause(0.2)
    for _ in 0..<6 {
        ensureFront()
        CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 1, wheel1: dy, wheel2: 0, wheel3: 0)?.post(tap: .cghidEventTap)
        markOwn(); pause(0.06)
    }
    pause(0.6)
}

// MARK: - 设置窗口（菜单栏图标 › 设置…，全程用辅助功能按，不发按键）

func settingsWindow() -> AXUIElement? {
    (axAttribute(AXUIElementCreateApplication(appPID()), kAXWindowsAttribute) as? [AXUIElement] ?? []).first { window in
        var found = false
        func walk(_ e: AXUIElement, _ d: Int) {
            if found { return }
            if [kAXDescriptionAttribute, kAXTitleAttribute, kAXValueAttribute].contains(where: { (axAttribute(e, $0) as? String)?.contains("用过的排到最后") == true }) { found = true; return }
            guard d < 20 else { return }
            for c in axAttribute(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] { walk(c, d + 1) }
        }
        walk(window, 0)
        return found
    }
}
/// 开发版菜单栏图标在屏幕上的位置（它自己的那个小窗口，层级是状态栏）。
func statusItemFrame() -> CGRect? {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    return list.filter { isOurs($0) && ($0[kCGWindowLayer as String] as? Int) == Int(CGWindowLevelForKey(.statusWindow)) }
        .compactMap { ($0[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } }
        .first { $0.height < 60 }
}
/// 菜单栏图标 › 设置…：先试辅助功能直接按图标；这台机器上辅助功能拿不到菜单栏图标（1.6.1 实测）时，真鼠标点图标、再按辅助功能选「设置…」。
func openSettings() -> Bool {
    let app = AXUIElementCreateApplication(appPID())
    if let extras = axAttribute(app, kAXExtrasMenuBarAttribute),
       let item = (axAttribute(extras as! AXUIElement, kAXChildrenAttribute) as? [AXUIElement])?.first {
        AXUIElementPerformAction(item, kAXPressAction as CFString); pause(0.8)
    } else if let icon = statusItemFrame() {
        click(CGPoint(x: icon.midX, y: icon.midY))
    } else {
        print("（找不到开发版的菜单栏图标）"); return false
    }
    let menu = contextMenu(press: "设置…")
    if !menu.pressed { press(K.esc); print("（菜单里没按到「设置…」：\(menu.items)）"); return false }
    pause(1.5)
    return settingsWindow() != nil
}
/// 设置窗口里那个开关现在是开还是关（读屏的值「开」/「关」），按一下就是换一下。
func settingSwitch() -> AXUIElement? {
    guard let window = settingsWindow() else { return nil }
    var hit: AXUIElement?
    func walk(_ e: AXUIElement, _ d: Int) {
        if hit != nil { return }
        if [kAXButtonRole, kAXCheckBoxRole].contains(axRole(e)), axLabel(e).contains("用过的排到最后") { hit = e; return }
        guard d < 20 else { return }
        for c in axAttribute(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] { walk(c, d + 1) }
    }
    walk(window, 0)
    return hit
}
func closeSettings() {
    guard let window = settingsWindow() else { return }
    if let close = axAttribute(window, kAXCloseButtonAttribute) {
        AXUIElementPerformAction(close as! AXUIElement, kAXPressAction as CFString); pause(0.6)
    }
    if settingsWindow() != nil, NSWorkspace.shared.frontmostApplication?.bundleIdentifier == appID {
        let was = expectedFront
        expectedFront = appID                                   // 设置窗口在前台：Esc 只发给它（它收到 Esc 就关）
        press(K.esc); pause(0.6)
        expectedFront = was
    }
}

// MARK: - 第七节：两张卡片

func popoverSection() {
    // 准备：多建十四件事（只写进这次的临时数据目录），筛选卡片在矮浮窗里放不下、要在卡片里滚；「卡片滚动1」有两条，第七节之二用
    for i in 1...14 {
        let dir = root.appendingPathComponent("卡片滚动\(i)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for minute in i == 1 ? ["00", "30"] : ["00"] {
            let hour = String(format: "%02d", i)
            try? "---\ncreated: 2026-11-01 \(hour):\(minute):00\ndone:\n---\n\n滚动用的第 \(i) 件事 \(minute)\n"
                .write(to: dir.appendingPathComponent("20261101-\(hour)\(minute)00-000.md"), atomically: true, encoding: .utf8)
        }
    }
    pause(1.5)
    press(K.right)                                              // 样例文档里不留选区
    pressPanel(); pause(0.8)
    guard panelShown else { check("33 准备：浮窗出来", false, "Flodea 窗口 \(windows())"); return }
    let base = doneMap()
    let topBefore = topButtonFrame(["勾掉", "取消勾选"])
    let hiddenBefore = !hasControl("已归档") && !hasControl("近 7 天")
    let filterOpened = clickFilter()
    let inCard = ["已归档", "近 7 天", "带图"].filter(hasControl)
    check("33a 真鼠标点「筛选」：卡片弹出，状态 · 时间 · 类型都在", hiddenBefore && filterOpened && inCard.count == 3,
          "点之前没有：\(hiddenBefore) · 点到了：\(filterOpened) · 找到 \(inCard)")
    let topOpen = topButtonFrame(["勾掉", "取消勾选"])
    check("33b 卡片开着时列表第一条一个像素都没动", topBefore != nil && topBefore == topOpen, "之前 \(String(describing: topBefore)) · 之后 \(String(describing: topOpen))")
    _ = clickFilter()
    check("33c 再点一次「筛选」：卡片收起", !hasControl("已归档"), "")
    let layoutOpened = clickButton("分组和排序：不分组，新的在前")
    check("33d 点分组按钮：卡片里有四种分组和两种排序", layoutOpened && ["按事", "按日期", "按标签", "旧的在前"].allSatisfy(hasControl), "点到了：\(layoutOpened)")
    _ = clickFilter()
    check("33e 分组卡片开着时点「筛选」：直接换成筛选卡片，同一时间只开一张", hasControl("已归档") && !hasControl("按日期"), "")
    let pf = panelFrame()
    // 卡片下面、列表上：挑一处浮窗真在最上面的点（别的程序的悬浮小窗可能盖着浮窗下半截，那里不点）
    let outside = [pf.maxY - 40, pf.maxY - 120, pf.maxY - 200].map { CGPoint(x: pf.midX, y: $0) }.first(where: oursOnTop)
    if let outside { click(outside) }
    check("33f 点卡片外面（列表上）：卡片收起，浮窗还在，没有条目被点中改掉", outside != nil && !hasControl("已归档") && panelShown && changed(since: base).isEmpty,
          "点的地方 \(outside.map { "\($0)" } ?? "列表上没有一处浮窗在最上面") · 改了 \(changed(since: base))")

    // 键盘：卡片开着时方向键在卡片里走，↩ / 空格选，选完不收，Esc 只收卡片
    _ = clickButton(layoutName())
    press(K.down); press(K.down); press(K.ret); pause(0.4)
    check("33g 卡片开着时 ↓↓ ↩：选中「按事」立刻生效，卡片不收，列表里的条目没动", layoutName() == "分组和排序：按事，新的在前" && hasControl("按日期") && changed(since: base).isEmpty,
          "分组按钮：「\(layoutName())」 · 卡片还在：\(hasControl("按日期")) · 改了 \(changed(since: base))")
    for _ in 0..<4 { press(K.right) }
    press(K.space); pause(0.4)
    check("33h → 走到「旧的在前」按空格：排序换了，卡片不收，空格没有勾掉列表里的条目", layoutName() == "分组和排序：按事，旧的在前" && hasControl("按日期") && changed(since: base).isEmpty,
          "分组按钮：「\(layoutName())」 · 改了 \(changed(since: base))")
    press(K.esc); pause(0.4)
    check("33i Esc：只收卡片，浮窗还在", !hasControl("按日期") && panelShown, "")
    _ = clickButton(layoutName())
    press(K.up); press(K.up); press(K.ret)                      // 重开从头算：↑ 第一下落在最后一项「旧的在前」，再 ↑ 是「新的在前」
    for _ in 0..<4 { press(K.left) }
    press(K.space); pause(0.4)
    check("33j 重开后 ↑ 第一下落在最后一项、← 往回走：换回「不分组，新的在前」", layoutName() == "分组和排序：不分组，新的在前", "分组按钮：「\(layoutName())」")
    let byMouse = clickButton("按事")
    check("33k 鼠标点分段里的「按事」：立刻生效，卡片不收", byMouse && layoutName() == "分组和排序：按事，新的在前" && hasControl("按日期"), "分组按钮：「\(layoutName())」")
    _ = clickButton("不分组")
    closeCard()

    // 开着卡片改大小、在卡片里滚、拖浮窗
    _ = clickFilter()
    let origin = panelFrame()
    var p0 = origin
    if !oursOnTop(CGPoint(x: p0.midX, y: p0.maxY - 2)) {       // 浮窗下沿被别的程序的窗口盖着：先按住顶栏往上挪开，测完挪回来
        _ = drag(from: CGPoint(x: p0.midX, y: p0.minY + 5), by: CGVector(dx: 0, dy: -min(p0.minY - 40, 160)))
        p0 = panelFrame()
        print("（浮窗下沿被别的窗口盖着，先往上挪了 \(Int(origin.minY - p0.minY)) 点）")
    }
    resizePanel(toHeight: 340)                                  // 下沿往上拖，浮窗变矮
    let p1 = panelFrame()
    let archivedTop = buttonFrames("已归档").first
    check("33l 开着卡片真鼠标拖浮窗下沿改矮：浮窗变矮、没挪，卡片还开着、没出浮窗",
          p1.height < p0.height - 100 && abs(p1.minY - p0.minY) < 2 && archivedTop.map { p1.contains($0) } == true,
          "浮窗 \(Int(p0.height)) → \(Int(p1.height)) 高 · 挪了 \(moved(p0, p1)) · 「已归档」\(archivedTop.map { "\($0)" } ?? "没找到")")
    let listTop = topButtonFrame(["勾掉", "取消勾选"])
    if let archivedTop { scroll(at: CGPoint(x: archivedTop.midX, y: archivedTop.maxY + 60), by: -60) }
    let archivedAfter = buttonFrames("已归档").first
    let listAfter = topButtonFrame(["勾掉", "取消勾选"])
    if archivedAfter?.minY == archivedTop?.minY { snap("33m-卡片没滚") }
    check("33m 在卡片里滚：卡片里的内容往上走，后面的列表一个像素都没动",
          archivedTop != nil && archivedAfter != nil && archivedAfter!.minY < archivedTop!.minY - 10 && listAfter == listTop,
          "「已归档」y \(archivedTop.map { Int($0.minY) } ?? -1) → \(archivedAfter.map { Int($0.minY) } ?? -1) · 列表第一条 \(String(describing: listTop)) → \(String(describing: listAfter))")
    let q0 = panelFrame(), a0 = buttonFrames("已归档").first
    _ = drag(from: CGPoint(x: q0.midX, y: q0.minY + 5), by: CGVector(dx: -60, dy: 40))
    let q1 = panelFrame(), a1 = buttonFrames("已归档").first
    let follows = a0 != nil && a1 != nil && abs((a1!.minX - a0!.minX) - (q1.minX - q0.minX)) < 2 && abs((a1!.minY - a0!.minY) - (q1.minY - q0.minY)) < 2
    check("33n 开着卡片拖浮窗：浮窗挪了，卡片跟着一起挪、还开着", q0.minX - q1.minX > 35 && q1.minY - q0.minY > 20 && follows,
          "浮窗挪了 \(moved(q0, q1)) · 卡片挪了 \(a0.flatMap { a in a1.map { moved(a, $0) } } ?? "找不到")")
    movePanel(to: q0.origin)                                    // 拖回去（还在往上挪开的位置），改回原来的高度，再挪回开始的地方
    resizePanel(toHeight: origin.height)
    movePanel(to: origin.origin)
    print("（浮窗还原：\(panelFrame() == origin ? "位置大小和开始时一样" : "⚠️ 开始时 \(origin)，现在 \(panelFrame())")）")
    closeCard()
}

// MARK: - 第七节之二：1.8.0 的已用、撤回、归档、设置、固定入口、钉住

func usedSection() {
    press(K.right)
    if !panelShown { pressPanel(); pause(0.8) }
    let pair = files().filter { $0.hasPrefix("卡片滚动1/") }.sorted()      // 新的在前：第一张是 30 分那条
    guard pair.count == 2 else { check("37 准备：「卡片滚动1」有两条", false, "\(pair)"); return }
    let (first, second) = (pair[1], pair[0])
    // 只看「卡片滚动1」：两条、不分组，「已用」那一行就在眼前
    _ = clickFilter(); _ = clickButton("卡片滚动1"); closeCard()
    guard let card = firstCardBlank() else { check("37 准备：找到第一张卡片", false); return }
    click(card); press(K.space); pause(0.9)
    check("37a 勾掉后立刻排到所在那组最后：收进「已用 1」，原位上换成下一条（看不到划线的那张）",
          isDone(first) && !isDone(second) && buttonFrames("取消勾选").isEmpty && shows("已用 1"),
          "勾掉的 \(first)：\(doneLine(first)) · 眼前的「取消勾选」\(buttonFrames("取消勾选").count) 个 · 有「已用 1」：\(shows("已用 1"))")
    press(K.e, cmd: true); pause(0.8)                           // 选中已经顺到下一条：归档它
    let archivedNext = isArchived(second)
    press(K.z, cmd: true); pause(0.8)
    check("37b 勾掉一条、再归档下一条，⌘Z：只撤回最近一次（归档的放回了），前面勾掉的还是勾掉",
          archivedNext && !isArchived(second) && isDone(first), "归档了：\(archivedNext) · 现在归档着：\(isArchived(second)) · 前一条勾掉着：\(isDone(first))")
    press(K.space); pause(0.8)                                  // 撤回后选中的是放回的那条：勾掉它，留一步能撤回的
    let markedSecond = isDone(second)
    press(K.f, cmd: true); pause(0.4); type("撤回测试"); pause(0.5)
    let typed = searchText()
    press(K.z, cmd: true); pause(0.5)
    let afterUndo = searchText()
    check("37c 搜索框里打字后 ⌘Z：撤回的是打的字，刚才的勾掉不动", markedSecond && typed == "撤回测试" && afterUndo == "" && isDone(second),
          "打了「\(typed)」 → ⌘Z 后「\(afterUndo)」 · 勾掉的还勾着：\(isDone(second))")
    press(K.esc); pause(0.4)                                    // 退出搜索框
    press(K.z, cmd: true); pause(0.8)
    check("37d 退出搜索框再 ⌘Z：撤回的是刚才的勾掉", !isDone(second), "\(second)：\(doneLine(second))")

    // 设置里关掉「用过的排到最后」：开着的浮窗立刻跟着变（前一条还勾着，收在「已用 1」里）。
    // 设置只能从菜单栏图标进；这台 macOS 的辅助功能、窗口列表、System Events 都拿不到菜单栏图标：打不开就记成跳过、不算通过也不算失败（要人手点）
    let foldedBefore = shows("已用 1") && buttonFrames("取消勾选").isEmpty
    if openSettings() {
        let toggle = settingSwitch()
        let valueBefore = toggle.flatMap { axAttribute($0, kAXValueAttribute) as? String } ?? "?"
        if let toggle { AXUIElementPerformAction(toggle, kAXPressAction as CFString); pause(0.9) }
        let inPlace = !buttonFrames("取消勾选").isEmpty && !shows("已用 1")
        if let toggle { AXUIElementPerformAction(toggle, kAXPressAction as CFString); pause(0.9) }
        let foldedAgain = shows("已用 1") && buttonFrames("取消勾选").isEmpty
        closeSettings()
        _ = bringToFront("TextEdit", opening: sample, bundle: "com.apple.TextEdit")
        check("37e 设置里关掉「用过的排到最后」：开着的浮窗立刻把勾掉的摆回原位（划线），再打开又收回「已用」",
              foldedBefore && toggle != nil && valueBefore == "开" && inPlace && foldedAgain && settingsWindow() == nil,
              "之前收着：\(foldedBefore) · 开关「\(valueBefore)」 · 关掉后摆回原位：\(inPlace) · 再打开收回：\(foldedAgain) · 设置窗口关了：\(settingsWindow() == nil)")
    } else {
        skip("37e 设置里关掉「用过的排到最后」：开着的浮窗立刻跟着变",
             "打不开设置：菜单栏图标在这台 macOS 上辅助功能（AXExtrasMenuBar 报 -25212）、窗口列表、System Events 都拿不到")
    }

    // ⌘E 归档，到「状态 › 已归档」里点「放回」
    if !panelShown { pressPanel(); pause(0.8) }
    let filesBefore = files()
    if let card = firstCardBlank() { click(card) }
    press(K.e, cmd: true); pause(0.8)
    let archived = isArchived(second)
    let opened37f = clickFilter(), status37f = clickButton("已归档")
    closeCard()
    let restored = clickButton("放回"); pause(0.8)
    if !restored { snap("37f-没找到放回"); print("（37f：点筛选 \(opened37f) · 点已归档 \(status37f) · 浮窗在 \(panelShown)）") }
    check("37f ⌘E 归档后，在筛选卡片「状态 › 已归档」里点卡片上的「放回」：那条回来了，文件没搬",
          archived && restored && !isArchived(second) && files() == filesBefore, "归档了：\(archived) · 点到「放回」：\(restored) · 现在归档着：\(isArchived(second))")

    // 卡片里「存为固定入口…」，用搜狗起名「你好」，回车
    _ = clickFilter()                                      // 条件还是「卡片滚动1 · 已归档」，能存
    let saveFound = clickButton("存为固定入口"); pause(0.6)
    if !saveFound { snap("37g-没找到存为固定入口") }
    if saveFound {
        press(K.a, cmd: true)
        if let pinyin { use(pinyin); spell(nihao); TISSelectInputSource(originalInput); pause(0.6) } else { type("你好") }
        press(K.ret); pause(0.8)
    }
    let views = savedViews()
    let chip = !buttonFrames("你好").isEmpty
    check("37g 筛选卡片里点「存为固定入口…」、用搜狗打「你好」回车：存下了，卡片的固定入口那一节里有它",
          saveFound && views.contains("你好") && chip, "点到了：\(saveFound) · 偏好里的入口 \(views) · 卡片里有「你好」：\(chip)")
    if let frame = buttonFrames("你好").first {                   // 清理：右键删掉这个入口
        rightClick(CGPoint(x: frame.midX, y: frame.midY))
        let menu = contextMenu(press: "删除这个入口")
        if !menu.pressed { press(K.esc) }
        print("（删掉测试入口：\(menu.pressed ? "删了" : "没删成") · 现在的入口 \(savedViews())）")
    }
    _ = clickButton("清除筛选"); closeCard()

    // 钉住时点别的 App：卡片收起，浮窗留着
    let pinOK = clickButton("钉住")
    _ = clickFilter()
    let openedCard = hasControl("已归档")
    click(docPoint())
    check("37h 钉住时点别的 App：卡片收起，浮窗留着", pinOK && openedCard && panelShown && !hasControl("已归档"),
          "钉住：\(pinOK) · 卡片开了：\(openedCard) · 浮窗还在：\(panelShown) · 卡片还在：\(hasControl("已归档"))")
    _ = clickButton("取消钉住")
    if panelShown { pressPanel(); pause(0.6) }

    // 钉住着打开输入条（⌃⇧⌘9），来回点图钉：位置不跳
    press(K.right)
    pressCapturePinned(); pause(1.2)
    let b0 = barFrame(), pinnedAtOpen = hasControl("已钉住")
    _ = clickButton("已钉住"); pause(0.5)
    let b1 = barFrame(), unpinned = !buttonFrames("钉住").isEmpty
    _ = clickButton("钉住"); pause(0.5)
    let b2 = barFrame(), repinned = hasControl("已钉住")
    check("37i 钉住着打开输入条（⌃⇧⌘9），来回点图钉：钉住 → 取消 → 再钉住，位置一点没跳",
          b0 != .zero && pinnedAtOpen && unpinned && repinned && b0 == b1 && b1 == b2,
          "打开时钉住：\(pinnedAtOpen) · 取消后：\(unpinned) · 再钉住：\(repinned) · 位置 \(b0) / \(b1) / \(b2)")
    if barShown { press(K.esc); pause(0.6) }
}

/// 第七节两部分连着跑（整份跑和 E2E_ONLY=popover 都走这里）。
func cardSections() {
    section("七 · 分组和筛选的悬浮卡片（真鼠标、键盘、滚动、拖动和改大小）")
    popoverSection()
    if panelShown { pressPanel(); pause(0.6) }
    section("七之二 · 1.8.0：已用排到最后 · 撤回 · 归档与放回 · 设置 · 固定入口 · 钉住")
    usedSection()
    if panelShown { pressPanel(); pause(0.6) }
}

cardSections()
