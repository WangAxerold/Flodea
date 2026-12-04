// [INPUT]: 1-安全与按键 · 2-观察与共用 · cardSections（4-卡片与1.8.0）
// [OUTPUT]: 开始（等空闲 60 秒、文本编辑开样例到前台、第一次探针）· E2E_ONLY=dialog / popover / jump / topic / settings 只跑那一节（settings 在 6-设置.swift，不开文本编辑） · 第一到六节（记 · 浮窗 · 浮窗里用鼠标 · 输入 · 排版与标签 · 图片与引用）· finish（收尾）
// [POS]: scripts/e2e/ 的第 3 片；从这里起是按顺序真跑的动作
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
// MARK: - 准备：把样例文档开到前台

let previous = NSWorkspace.shared.frontmostApplication
cleanup = { for window in ownTextEditWindows(["e2e-sample", "e2e-dialog"]) { closeWithoutSaving(window, (axAttribute(window, kAXTitleAttribute) as? String) ?? "") } }
func finish() -> Never {
    cleanup()
    restoreClipboard()
    TISSelectInputSource(originalInput)
    let odd = probes.filter { !$0.got.contains("你好") }
    if !probes.isEmpty {
        print("\n== 搜狗探针：\(probes.count) 次，\(odd.isEmpty ? "全是中文" : "\(odd.count) 次不是「你好」：\(odd.map { "\($0.label)「\(visible($0.got))」" })") ==")
    }
    print("\n== 结果：\(failures == 0 ? "全部通过" : "\(failures) 项失败")\(skipped.isEmpty ? "" : " · 跳过 \(skipped.count) 项（\(skipped.joined(separator: "；"))）") ==")
    if let previous { previous.activate() }
    exit(failures == 0 ? 0 : 1)
}
if env["E2E_ONLY"] == "settings" { settingsSection() }           // 只跑设置窗口那一节（6-设置.swift）：被打断不中止，自己等空闲重来；不开文本编辑
waitIdle(Double(env["E2E_IDLE_START"] ?? "") ?? 60, "开始")
guard bringToFront("TextEdit", opening: sample, bundle: "com.apple.TextEdit") else {
    print("文本编辑没能到前台（当前前台：\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "")），中止"); exit(2)
}
probe("开始")
if env["E2E_ONLY"] == "dialog" {
    section("十二 · 贴到前台遇到对话框")
    dialogSection()
    _ = bringToFront("TextEdit", opening: sample, bundle: "com.apple.TextEdit")
    press(K.right)
    probe("「\(currentSection)」之后")
    finish()
}
if env["E2E_ONLY"] == "topic" {                                 // 只跑 30e（先切到搜狗再按 Tab 选事）（修之前证明过会红）
    section("八之二 · 先切到搜狗再选事")
    sogouBeforeTab()
    _ = bringToFront("TextEdit", opening: sample, bundle: "com.apple.TextEdit")
    probe("「\(currentSection)」之后")
    finish()
}
if env["E2E_ONLY"] == "jump" {                                  // 只跑第七节之三（到开头 / 到末尾 · 快捷键卡片，在 4之二-跳转与快捷键卡片.swift）
    jumpSections()
    _ = bringToFront("TextEdit", opening: sample, bundle: "com.apple.TextEdit")
    press(K.right)
    probe("「\(currentSection)」之后")
    finish()
}
if env["E2E_ONLY"] == "popover" {                               // 只跑第七节（两张卡片 + 1.8.0 的项）：改了这一块时先单独跑、先证明会红
    cardSections()
    _ = bringToFront("TextEdit", opening: sample, bundle: "com.apple.TextEdit")
    press(K.right)
    probe("「\(currentSection)」之后")
    finish()
}
section("一 · 记")

// 1 抓选中的带格式文字，再补一句
press(K.a, cmd: true)
var new = added { pressCapture(); pause(1.2) }
check("1a 选中文字按 ⌃⇧⌘I：摘录立刻落盘", new.count == 1, new.first.map(read) ?? "没有新文件")
check("1b 输入条出现", barShown, "Flodea 窗口宽度 \(windows())")
let excerptFile = new.first ?? ""
check("1c 粗体斜体转成 Markdown、文字不丢",
      read(excerptFile).contains("**TOML as the default**") && read(excerptFile).contains("*backed*"), "")
check("1d 记录了来源 App", read(excerptFile).contains("app: 文本编辑") || read(excerptFile).contains("app: TextEdit"), "")
type("补一句 #选题")
press(K.ret)
check("1e 回车：我的话并进同一条，输入条收起",
      read(excerptFile).contains("补一句 #选题") && files().count == 4 && !barShown, read(excerptFile))

// 2 没选中文字：纯想法
press(K.right)                                           // 取消选区
new = added { pressCapture(); pause(1.2); type("纯想法一条"); press(K.ret) }
check("2 没选中时按 ⌃⇧⌘I：记下纯想法，不带来源、不带摘录",
      new.count == 1 && read(new[0]).contains("纯想法一条") && !read(new[0]).contains("app:") && !read(new[0]).contains(">"),
      new.first.map(read) ?? "没有新文件")

// 3 Tab 换一件事（新建）
new = added {
    pressCapture(); pause(1.2)
    type("归到新事的想法"); press(K.tab); type("测试新事"); press(K.ret); press(K.ret)
}
check("3 Tab 选「事」并新建：条目落在新目录，已写的字不丢",
      new == ["测试新事/" + (new.first?.components(separatedBy: "/").last ?? "")] && read(new.first ?? "").contains("归到新事的想法"),
      "新增 \(new)")

// 4 Tab 选已有的事
new = added {
    pressCapture(); pause(1.2)
    type("归到周报"); press(K.tab); type("周"); press(K.ret); press(K.ret)
}
check("4 Tab 筛选并选中已有的事", new.first?.hasPrefix("周报/") == true, "新增 \(new)")

// 5 上次用的事被记住
new = added { pressCapture(); pause(1.2); type("默认沿用上次"); press(K.ret) }
check("5 下一条默认进上次用的事", new.first?.hasPrefix("周报/") == true, "新增 \(new)")

// 6 Esc 放弃
new = added { pressCapture(); pause(1.2); type("这句不要"); press(K.esc) }
check("6a Esc：没写完的那句不记下，输入条收起", new.isEmpty && !barShown, "新增 \(new)")
new = added { pressCapture(); pause(1.2); press(K.a, cmd: true); press(K.delete); press(K.esc) }
check("6b 再打开、全选删掉、Esc：草稿清空，什么都不记", new.isEmpty && !barShown, "新增 \(new)")

// 7 ⌘⌫ 丢掉摘录后继续写
press(K.a, cmd: true)
let before7 = files()
pressCapture(); pause(1.2)
let mid7 = files().subtracting(before7)
press(K.delete, cmd: true); pause(0.6)
let dropped = files().subtracting(before7).isEmpty
type("丢掉摘录后写的"); press(K.ret); pause(0.8)
let after7 = files().subtracting(before7).sorted()
check("7 ⌘⌫ 丢掉摘录，再写的字单独成一条",
      mid7.count == 1 && dropped && after7.count == 1 && !read(after7[0]).contains(">") && read(after7[0]).contains("丢掉摘录后写的"),
      "抓到 \(mid7.count) 条 → 丢掉后剩 \(dropped ? 0 : 1) 条 → 最终新增 \(after7)")
press(K.right)

// 8 输入条开着时再按一次 ⌃⇧⌘I：先存再开新的
new = added {
    pressCapture(); pause(1.2); type("第一条")
    pressCapture(); pause(1.2); type("第二条"); press(K.ret)
}
check("8 输入条开着再按 ⌃⇧⌘I：前一条存下，接着记下一条（且没混进上面清掉的草稿）",
      new.count == 2 && new.allSatisfy { !read($0).contains("这句不要") }, "新增 \(new.map { read($0).components(separatedBy: "\n").last { !$0.isEmpty } ?? "" })")

section("二 · 浮窗")
pressPanel(); pause(0.8)
check("9 ⌃⇧⌘0 叫出浮窗", panelShown, "Flodea 窗口宽度 \(windows())")

// 10 ↓ 选中第一条，空格勾掉（1.8.0：用过的排到最后，勾掉的立刻收进段底的「已用」），⌘Z 撤回
let snapshot = Dictionary(uniqueKeysWithValues: files().map { ($0, doneLine($0)) })
press(K.down); press(K.space); pause(0.6)
let toggled = files().filter { doneLine($0) != snapshot[$0] }
check("10a ↓ 选中第一条 + 空格：勾掉", toggled.count == 1, "变化的文件 \(toggled) → \(toggled.first.map(doneLine) ?? "")")
press(K.z, cmd: true); pause(0.6)
let reverted = toggled.first.map { doneLine($0) == snapshot[$0] } ?? false
check("10b ⌘Z：撤回勾掉", reverted, toggled.first.map { "\($0) 现在是「\(doneLine($0))」，原来是「\(snapshot[$0] ?? "")」" } ?? "")
// 10c ⌘E 归档（文件不搬，文件头多一行 archived:），⌘Z 放回
let filesBefore = files()
press(K.down); press(K.up); press(K.e, cmd: true); pause(0.6)
let archived = files().filter { read($0).contains("\narchived: ") }
check("10c ⌘E：归档选中的那条，文件留在原处", archived.count == 1 && files() == filesBefore, "带 archived 的 \(archived)")
press(K.z, cmd: true); pause(0.6)
check("10d ⌘Z：放回", files().allSatisfy { !read($0).contains("\narchived: ") }, "")

// 11 键盘多选 + 复制 / 复制成编号列表
press(K.down); press(K.down, shift: true)
press(K.c, cmd: true); pause(0.4)
let plain = clipboard()
check("11a ⇧↓ 连选两条 + ⌘C：两条都复制，中间空一行", plain.contains("\n\n") && !plain.hasPrefix("1. "), "剪贴板：\(plain)")
press(K.c, cmd: true, opt: true); pause(0.4)
let listed = clipboard().components(separatedBy: "\n")
check("11b ⌥⌘C：复制成编号列表", listed.first?.hasPrefix("1. ") == true && listed.contains { $0.hasPrefix("2. ") }, "剪贴板：\(clipboard())")
let afterCopy = Dictionary(uniqueKeysWithValues: files().map { ($0, doneLine($0)) })
check("11c 复制不会勾掉任何条目", afterCopy == Dictionary(uniqueKeysWithValues: files().map { ($0, snapshot[$0] ?? doneLine($0)) }), "")

// 12 搜索：⌘F 进搜索框打字，Esc 清空并退出搜索框
press(K.f, cmd: true); pause(0.4); type("TOML"); pause(0.5)
press(K.esc); pause(0.4)
check("12 ⌘F 搜索后 Esc：先退出搜索框，浮窗还在", panelShown, "")

// 13 Esc 收起
press(K.esc); pause(0.6)
check("13 再按 Esc：浮窗收起", !panelShown, "Flodea 窗口宽度 \(windows())")
pressPanel(); pause(0.8)
pressPanel(); pause(0.8)
check("14 ⌃⇧⌘0 开、再按 ⌃⇧⌘0 关", !panelShown, "Flodea 窗口宽度 \(windows())")

section("三 · 浮窗里用鼠标")
pressPanel(); pause(0.8)
let pf = panelFrame()
let firstCard = CGPoint(x: pf.minX + 200, y: pf.minY + 116)      // 第一张卡片的文字区
// 第一张卡片的圆圈：按无障碍标签找最上面那个（0.5.0 起圆圈挪到卡片最下面一行，原来写死的 (34, 109) 点不到它）
let circleFrame = topButtonFrame(["勾掉", "取消勾选"]).flatMap { pf.contains(CGPoint(x: $0.midX, y: $0.midY)) ? $0 : nil }
let firstCircle = circleFrame.map { CGPoint(x: $0.midX, y: $0.midY) }

var base = doneMap()
if let firstCircle { click(firstCircle) }                      // 找不到就不点（不往别处乱点），下面判失败
let byCircle = changed(since: base)
check("15a 点圆圈：勾掉", firstCircle != nil && byCircle.count == 1,
      "圆圈 \(circleFrame.map { "相对浮窗 (\(Int($0.midX - pf.minX)), \(Int($0.midY - pf.minY)))" } ?? "没找到") · 变化 \(byCircle) → \(byCircle.first.map(doneLine) ?? "")")
press(K.z, cmd: true); pause(0.5)                              // 1.8.0：勾掉的已经排到最后，原位上是下一张，撤回用 ⌘Z
check("15b ⌘Z：撤回刚才点圆圈的勾掉", firstCircle != nil && changed(since: base).isEmpty, "仍有变化：\(changed(since: base))")

click(firstCard); press(K.space); pause(0.5)
let byClick = changed(since: base)
check("15c 点卡片选中 + 空格：勾掉的正是点的那一张", byClick == byCircle, "圆圈那张 \(byCircle) · 点选这张 \(byClick)")
press(K.z, cmd: true); pause(0.5)                              // 再按空格会勾掉移上来的下一张，撤回用 ⌘Z

rightClick(firstCard)
let listMenu = contextMenu(press: "复制成编号列表")               // 按名字按，不数 ↓（1.8.0 实测：菜单弹在鼠标底下，数 ↓ 落到了「复制」上）
if !listMenu.pressed { press(K.esc) }
check("15d 右键 › 复制成编号列表", listMenu.pressed && clipboard().hasPrefix("1. "), "按下 \(listMenu.pressed) · 剪贴板：\(clipboard())")

let countBefore = files().count
rightClick(firstCard)
let trashMenu = contextMenu(press: "移到废纸篓")                // 按菜单项的名字按下，不数 ↓
if !trashMenu.pressed { press(K.esc) }                          // 没按成就把菜单收起来，别留着接后面的按键
check("15e 右键 › 移到废纸篓：只有这一条从数据目录消失", trashMenu.pressed && files().count == countBefore - 1,
      "菜单 \(trashMenu.items.map { $0.isEmpty ? "—" : $0 }) · 按下 \(trashMenu.pressed) · 条目数 \(countBefore) → \(files().count)")

let pinFound = pressButton("钉住")
check("15f 点图钉：钉住", pinFound && pinned(), "找到按钮：\(pinFound)")
click(docPoint())
check("15g 钉住后点别处：浮窗不收起", panelShown, "Flodea 窗口宽度 \(windows())")
pressPanel(); pause(0.6)
pressPanel(); pause(0.8)
let unpinFound = pressButton("取消钉住")
check("15h 再点图钉：取消钉住", unpinFound && !pinned(), "找到按钮：\(unpinFound)")
click(docPoint())
check("15i 没钉住时点别处：浮窗收起", !panelShown, "Flodea 窗口宽度 \(windows())")

// 16 输入条：写到一半点别处（截图、看资料），输入条留着，不替他存
let before16 = files().count
pressCapture(); pause(1.2); type("写到一半去点别处")
click(docPoint())
check("16a 写了字再点别处：输入条还在，什么都没被存下", barShown && files().count == before16, "Flodea 窗口宽度 \(windows()) · 条目数 \(before16) → \(files().count)")
let barRect = barFrame()
click(CGPoint(x: barRect.minX + 26 + 60, y: barRect.minY + 26 + 26))          // 点回输入框（窗口四周有 26 的留白）
new = added { type("，回来接着写"); press(K.ret) }
check("16b 点回输入条接着写、回车：两段合成一条记下", new.count == 1 && read(new[0]).contains("写到一半去点别处，回来接着写") && !barShown, new.first.map(read) ?? "新增 \(new)")
pressCapture(); pause(1.2)
click(docPoint())
check("16c 没写字时点别处：输入条收起，不留空条目", !barShown && files().count == before16 + 1, "Flodea 窗口宽度 \(windows())")

section("四 · 输入")
var text = capture { type("第一行"); press(K.ret, shift: true); type("第二行"); press(K.ret) }
check("18a ⇧↩ 换行，↩ 记下", text.contains("第一行\n第二行"), text)
text = capture { type("甲行"); press(K.ret, opt: true); type("乙行"); press(K.ret) }
check("18b ⌥↩ 也能换行", text.contains("甲行\n乙行"), text)
text = capture { type("用命令回车记下"); press(K.ret, cmd: true) }
check("18c ⌘↩ 也能记下", text.contains("用命令回车记下"), text)

text = capture { setClipboard("粘贴第一行\n粘贴第二行"); press(K.v, cmd: true); press(K.ret) }
check("19a ⌘V 粘贴多行文字", text.contains("粘贴第一行\n粘贴第二行"), text)
text = capture { setClipboard("加粗 和 代码", html: "<p><b>加粗</b> 和 <code>代码</code></p>"); press(K.v, cmd: true); press(K.ret) }
check("19b 粘贴带格式的内容：转成 Markdown", text.contains("**加粗** 和 `代码`"), text)

text = capture { type("要被替换"); press(K.a, cmd: true); type("替换后"); press(K.ret) }
check("20a ⌘A 全选后输入：整段替换", text.contains("替换后") && !text.contains("要被替换"), text)
text = capture { type("撤销回来"); press(K.a, cmd: true); press(K.delete); press(K.z, cmd: true); press(K.ret) }
check("20b ⌘Z 撤销", text.contains("撤销回来"), text)

text = capture { type("say \"hi\" -- it's 'ok' ..."); press(K.ret) }
check("21 引号、连字符、省略号原样保留，不被系统自动替换", text.contains("say \"hi\" -- it's 'ok' ..."), text)

text = capture { for i in 1...12 { type("第\(i)行"); if i < 12 { press(K.ret, shift: true) } }; press(K.ret) }
check("22 连写 12 行：一行不少", (1...12).allSatisfy { text.contains("第\($0)行") }, text)

text = capture {
    type("- 苹果"); press(K.ret, shift: true); type("香蕉"); press(K.ret, shift: true)
    press(K.ret, shift: true); type("结束"); press(K.ret)
}
check("23 列表自动续行；空项再换行结束列表", text.contains("- 苹果\n- 香蕉\n结束"), text)

section("五 · 排版与标签")
text = capture { type("重点"); press(K.a, cmd: true); press(K.b, cmd: true); press(K.ret) }
check("26a 选中文字按 ⌘B：加粗", text.contains("**重点**"), text)
text = capture { type("前"); press(K.b, cmd: true); type("粗"); press(K.right); press(K.right); type("后"); press(K.ret) }
check("26b 没选中按 ⌘B：插入一对标记，光标在中间", text.contains("前**粗**后"), text)
text = capture { type("不加粗"); press(K.a, cmd: true); press(K.b, cmd: true); press(K.b, cmd: true); press(K.ret) }
check("26c ⌘B 再按一次：去掉加粗", text.contains("不加粗") && !text.contains("**"), text)
text = capture { type("斜"); press(K.a, cmd: true); press(K.i, cmd: true); press(K.ret) }
check("26d ⌘I 斜体（不会触发全局的记一条快捷键）", text.contains("*斜*") && !text.contains("**"), text)
text = capture { type("x = 1"); press(K.a, cmd: true); press(K.e, cmd: true); press(K.ret) }
check("26e ⌘E 代码", text.contains("`x = 1`"), text)
text = capture { type("划重点"); press(K.a, cmd: true); press(K.h, cmd: true, ctrl: true); press(K.ret) }
check("26f ⌃⌘H 高亮", text.contains("==划重点=="), text)
text = capture { type("划掉"); press(K.a, cmd: true); press(K.x, cmd: true, shift: true); press(K.ret) }
check("26g ⇧⌘X 删除线", text.contains("~~划掉~~"), text)

text = capture { type("甲"); press(K.ret, shift: true); type("乙"); press(K.a, cmd: true); press(K.eight, cmd: true, shift: true); press(K.ret) }
check("27a 选中两行按 ⇧⌘8：变成列表", text.contains("- 甲\n- 乙"), text)
text = capture { type("甲"); press(K.ret, shift: true); type("乙"); press(K.a, cmd: true); press(K.seven, cmd: true, shift: true); press(K.ret) }
check("27b 选中两行按 ⇧⌘7：变成编号列表", text.contains("1. 甲\n2. 乙"), text)
text = capture {
    type("甲"); press(K.ret, shift: true); type("乙"); press(K.a, cmd: true)
    press(K.eight, cmd: true, shift: true); press(K.a, cmd: true); press(K.eight, cmd: true, shift: true); press(K.ret)
}
check("27c 再按一次：列表变回普通两行", text.contains("甲\n乙") && !text.contains("- 甲"), text)

text = capture { type("新想法 #选"); pause(0.4); press(K.tab); type("补一句"); press(K.ret) }
check("28a 打 #选 后按 ⇥：补全成已有的标签 #选题", text.contains("新想法 #选题 补一句"), text)
text = capture { type("带个 #全新标签"); press(K.ret) }
check("28b 打一个没有过的标签：直接回车记下", text.contains("带个 #全新标签"), text)

var pressed = true
text = capture {
    type("按钮加粗"); press(K.a, cmd: true)
    pressed = !hasControl("加粗") && pressed                 // 排版按钮平时收着
    pressed = pressButton("排版") && pressed; pause(0.4)
    pressed = pressButton("加粗") && pressed
    pressed = pressButton("记下") && pressed
}
check("29a 工具栏：排版按钮平时收着，点「排版」摆出来，再点「加粗」和「记下」", pressed && text.contains("**按钮加粗**"), "按钮找到并按下：\(pressed)\n\(text)")
text = capture {
    type("一"); press(K.ret, shift: true); type("二"); press(K.a, cmd: true)
    pressed = pressButton("排版") && pressed; pause(0.4)
    pressed = pressButton("编号") && pressed
    pressed = pressButton("标签") && pressed
    type("临时"); press(K.ret)
}
check("29b 工具栏：点「排版」里的「编号」，再点「标签」插入 #", pressed && text.contains("1. 一\n2. 二 #临时"), "按钮找到并按下：\(pressed)\n\(text)")
// 29c / 29d 要核对存进了哪件事：只看「字记下了」看不出点「记到」后选错了事（1.4.0 实测新建了一件「周」，这一项照样通过）
new = added {
    pressCapture(); pause(1.2); type("用按钮换事")
    pressed = pressButton("记到") && pressed
    type("周"); press(K.ret); press(K.ret)
}
check("29c 工具栏：点「记到」打「周」回车，留在正在用的「周报」，不新建「周」",
      pressed && new.count == 1 && new[0].hasPrefix("周报/") && read(new[0]).contains("用按钮换事"), "按钮找到并按下：\(pressed) · 新增 \(new)")
new = added {
    pressCapture(); pause(1.2); type("用按钮换到读书笔记")
    pressed = pressButton("记到") && pressed
    type("读书"); press(K.ret); press(K.ret)
}
check("29d 工具栏：点「记到」打「读书」回车，换到已有的「读书笔记」",
      pressed && new.count == 1 && new[0].hasPrefix("读书笔记/") && read(new[0]).contains("用按钮换到读书笔记"), "按钮找到并按下：\(pressed) · 新增 \(new)")

let beforeDraft = files().count
pressCapture(); pause(1.2); type("没写完的草稿"); press(K.esc); pause(0.6)
check("24a Esc：不记下，输入条收起", files().count == beforeDraft && !barShown, "")
text = capture { press(K.ret) }
check("24b 再按 ⌃⇧⌘I：上次没写完的还在，回车记下", text.contains("没写完的草稿"), text)

// 关闭按钮和草稿提示：鼠标也要有看得见的出口
let beforeClose = files().count
pressCapture(); pause(1.2); type("用关闭按钮关掉")
let closedByButton = pressButton("关闭输入条")
check("24c 点输入条右上角的关闭按钮：不记下，输入条收起", closedByButton && !barShown && files().count == beforeClose, "找到按钮：\(closedByButton)")
pressCapture(); pause(1.2)
let draftMarked = hasControl("清空草稿")
let draftCleared = pressButton("清空草稿")
text = capture { }                                         // 这一次 capture 会再按一次快捷键：先存（现在是空的，不存）再开新的
press(K.esc)
check("24d 再打开时标着「上次没写完的」，点「清空」后草稿没了", draftMarked && draftCleared && files().count == beforeClose, "有草稿提示：\(draftMarked) · 清空：\(draftCleared) · \(text)")
text = capture { type("清空之后新写的"); press(K.ret) }
check("24e 清空后记下的新内容里没有旧草稿", text.contains("清空之后新写的") && !text.contains("用关闭按钮关掉"), text)

pressPanel(); pause(0.8)
check("24f 浮窗顶栏有关闭按钮，长内容的「展开」只在放不下时出现", hasControl("收起浮窗"), "")
let allBefore = files().count
press(K.a, cmd: true); press(K.c, cmd: true); pause(0.4)
check("24g ⌘A 全选 + ⌘C：全部复制，底部出现操作条和回执", clipboard().components(separatedBy: "\n\n").count >= 3 && hasControl("选中的：复制") && files().count == allBefore, "操作条：\(hasControl("选中的：复制"))")
_ = pressButton("取消选择")
let original = Dictionary(uniqueKeysWithValues: files().map { ($0, read($0)) })
press(K.down); press(K.ret); pause(0.9)
check("25a 浮窗里选中一条按 ↩：打开输入条来改", barShown, "Flodea 窗口宽度 \(windows())")
type(" 追加一句"); press(K.ret); pause(0.9)
let edited = files().filter { read($0) != original[$0] }
check("25b 改完回车：改的是原来那条，没有多出新条目",
      edited.count == 1 && files().count == original.count && read(edited.first ?? "").contains("追加一句"),
      "被改的 \(edited) · 条目数 \(original.count) → \(files().count)\n\(edited.first.map(read) ?? "")")
if barShown { press(K.esc) }
if panelShown { pressPanel(); pause(0.6) }

section("六 · 图片与引用")
let picturesBefore = attachments().count
text = capture { type("带一张图"); copyPicture(); press(K.v, cmd: true); pause(0.5); press(K.ret) }
check("31a 粘贴剪贴板里的图：图存进附件、正文里有它的链接",
      text.contains("带一张图") && text.contains("![](../_附件/") && attachments().count == picturesBefore + 1, text)
text = capture { copyPicture(); press(K.v, cmd: true); pause(0.5); press(K.ret) }
check("31b 只有图、不写字也能记下", text.contains("![](../_附件/") && attachments().count == picturesBefore + 2, text)
check("31c 附件目录不会被当成一件「事」", !files().contains { $0.hasPrefix("_附件/") }, "")

text = capture { type("接着上面那条 @"); pause(0.5); press(K.ret); type("往下想"); press(K.ret) }
check("32a 打 @ 回车：插入对最近一条的引用，接着还能写", text.range(of: #"接着上面那条 \[\[\d{8}-\d{6}-\d{3}\|[^\]]+\]\] 往下想"#, options: .regularExpression) != nil, text)
text = capture { type("找旧的 @纯想法"); pause(0.5); press(K.tab); press(K.ret) }
check("32b @ 后接着打字筛选，Tab 选中", text.contains("|纯想法一条]]"), text)
text = capture { type("邮箱 a@b.com 不算引用"); press(K.ret) }
check("32c 邮箱里的 @ 不触发引用", text.contains("邮箱 a@b.com 不算引用") && !text.contains("[["), text)

