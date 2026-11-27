// [INPUT]: 1-安全与按键 · 2-观察与共用 · 3-记与浮窗（finish）
// [OUTPUT]: 第八到十二节（中文输入法〔30a–30c · 30e 先切到搜狗再按 Tab 选事〕· 图片位置与贴到前台 · 用鼠标拖 · 从浏览器抓 · 贴到前台遇到对话框），最后 finish
// [POS]: scripts/e2e/ 的第 5 片，整份的最后
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
section("八 · 中文输入法")
if let pinyin, let abc {
    text = capture {
        use(pinyin)
        spell(nihao); spell(shijie)
        use(abc)
        press(K.ret)
    }
    check("30a 用拼音输入法（\(inputID(pinyin))）打 nihao、shijie：上屏并记下", text.contains("你好") && text.contains("世界"), text)

    text = capture {
        type("前面是直接打的，")
        use(pinyin); spell(nihao)
        use(abc)
        type(" **后面加粗**"); press(K.ret)
    }
    check("30b 中英混着打、带排版标记：一个字不丢", text.contains("前面是直接打的，你好 **后面加粗**"), text)

    new = added {
        pressCapture(); pause(1.2); type("归到用输入法起名的事"); press(K.tab)
        use(pinyin); spell(nihao)
        use(abc)
        press(K.ret); press(K.ret)
    }
    check("30c 选「事」时用输入法打名字：新建了「你好」这件事", new.first?.hasPrefix("你好/") == true, "新增 \(new)")
    TISSelectInputSource(originalInput)
    sogouBeforeTab()
} else {
    print("（没有启用拼音输入法，这一节跳过）")
}

section("九 · 图片位置与贴到前台")
let picsBefore9 = attachments().count
text = capture { type("前后"); press(K.left); copyPicture(); press(K.v, cmd: true); pause(0.5); press(K.ret) }
check("31d 光标停在两个字中间粘贴图片：图插在光标处，不在末尾", shape(text) == "前▣后" && attachments().count == picsBefore9 + 1, "正文「\(shape(text))」\n\(text)")
text = capture { type("丙丁"); press(K.left); copyPicture(); press(K.v, cmd: true); pause(0.5); press(K.delete); pause(0.3); press(K.ret) }
check("31e 粘贴后退格一次：整张图删掉，记下的只有字", shape(text) == "丙丁" && attachments().count == picsBefore9 + 1, "正文「\(shape(text))」 · 附件 \(picsBefore9) → \(attachments().count)")
text = capture { type("甲乙"); press(K.left); copyPicture(); press(K.v, cmd: true); pause(0.5); press(K.delete); pause(0.3); press(K.z, cmd: true); pause(0.3); press(K.ret) }
check("31f 退格删掉后 ⌘Z：图回到原位", shape(text) == "甲▣乙" && attachments().count == picsBefore9 + 2, "正文「\(shape(text))」 · 附件 \(picsBefore9) → \(attachments().count)")

if let pinyin, let abc {
    // 真搜狗在胶囊前、后、两张图之间组字上屏：先贴两张图，在最后打 nihao，← 三下到两张图之间打 shijie，再 ← 三下到最前面打 nihao
    text = capture {
        use(pinyin)
        copyPicture(); press(K.v, cmd: true); pause(0.5)
        copyPicture(); press(K.v, cmd: true); pause(0.5)
        spell(nihao)
        for _ in 0..<3 { press(K.left) }
        spell(shijie)
        for _ in 0..<3 { press(K.left) }
        spell(nihao)
        use(abc)
        press(K.ret)
    }
    let twoPics = imageLinks(text)
    check("30d 搜狗在图片胶囊的前面、两张图之间、后面打拼音上屏：记下后字和图的先后对", shape(text) == "你好▣世界▣你好" && Set(twoPics).count == 2,
          "正文「\(shape(text))」 · 图 \(twoPics.count) 张（不同的 \(Set(twoPics).count) 张）\n\(text)")
    TISSelectInputSource(originalInput); pause(1.0)

    // 浮窗：新的在前，第一张卡片就是上面刚记下的「你好 图 世界 图 你好」。点它来选中，不按 ↓：
    // 浮窗记着上次选中的那条，↓ 是从那条往下走（1.7.2 实测第一次就落到了第二节选过的那条后面）
    pressPanel(); pause(0.8)
    let pf9 = panelFrame()
    click(CGPoint(x: pf9.minX + 200, y: pf9.minY + 116))
    press(K.c, cmd: true); pause(0.4)
    let copied = clipboard()
    let html = NSPasteboard.general.string(forType: .html) ?? ""
    let ghostex = copied.range(of: #"^你好\[Image #1\]\(/[^)\s]+/_附件/[^)\s]+\)世界\[Image #2\]\(/[^)\s]+/_附件/[^)\s]+\)你好$"#, options: .regularExpression) != nil
    check("11d 浮窗里对带图的条目按 ⌘C：纯文字里图在原位写成 [Image #N](完整路径)，同一项里还有内嵌图片的 HTML",
          ghostex && html.components(separatedBy: "data:image/").count == 3, "纯文字：\(copied)\nHTML \(html.count) 字，内嵌图 \(html.components(separatedBy: "data:image/").count - 1) 张")

    // 两步的「贴到前台」：浮窗里 ⌥↩ 备好 → 文本编辑新文档里 ⌥↩ 才贴 → 再按 ⌥↩ 是文本编辑自己的换行
    let logStart = pasteLog().count
    press(K.ret, opt: true); pause(1.0)
    let armedLog = Array(pasteLog().dropFirst(logStart))
    check("35a 浮窗里选中按 ⌥↩：只是备好（日志「备好 1 条」），浮窗收起，什么都没贴",
          armedLog.contains { $0.contains("备好 1 条") } && !armedLog.contains { $0.contains(" 段 · ") } && !panelShown,
          "日志：\(armedLog) · 浮窗还在：\(panelShown)")
    // 未命名的新文档（⌘N）：不要打开一个 .rtf 文件来贴——贴进第一张图时文本编辑会弹「将此文稿转换成RTFD格式吗？」，后面几段都被它挡住（1.7.2 第一次重跑实测）
    let sampleTitle = frontWindow().title
    let textEditBefore = textEditWindows()
    press(K.n, cmd: true)
    for _ in 0..<15 where frontWindow().title == sampleTitle { pause(0.2) }
    pause(0.5)
    let targetTitle = frontWindow().title
    // 只认 ⌘N 之后才有的那个窗口，用完只关它（文本编辑里别人的「未命名」文稿不碰）
    let targetWindow = textEditWindows().first { w in !textEditBefore.contains { CFEqual($0, w) } }
    let targetReady = !targetTitle.isEmpty && targetTitle != sampleTitle && frontText() == ""
    check("35b 文本编辑按 ⌘N 开的未命名新文档（空的）到了前台", targetReady, "前台窗口「\(targetTitle)」（样例是「\(sampleTitle)」） · 里面的字「\(visible(frontText()))」")
    if targetReady {
        // 备好期间叫出开发版自己的输入条：⌥↩ 照旧换行，不贴
        let logBar = pasteLog().count
        text = capture { type("备好时"); press(K.ret, opt: true); type("换行"); press(K.ret) }
        pause(0.5)
        check("35c 备好期间在开发版自己的输入条里按 ⌥↩：是换行，没有贴，文本编辑里还是空的",
              text.contains("备好时\n换行") && !pasteLog().dropFirst(logBar).contains { $0.contains(" 段 · ") } && frontText() == "",
              "记下的：\(text)\n日志：\(Array(pasteLog().dropFirst(logBar))) · 文本编辑「\(visible(frontText()))」")
        // 备好期间搜狗打拼音：打在输入条里，不打进文本编辑的新文档——文档里先有了字，文本编辑会把未命名文档按 RTF 自动存一次，
        // 之后贴进第一张图就弹「将此文稿转换成RTFD格式吗？」，后面几段被它挡住（1.7.2 两次重跑实测）
        text = capture { use(pinyin); spell(nihao); TISSelectInputSource(originalInput); pause(0.6); press(K.ret) }
        check("35d 备好期间用搜狗打 nihao␣：上屏是「你好」，文本编辑里还是空的", text.contains("你好") && frontText() == "", "记下的：\(text)\n文本编辑「\(visible(frontText()))」")
        // 真贴：按下后一个键都不发，等日志里出现这次贴的结果（Flodea 贴的过程中有人按键就会停）
        let logPaste = pasteLog().count
        press(K.ret, opt: true)
        var result: [String] = []
        for _ in 0..<40 {
            pause(0.25)
            result = Array(pasteLog().dropFirst(logPaste))
            if result.contains(where: { $0.contains(" 段 · ") }) { break }
        }
        pause(0.8)
        markOwn()                                                   // Flodea 自己发的 ⌘V 也让系统空闲计时清零：算作我们这边的
        let pasted = frontText()
        let expected = "你好[图 1]\u{FFFC}世界[图 2]\u{FFFC}你好"
        check("35e 文本编辑里按 ⌥↩：文字和两张图按顺序进去（字里留 [图 N]），⌥↩ 还回去，剪贴板放回",
              pasted == expected && result.contains { $0.contains("已还回去（贴了）") } && result.contains { $0.contains("剪贴板已放回") },
              "文本编辑「\(visible(pasted))」\n日志：\(result)")
        pause(3.0)                                                  // 等「已贴到…」的回执收起
        let logAfter = pasteLog().count
        let beforeNewline = frontText()
        press(K.ret, opt: true); pause(0.8)
        let afterNewline = frontText()
        check("35f 贴完再按 ⌥↩：是文本编辑自己的换行，没有再贴",
              afterNewline == beforeNewline + "\n" && pasteLog().count == logAfter,
              "之前「\(visible(beforeNewline))」 → 之后「\(visible(afterNewline))」 · 新的日志 \(Array(pasteLog().dropFirst(logAfter)))")
    }
    if let targetWindow { closeWithoutSaving(targetWindow, targetTitle) }
    TISSelectInputSource(originalInput)
    // 回到样例文档继续（下面的节点在它上面点）
    _ = bringToFront("TextEdit", opening: sample, bundle: "com.apple.TextEdit")
} else {
    print("（没有启用拼音输入法，30d、11d、35 跳过）")
}

section("十 · 用鼠标拖")
press(K.right)                                                   // 样例文档里不留选区，免得开输入条时抓成摘录
pressCapture(); pause(1.2); type("拖动测试")
var b0 = barFrame()
var did = drag(from: CGPoint(x: b0.midX, y: b0.minY + 26 + 4), by: CGVector(dx: 80, dy: 40))   // 卡片顶部留白（窗口四周 26 是阴影的空白）
var b1 = barFrame()
check("36a 输入条：真鼠标按住卡片顶部留白拖 80×40，窗口跟着挪", did && b1.minX - b0.minX > 50 && b1.minY - b0.minY > 20, "按下了：\(did) · 挪了 \(moved(b0, b1))")
did = drag(from: CGPoint(x: b1.minX + 26 + 60, y: b1.minY + 26 + 26), by: CGVector(dx: 60, dy: 0))   // 输入框里（16b 点回输入框的同一处）
var b2 = barFrame()
check("36b 输入条：在输入框里拖，窗口不动", did && b2 == b1, "按下了：\(did) · 挪了 \(moved(b1, b2))")
press(K.a, cmd: true); press(K.delete); press(K.esc); pause(0.6)          // 清掉字再收起，不留草稿

pressPanel(); pause(0.8)
let p0 = panelFrame()
did = drag(from: CGPoint(x: p0.midX, y: p0.minY + 5), by: CGVector(dx: -60, dy: 40))           // 顶栏上边的留白
let p1 = panelFrame()
check("36c 浮窗：真鼠标按住顶栏上边的留白拖，窗口跟着挪", did && p0.minX - p1.minX > 35 && p1.minY - p0.minY > 20, "按下了：\(did) · 挪了 \(moved(p0, p1))")
let before36 = Dictionary(uniqueKeysWithValues: files().map { ($0, read($0)) })
did = drag(from: CGPoint(x: p1.minX + 200, y: p1.minY + 116), by: CGVector(dx: 60, dy: 30))   // 第一张卡片的文字区（15c 点的同一处）
let p2 = panelFrame()
check("36d 浮窗：在卡片上拖，窗口不动，条目没被改", did && p2 == p1 && Dictionary(uniqueKeysWithValues: files().map { ($0, read($0)) }) == before36,
      "按下了：\(did) · 挪了 \(moved(p1, p2))")
_ = drag(from: CGPoint(x: p2.midX, y: p2.minY + 5), by: CGVector(dx: p0.minX - p2.minX, dy: p0.minY - p2.minY))   // 拖回原处
if panelShown { pressPanel(); pause(0.6) }

section("十一 · 从浏览器抓")
if bringToFront("Google Chrome", opening: page, bundle: "com.google.Chrome") {
    let isOurs = frontWindow().title.contains("Flodea E2E Sample")
    if isOurs {
        press(K.a, cmd: true)
        new = added { pressCapture(); pause(1.5) }
        let text = new.first.map(read) ?? "没有新文件"
        check("17a Chrome 里选中网页文字：摘录落盘", new.count == 1, text)
        check("17b 粗体、斜体、代码、列表都转成 Markdown",
              text.contains("**bold claim**") && text.contains("*nuance*") && text.contains("`code`") && text.contains("- one"), "")
        check("17c 记下了网址和网页标题", text.contains("url: file://") && text.contains("title: Flodea E2E Sample"), "")
        press(K.esc)
        if frontWindow().title.contains("Flodea E2E Sample") { press(K.w, cmd: true) }       // 只关自己开的那个标签
    } else {
        check("17 Chrome 当前标签不是测试页，跳过以免动到别的页面", false, "窗口标题：\(frontWindow().title)")
    }
} else {
    check("17 Chrome 没能到前台", false, "")
}

TISSelectInputSource(originalInput)
// 回到样例文档（探针和第十二节都在文本编辑上做；不在浏览器里开输入条，免得抓到别的网页）
_ = bringToFront("TextEdit", opening: sample, bundle: "com.apple.TextEdit")
press(K.right)
section("十二 · 贴到前台遇到对话框")
dialogSection()
_ = bringToFront("TextEdit", opening: sample, bundle: "com.apple.TextEdit")
press(K.right)
probe("「\(currentSection)」之后")
finish()
