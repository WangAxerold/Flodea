// [INPUT]: 1-安全与按键（click · press · ensureFront · ensureTarget · source · markOwn）· 2-观察与共用（check · files · read · doneLine · doneMap · changed · hasControl · topButtonFrame · section · clipboard）
//          · 4-卡片与1.8.0（elements · axLabel · axRole · axFrame · buttonFrames · clickFilter · clickButton · closeCard · firstCardBlank · scroll · isDone · snap）
// [OUTPUT]: jumpSections()：第七节之三「到开头 / 到末尾 · 快捷键卡片」（38a–38j：⌘↓ 到末尾并选中最后一条、「已用」展开 · ⌘↑ 回第一条 · 搜索框里按这两个键列表不动 ·
//           Home / End 只滚不动选中 · ⇧⌘↓ 连选到末尾 · 真滚动后胶囊出现、停下后收起 · 点胶囊到末尾和回开头 · 点胶囊旁边的卡片照常选中 · 两张快捷键卡片弹得出来、读屏读得到每一条说明、浮窗那张先念左栏再念右栏 · 输入条那张原地一跳和从外面移进来都出、移开就收）
// [POS]: scripts/e2e/ 的第 4 片之二（文件名排在 4- 之后、5- 之前，整份跑时紧接第七节之二）；E2E_ONLY=jump 只跑这一节
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
extension K { static let home: CGKeyCode = 115, end: CGKeyCode = 119 }

/// 把鼠标挪到这一点上停住（悬停），挪之前核对前台和这一点上最上面的窗口。
func hover(_ point: CGPoint) {
    ensureFront(); ensureTarget(point)
    CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
    markOwn(); pause(0.8)
}

/// 像手那样把鼠标从窗口外面的 start 分十步挪进来、停在 point 上：先到 start，再一步步走过去。只核对起点和落点（中间只是挪鼠标，不点）。
/// 38j 用：除了原地一跳，再按人真正的用法从输入条外面移进来试一次。
func glide(from start: CGPoint, to point: CGPoint) {
    ensureFront(); ensureTarget(start); ensureTarget(point)
    CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: start, mouseButton: .left)?.post(tap: .cghidEventTap)
    markOwn(); pause(0.3)
    for i in 1...10 {
        ensureFront()
        let p = CGPoint(x: start.x + (point.x - start.x) * CGFloat(i) / 10, y: start.y + (point.y - start.y) * CGFloat(i) / 10)
        CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: p, mouseButton: .left)?.post(tap: .cghidEventTap)
        markOwn(); pause(0.04)
    }
    pause(0.8)
}

/// 快捷键卡片里每一行读屏念的是「说明，键」：按说明开头认。
func keyRowsShown(_ whats: [String]) -> [String] {
    let labels = elements { !axLabel($0).isEmpty }.map(axLabel)
    return whats.filter { what in !labels.contains { $0 == what || $0.hasPrefix(what + "，") } }     // 返回读不到的那几条
}

/// 读屏的先后：这几条说明在辅助功能树里出现的位置（深度优先 = 读屏念的顺序），读不到的记 -1。
func readingOrder(_ whats: [String]) -> [Int] {
    let labels = elements { !axLabel($0).isEmpty }.map(axLabel)
    return whats.map { what in labels.firstIndex { $0 == what || $0.hasPrefix(what + "，") } ?? -1 }
}

/// 浮窗卡片的 20 条、输入条卡片的 13 条说明（和 Sources/FlodeaApp/Shortcuts.swift 里的中文一致，改那边要跟着改）。
var panelKeyWhats: [String] { ["上下移动", "到开头或末尾", "连选", "全选", "展开或收起", "勾掉或取消", "修改", "复制", "复制成列表", "贴到前台",
                     "归档或放回", "撤回上一步", "移到废纸篓", "搜索", "收起", "按标签筛选", "跳到引用", "记一条", "记一条并钉住", "开关浮窗"] }
var barKeyWhats: [String] { ["记下", "换行", "换一件事", "钉住不收起", "关闭留草稿", "不要摘录", "粗体斜体代码", "删除线", "高亮", "列表或编号", "标签", "引用一条", "粘贴文字或图"] }   // 计算属性：E2E_ONLY=jump 在第 3 片就调到这里，那时这一片的顶层常量还没初始化（11-20 实测崩溃）

func jumpSection() {
    // 准备：「跳转测试」一件事 18 条（15 条没用过 + 3 条用过），只看它时列表一屏放不下、「已用 3」收在最后
    let dir = root.appendingPathComponent("跳转测试")
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    for i in 1...18 {
        let hour = String(format: "%02d", i)
        let done = i <= 3 ? " 2026-11-03 0\(i):30:00" : ""          // 最早的三条用过了
        try? "---\ncreated: 2026-11-02 \(hour):00:00\ndone:\(done)\n---\n\n跳转用的第 \(i) 条：一行字撑出一张卡片的高度\n"
            .write(to: dir.appendingPathComponent("20261102-\(hour)0000-000.md"), atomically: true, encoding: .utf8)
    }
    let newest = "跳转测试/20261102-180000-000.md", lastUsed = "跳转测试/20261102-010000-000.md"      // 新的在前：开头是第 18 条，末尾是已用里最早的第 1 条
    pause(1.5)
    press(K.right)
    if !panelShown { pressPanel(); pause(0.8) }
    _ = clickFilter(); _ = clickButton("跳转测试"); closeCard()
    guard let card = firstCardBlank() else { check("38 准备：只看「跳转测试」，找到第一张卡片", false); return }
    let top0 = topButtonFrame(["勾掉", "取消勾选"])
    click(card)                                                   // 选中第一条，键盘在列表上

    // ⌘↓：滚到末尾、「已用」展开、选中落在最后一条（按空格验：勾掉的是谁）
    let foldedBefore = buttonFrames("取消勾选").isEmpty
    press(K.down, cmd: true); pause(0.9)
    let usedOpen = !buttonFrames("取消勾选").isEmpty
    press(K.space); pause(0.8)
    check("38a ⌘↓：滚到末尾，「已用」自己展开，选中的是最后一条（按空格取消勾选的正是已用里最早那条）",
          foldedBefore && usedOpen && !isDone(lastUsed), "之前收着：\(foldedBefore) · 展开了：\(usedOpen) · 最后一条：\(doneLine(lastUsed))")
    press(K.z, cmd: true); pause(0.8)

    // ⌘↑：回到开头，选中第一条
    press(K.up, cmd: true); pause(0.9)
    let backTop = topButtonFrame(["勾掉", "取消勾选"])
    press(K.space); pause(0.8)
    check("38b ⌘↑：回到开头，选中第一条（按空格勾掉的是最新那条）", isDone(newest) && backTop == top0,
          "第一条：\(doneLine(newest)) · 第一个圆圈 \(String(describing: backTop)) / 开始时 \(String(describing: top0))")
    press(K.z, cmd: true); pause(0.8)

    // 搜索框里：⌘↑ ⌘↓ 是光标到头到尾，列表不动
    let base = doneMap()
    press(K.f, cmd: true); pause(0.4); type("跳转"); pause(0.5)
    let before = topButtonFrame(["勾掉", "取消勾选"])
    press(K.down, cmd: true); press(K.up, cmd: true); pause(0.6)
    let after = topButtonFrame(["勾掉", "取消勾选"])
    check("38c 搜索框里按 ⌘↓ ⌘↑：列表一个像素不动，字还在，条目没被改", before == after && searchText() == "跳转" && changed(since: base).isEmpty,
          "第一个圆圈 \(String(describing: before)) → \(String(describing: after)) · 搜索框「\(searchText())」")
    press(K.esc); pause(0.5)                                      // 清空搜索、回到列表

    // Home / End：只滚，选中不动
    if let card = firstCardBlank() { click(card) }
    press(K.end); pause(0.9)
    let scrolledAway = topButtonFrame(["勾掉", "取消勾选"]) != top0 && !buttonFrames("取消勾选").isEmpty
    press(K.home); pause(0.9)
    let scrolledBack = topButtonFrame(["勾掉", "取消勾选"]) == top0
    press(K.space); pause(0.8)
    check("38d End 滚到末尾、Home 滚回开头，选中一直是第一条（按空格勾掉的还是最新那条）", scrolledAway && scrolledBack && isDone(newest),
          "End 滚走了：\(scrolledAway) · Home 回来了：\(scrolledBack) · 第一条：\(doneLine(newest))")
    press(K.z, cmd: true); pause(0.8)

    // ⇧⌘↓：从第一条连选到末尾（⌘C 验：复制出来 18 条）
    if let card = firstCardBlank() { click(card) }
    press(K.down, cmd: true, shift: true); pause(0.9)
    press(K.c, cmd: true); pause(0.5)
    let copied = clipboard().components(separatedBy: "跳转用的第").count - 1
    check("38e ⇧⌘↓：从第一条连选到末尾，⌘C 复制出全部 18 条", copied == 18, "复制出 \(copied) 条")
    press(K.up, cmd: true); pause(0.8)

    // 真滚动：往下滚，底边浮出「到末尾」；停下 1.4 秒后收起
    let pf = panelFrame()
    let middle = CGPoint(x: pf.midX, y: pf.midY)
    scroll(at: middle, by: -40)
    let pillUp = !buttonFrames("到末尾").isEmpty
    pause(2.2)
    let pillGone = buttonFrames("到末尾").isEmpty
    if !pillUp { snap("38f-没看到胶囊") }
    check("38f 真滚动往下：底边浮出「到末尾」，停下一会儿自己收起", pillUp && pillGone, "滚完看到：\(pillUp) · 2 秒后收起：\(pillGone)")

    // 点胶囊：到末尾（已用展开），往上滚一点再点「回到开头」。先回开头：38f 已经往下滚过一次，再滚一次会滚到底，到了那一头胶囊照规矩不出现
    press(K.up, cmd: true); pause(0.8)
    scroll(at: middle, by: -40)
    let toEnd = clickButton("到末尾"); pause(1.0)
    let atEnd = !buttonFrames("取消勾选").isEmpty
    scroll(at: middle, by: 30)
    let toTop = clickButton("回到开头"); pause(1.0)
    let atTop = topButtonFrame(["勾掉", "取消勾选"]) == top0
    check("38g 点胶囊「到末尾」：滚到末尾、已用展开；往上滚一点点「回到开头」：回到第一条", toEnd && atEnd && toTop && atTop,
          "点到末尾：\(toEnd) · 到了：\(atEnd) · 点回到开头：\(toTop) · 回来了：\(atTop)")

    // 胶囊开着时点它旁边的卡片：照常选中那张（按空格只改一条），列表不跳
    scroll(at: middle, by: -40)
    let base2 = doneMap()
    if let pill = buttonFrames("到末尾").first {
        let beside = CGPoint(x: max(pf.minX + 40, pill.minX - 70), y: pill.midY - 26)      // 胶囊左上方一点：最后一张看得见的卡片上
        let topBefore = topButtonFrame(["勾掉", "取消勾选"])
        click(beside)
        let stayed = topButtonFrame(["勾掉", "取消勾选"]) == topBefore
        press(K.space); pause(0.8)
        let one = changed(since: base2)
        check("38h 胶囊开着时点它旁边的卡片：选中那张（空格只改了一条），列表没跳去末尾", stayed && one.count == 1, "列表没跳：\(stayed) · 改了 \(one)")
        if one.count == 1 { press(K.z, cmd: true); pause(0.8) }
    } else {
        snap("38h-没看到胶囊")
        check("38h 胶囊开着时点它旁边的卡片", false, "滚动后没看到「到末尾」")
    }

    // 两张快捷键卡片：悬停键盘按钮弹出来，读屏读得到每一条说明
    if let keys = elements({ axLabel($0) == "快捷键" }).map(axFrame).first(where: { pf.contains(CGPoint(x: $0.midX, y: $0.midY)) }) {     // 键盘按钮是图标、不是按钮：按读屏名字找
        hover(CGPoint(x: keys.midX, y: keys.midY))
        let missing = keyRowsShown(panelKeyWhats)
        let order = readingOrder(["上下移动", "按标签筛选", "勾掉或取消", "记一条并钉住"])      // 左栏：选和移动 · 浮窗；右栏：对条目 · 任意 App 里
        check("38i 浮窗：悬停键盘按钮弹出快捷键卡片（左右两栏），读屏读得到全部 20 条说明（每行念「说明，键」），先念完左栏再念右栏",
              missing.isEmpty && !order.contains(-1) && order == order.sorted(), "读不到 \(missing) · 先后 \(order)")
        hover(CGPoint(x: pf.midX, y: pf.midY))
    } else {
        check("38i 浮窗的快捷键卡片", false, "找不到键盘按钮")
    }
    _ = clickFilter(); _ = clickButton("清除筛选"); closeCard()
    press(K.up, cmd: true); pause(0.8)                           // 收起前回到开头：浮窗再打开时停在上次滚到的地方，后面几节按「第一张卡片」的位置点（11-20 整份跑 11d 35e 35g 因此点到中间那条）
    if panelShown { pressPanel(); pause(0.6) }
    press(K.right)
    pressCapture(); pause(1.2)
    let bar = barFrame()
    if let keys = elements({ axLabel($0) == "快捷键" }).map(axFrame).first(where: { bar.contains(CGPoint(x: $0.midX, y: $0.midY)) }) {
        // 1.9.0 实测查实：Flodea 的窗口收不到「鼠标移动」，SwiftUI 的悬停只在跨过跟踪区边界时更新；输入条里键盘按钮那儿原来没有自己的边界，
        // 原地一跳、从外面分十步移进来，卡片都出不来（11-20 前几次实测）。键盘按钮现在自带只盖它的跟踪区（Shortcuts.swift 的 TrackingArea）。
        // 三样都要过：原地一跳出卡片（鼠标本来就在输入条窗口里）· 从外面移进来出卡片 · 移开之后卡片收起
        let target = CGPoint(x: keys.midX, y: keys.midY)
        let cardOnly = barKeyWhats.filter { !["记下", "标签"].contains($0) }      // 这两条输入条上本来就有同名按钮，看卡片收没收只看别的十条
        hover(target); pause(0.8)
        let inPlace = keyRowsShown(barKeyWhats)
        if !inPlace.isEmpty { snap("38j-原地一跳") }
        glide(from: docPoint(), to: target)              // docPoint：文本编辑自己在最上面的一点，必在输入条的窗口外面
        let glided = keyRowsShown(barKeyWhats)
        if !glided.isEmpty { snap("38j-从外面移进来") }
        hover(docPoint()); pause(0.8)                    // 移开：只挪鼠标、不点，输入条照旧开着
        let left = keyRowsShown(cardOnly).count
        if left != cardOnly.count { snap("38j-移开后卡片没收") }
        check("38j 输入条：悬停键盘按钮弹出快捷键卡片（原地一跳、从外面移进来都出），读屏读得到全部 12 条说明；移开就收", inPlace.isEmpty && glided.isEmpty && left == cardOnly.count,
              "原地一跳读不到 \(inPlace) · 从外面移进来读不到 \(glided) · 移开后卡片里的 \(cardOnly.count) 条读不到 \(left) 条（应全读不到）")
    } else {
        check("38j 输入条的快捷键卡片", false, "找不到键盘按钮")
    }
    if barShown { press(K.esc); pause(0.6) }
}

/// 整份跑和 E2E_ONLY=jump 都走这里。
func jumpSections() {
    section("七之三 · 到开头 / 到末尾 · 快捷键卡片")
    jumpSection()
    if panelShown { pressPanel(); pause(0.6) }
}

jumpSections()
