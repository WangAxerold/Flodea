// [INPUT]: DraftBox（没记下的内容存到硬盘，流程在 Drafts.swift）· Model（含 shown：未分组按界面语言写）/ KeyPanel / Editor / PictureStrip 与 FreshLink（Pictures.swift）/ KeysButton · KeysGrid · Shortcuts（快捷键卡片）/ IconButton / Ink / t() / ThingPicker（选事的胶囊）/ FlodeaCore 的 NoteStore 与 Markup
// [OUTPUT]: （1.11.0）打过没记下的边打边存：停手 0.5 秒落盘（state.$words 去抖）、点别处收起和程序退出立刻存，记下 / 清空 / 改已有的 Esc 清掉；下次打开先接上次没记下的（resume，最上面一行「上次没改完，接着改」+「放弃」）·
//           BarLook（卡片四周的留白、最下面一行、排版行和快捷键卡片的尺寸，只在这里定）· CaptureBar：输入条（toggleFormatting：Aa 展开 / 收起排版行）。记新的（摘录已先存盘，回车把我的话并进去；没有摘录就存一条想法）和改已有的，共用这一个；图片插在光标处、存在原位（1.6.0：add / remove / storeFresh 在 Pictures.swift，正文里图就是链接，改已有的不再把图挪到最后）；钉住（pinned：点别处、切 App 都不收起，收起时复位；refocus 把键盘拿回已开着的输入条；1.8.0 起钉住只靠图钉按钮亮起来表示、读屏说「已钉住」，最上面不写字，钉住前后高度不变）；拖着挪（1.5.1：整张卡片除了按钮和输入框都能抓，WindowDragGesture；spot 记下拖到过的地方，之后记新的都摆在那儿直到程序退出，一次打开期间只在打开时摆一次）；handle（窗口那一层先看的按键，选事时一律不接）· commandKey（输入法放行、编辑器要执行命令前交回来的按键，选事用）· CaptureState（含选事按键的去向 pick，纯逻辑）· keys（KeysHover：快捷键卡片开没开，键盘按钮报悬停；收起时一起收）
// [POS]: FlodeaApp/Capture 的窗口与流程；文字编辑和排版在 Editor，由 main 在按下快捷键或浮窗要求修改时叫出
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import Combine
import FlodeaCore
import SwiftUI
import UniformTypeIdentifiers

/// 输入条里的一张图：已经在磁盘上的（正文里本来就有的链接），或刚加、还没存的（正文里先用 FreshLink 占位）。
/// 图在哪由正文里链接的位置决定（1.6.0），这里只记「这个链接对应哪张图」。
struct Attachment {
    enum Origin {
        case saved                      // 正文里的链接就是它
        case fresh(Picture)             // 记下时才写进「_附件」，换掉临时链接
    }
    let origin: Origin
    let image: NSImage?
}

final class CaptureState: ObservableObject {
    @Published var excerpt = ""
    @Published var words = ""                      // 正文：图片在原位写成 `![](链接)`（还没存的图是临时链接）
    var pictures: [String: Attachment] = [:]        // 链接 → 图；只增不减（剪掉再粘回、撤回都还找得到），收起时清
    @Published var hovered: String?                 // 鼠标停在哪张图上（胶囊或缩略图），两处一起亮
    @Published var thing = ""                        // 记到哪件事（目录名）；叫出时换成上次用的那件
    @Published var editing = false                  // 在改一条已有的，而不是记新的
    @Published var fromDraft = false                // 输入框里的是上次没记下的草稿
    @Published var resumed = false                  // 接在条目上、上次没记下的（程序被关掉前没记下的补话或改动，1.11.0）
    @Published var picking = false                  // 正在选「事」
    @Published var formatting = false               // 排版按钮展开着（每次叫出都先收起）
    @Published var pinned = false                   // 钉住：点别处、切到别的 App 都不收起；一收起就复位（1.5.0）
    @Published var query = "" { didSet { highlight = startingHighlight } }
    @Published var highlight = 0                    // 候选列表里高亮的那一项（选事、选标签、选引用共用）
    @Published var suggest: Suggest? { didSet { if suggest != oldValue { highlight = 0 } } }
    @Published var focus = 0                        // 每次叫出加一，编辑器据此接管键盘
    @Published var height: CGFloat = 20
    var things: [String] = []                       // 全部的事，最近记过的在前
    var shown: (String) -> String = { $0 }          // 事在界面上怎么写（未分组按界面语言写，别的照目录名）
    var chipFrames: [CGRect] = []                   // 选事时每个胶囊摆在哪（按候选的顺序），上下走一行要用
    var tags: [String] = []                         // 已有的全部标签，常用的在前
    var notes: [Note] = []                          // 可以被 @ 的条目，新的在前
    var editingID = ""                              // 正在改的那一条，不能引用自己
    weak var editor: EditorTextView?

    /// 选事时高亮先落在哪：没打字时停在正在用的那件上（回车等于不换）；
    /// 打了字就是想换，落在第一件筛到的、不是正在用的已有的事上；
    /// 已有的只筛到正在用的那件，就留在它上面；一件已有的都没筛到，才落在「新建」上。
    /// （1.4.2 前打了字一律跳过正在用的那件，只筛到它时就落到「新建」，打「周」新建了一件「周」）
    var startingHighlight: Int {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { return 0 }
        let candidates = options
        return candidates.firstIndex { !$0.isNew && $0.name != thing } ?? candidates.firstIndex { !$0.isNew } ?? 0
    }

    /// 选「事」时的候选：正在用的那件排第一，其余按最近记过的先后，一件不落；
    /// 打了字就按名字筛，输入的名字不存在时末尾多一项「新建」。
    var options: [(name: String, isNew: Bool)] {
        let q = query.trimmingCharacters(in: .whitespaces)
        let ordered = things.contains(thing) ? [thing] + things.filter { $0 != thing } : things
        let hits = ordered.filter { q.isEmpty || $0.localizedCaseInsensitiveContains(q) || shown($0).localizedCaseInsensitiveContains(q) }
            .map { (name: $0, isNew: false) }
        // 磁盘不分大小写，只差大小写的不算新名字；未分组在界面上的叫法（「Inbox」「未分组」）也不算
        let exists = things.contains { $0.caseInsensitiveCompare(q) == .orderedSame || shown($0).caseInsensitiveCompare(q) == .orderedSame }
        return q.isEmpty || exists ? hits : hits + [(name: q, isNew: true)]
    }

    /// 正在打 #词 时：含已打部分的已有标签。已经打全了就不再提示。
    var tagOptions: [String] {
        guard !picking, case .tag(let prefix) = suggest else { return [] }
        return tags.filter { $0 != prefix && (prefix.isEmpty || $0.localizedCaseInsensitiveContains(prefix)) }
    }

    /// 正在打 @词 时：可以引用的条目，新的在前；接着打字就按内容筛。
    var mentionOptions: [Note] {
        guard !picking, case .mention(let prefix) = suggest else { return [] }
        return Array(notes.filter { $0.id != editingID && $0.matches(prefix) }.prefix(50))      // 列表能滚；再多就接着打字筛
    }

    /// 选事时一个按键的去向。moved = 已在胶囊之间走了一步（highlight 已改）；nil = 不归选事管，照常进输入框去筛。
    enum PickOutcome: Equatable { case moved, choose(String), leave }

    /// 选事时的按键：← → 和 Tab（⇧Tab 往回）在胶囊之间按顺序走，↑↓ 换一行，回车选定，Esc 退出。
    /// 只认键码、不看别的修饰键（⇧↓ 和 ↓ 一样换一行），和 1.4.3 以前在窗口那一层接的时候一样。
    func pick(key code: UInt16, back: Bool) -> PickOutcome? {
        let count = options.count
        switch code {
        case Key.right: highlight = ChipGrid.step(from: highlight, by: 1, count: count)
        case Key.left: highlight = ChipGrid.step(from: highlight, by: -1, count: count)
        case Key.tab: highlight = ChipGrid.step(from: highlight, by: back ? -1 : 1, count: count)
        case Key.down: highlight = ChipGrid.row(from: highlight, by: 1, frames: Array(chipFrames.prefix(count)))
        case Key.up: highlight = ChipGrid.row(from: highlight, by: -1, frames: Array(chipFrames.prefix(count)))     // 筛掉的胶囊留下的旧位置不算
        case Key.escape: return .leave
        case _ where Key.enter.contains(code): return highlight < count ? .choose(options[highlight].name) : .moved
        default: return nil
        }
        return .moved
    }

    var canSave: Bool {
        editing || !excerpt.isEmpty || !words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 正文里的图，按先后（编号就按这个数）。
    var shots: [String] { Markup.images(in: words) }

    /// 输入框里现在的字和打开时不一样（首尾空白不算）= 有没存的内容。
    static func hasUnsaved(_ text: String, baseline: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines) != baseline
    }
}

final class CaptureBar {
    var onClose: () -> Void = {}

    let model: Model                                // 不设 private：图片那几个函数在 Pictures.swift 里
    let state = CaptureState()                      // 不设 private：单测要摆出选事的状态
    /// 卡片四周留的空白：给卡片自己画的阴影留地方，窗口边缘不会把阴影切掉。
    static let margin: CGFloat = 26
    static let height: CGFloat = 640                // 卡片最多能长多高（快捷键卡片也挂在这个范围里）
    let panel = KeyPanel(size: NSSize(width: 440 + margin * 2, height: height + margin * 2), shadow: false)     // 不设 private：单测要看它能不能拖
    // 下面四个不设 private：草稿落盘那几个函数在 Drafts.swift 里
    var saved: Note?                                // 已经在磁盘上的那一条（刚抓的摘录，或正在改的条目）
    var draft = ""                                  // 上次按 Esc 时没记下的想法（正文，图在原位），下次记想法时还在
    var draftPictures: [String: Attachment] = [:]
    var baseline = ""                               // 打开时的正文（含图）；现在和它不一样 = 有没存的内容
    let drafts: DraftBox?                           // 没记下的内容存到硬盘的哪里（1.11.0）；nil = 不存（预览、不关心草稿的单测）
    var live = false                                // 这次打开还没结束：只在这期间往硬盘存草稿
    private var autosave: AnyCancellable?
    var choosingFile = false                        // 不设 private：选图（Pictures.swift）要设它                // 正在系统的选文件窗口里，这时的点击不算「点别处」
    private var placed: NSPoint?                    // 这次打开时摆在哪（窗口左上角）；收起时不在这儿了 = 被拖过
    private(set) var spot: NSPoint?                 // 拖到过的地方（窗口左上角），之后记新的都摆在这儿，直到程序退出（1.5.1）
    private var clicks: Any?
    private var ownClicks: Any?                     // 点在本程序别的窗口上（比如浮窗）
    let keys = KeysHover()                          // 快捷键卡片开没开（键盘按钮报悬停）

    init(model: Model, drafts: DraftBox? = nil) {
        self.model = model
        self.drafts = drafts
        state.shown = { [weak model] in model?.shown($0) ?? $0 }
        let view = CaptureBarView(state: state, keymap: model.keymap, keysHover: keys, actions: .init(
            commit: { [weak self] in self?.commit() },
            pick: { [weak self] in self?.togglePicking() },
            choose: { [weak self] in self?.choose($0) },
            acceptTag: { [weak self] in self?.acceptTag($0) },
            acceptMention: { [weak self] in self?.acceptMention($0) },
            dropExcerpt: { [weak self] in self?.dropExcerpt() },
            add: { [weak self] in self?.add($0) },
            remove: { [weak self] link in self?.remove(link) },
            choosePictures: { [weak self] in self?.choosePictures() },
            close: { [weak self] in self?.cancel() },
            clearDraft: { [weak self] in self?.clearDraft() },
            discardResumed: { [weak self] in self?.discardResumed() },
            toggleFormatting: { [weak self] in self?.toggleFormatting() },
            commandKey: { [weak self] in self?.commandKey($0) ?? false }))
        panel.contentView = FirstClickView(rootView: view)
        panel.onKey = { [weak self] in self?.handle($0) ?? false }
        guard drafts != nil else { return }
        restore()
        // 边打边存：停手 0.5 秒落盘（图随正文一起变，看正文就够）
        autosave = state.$words.dropFirst().debounce(for: .milliseconds(500), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.persist() }
    }

    var isVisible: Bool { panel.isVisible }

    /// 记新的。有摘录就先存盘，输入条里再补话；没有摘录时，上次没记下的草稿还在。pinned = 以钉住的状态打开（「记一条并钉住」的快捷键）。
    func show(excerpt: String, source: Source, pinned: Bool = false) {
        if excerpt.isEmpty, let (draft, pictures, note) = takePending() {     // 上次接在条目上、没记下的：接着那一条
            return resume(note, words: draft.words, pictures: pictures, editing: draft.editing, pinned: pinned, beside: nil)
        }
        state.resumed = false
        state.editing = false
        state.pinned = pinned
        state.editingID = ""
        state.excerpt = excerpt
        state.pictures = excerpt.isEmpty ? draftPictures : [:]
        state.words = excerpt.isEmpty ? draft : ""
        state.fromDraft = excerpt.isEmpty && !draft.isEmpty
        baseline = ""
        state.thing = model.lastThing
        saved = excerpt.isEmpty ? nil : try? model.store.add(thing: state.thing, excerpt: excerpt, source: source)
        present(at: nil)
    }

    /// 改一条已有的。beside = 浮窗的位置，输入条贴在它旁边。
    func edit(_ note: Note, beside: NSRect) {
        if isVisible { commit() }
        if let (draft, pictures) = drafts?.read(note: note.id) {       // 这一条上次没改完：接着改
            return resume(note, words: draft.words, pictures: pictures, editing: true, pinned: false, beside: beside)
        }
        state.resumed = false
        state.editing = true
        state.pinned = false
        state.fromDraft = false
        state.editingID = note.id
        state.excerpt = note.excerpt
        // 正文原样带进来，图在原来的位置（1.6.0 前拆成「文字 + 一排图」，存的时候图全挪到了最后）
        state.pictures = savedPictures(of: note)
        state.words = note.words
        baseline = note.words
        state.thing = note.thing
        saved = note
        present(at: beside)
    }

    /// 只摆出来给人看，不接管键盘、不监听点击。截图自检用。
    func preview(excerpt: String, words: String, pictures: [Picture], suggest: Suggest?, thing: String? = nil, picking: Bool = false, thenStopPicking: Bool = false, look: String = "", highlight: Int = 0, moves: [String] = [], query: String = "", hover: Int = 0) {
        let looks = Set(look.split(separator: ",").map(String.init))       // 可以叠着摆：format,pinned
        state.editing = looks.contains("edit")
        state.formatting = looks.contains("format")
        state.fromDraft = looks.contains("draft")
        state.pinned = looks.contains("pinned")
        state.excerpt = excerpt
        // 预览：正文里写的完整路径当作已有的图；另给的图接在最后
        var known = Dictionary(Markup.images(in: words).map { ($0, Attachment(origin: .saved, image: NSImage(contentsOfFile: $0))) }, uniquingKeysWith: { a, _ in a })
        var text = words
        for picture in pictures {
            let link = FreshLink.make()
            known[link] = Attachment(origin: .fresh(picture), image: NSImage(data: picture.data))
            text += Markup.imageLine(link)
        }
        state.pictures = known
        state.words = text
        state.thing = thing ?? model.lastThing
        state.things = model.store.recentThings()
        state.picking = picking
        if picking { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.state.query = query } }      // 相当于在选事时打了这几个字
        if thenStopPicking { DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self.state.picking = false } }
        state.tags = model.tags
        state.notes = model.notes.sorted { $0.id > $1.id }
        place(nil)
        panel.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.state.suggest = suggest }     // 等编辑器报完自己的状态再盖上
        if highlight > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self.state.highlight = highlight } }
        if hover > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self.state.hovered = self.state.shots.dropFirst(hover - 1).first } }
        if KeysButton.alwaysOpen {                      // 快捷键卡片：摆好之后再走按钮报悬停的同一个函数打开
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self.keys.hover(true) }
        }   // 相当于鼠标停在第几张图上   // 相当于按了几下 ↓，看列表跟不跟着滚
        // 选事时依次走几步（down / up / left / right / tab），走的是真按键会走的同一个函数，只是不经过键盘
        let codes = ["down": Key.down, "up": Key.up, "left": Key.left, "right": Key.right, "tab": Key.tab]
        for (order, move) in moves.compactMap({ codes[$0] }).enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9 + Double(order) * 0.1) { _ = self.pickKey(move, back: false) }
        }
    }

    func present(at beside: NSRect?) {                  // 不设 private：接着上次没记下的（Drafts.swift）也走它
        state.picking = false
        state.formatting = false
        state.query = ""
        state.suggest = nil
        model.reload()
        state.things = model.store.recentThings()
        state.tags = model.tags
        state.notes = model.notes.sorted { $0.id > $1.id }
        place(beside)
        panel.makeKeyAndOrderFront(nil)
        state.focus += 1
        live = true
        clicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.clickedElsewhere()
        }
        // 点在本程序别的窗口上（从浮窗双击进来改一条，再去点浮窗）也算点别处；全局监听收不到自己程序里的点击
        ownClicks = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            if let self, event.window !== self.panel { self.clickedElsewhere() }
            return event
        }
    }

    /// 点了别处（切窗口、截图、去看参考资料都算）。
    /// 钉住了，或有没存的内容：输入条原样留着，不替他存、也不消失，回来接着写。都不是：收起（摘录早已存好）。
    func clickedElsewhere() {
        if choosingFile || state.pinned || hasUnsaved { return }
        close()
    }

    /// 打开输入条的快捷键（任一个）按下时先问这里。输入条开着、且已钉住或这次要钉住：
    /// 就地钉住、把键盘拿回来，已经打的字和光标的位置原样留着，返回 true。返回 false = 照原来的流程走（存下开着的、开一条新的）。
    func refocus(pinning: Bool) -> Bool {
        guard isVisible, state.pinned || pinning else { return false }
        state.pinned = true
        panel.makeKeyAndOrderFront(nil)             // 编辑器一直是这个窗口的第一响应者，不用再交一次焦点、也不挪光标
        return true
    }

    private var hasUnsaved: Bool {
        let typing = state.picking ? state.words : (state.editor?.markdown ?? state.words)     // 拼音还在组字也算在写；图算在正文里
        return CaptureState.hasUnsaved(typing, baseline: baseline)
    }

    /// 存下我的话和图（有摘录就并进同一条；改已有的就写回原条），然后收起。
    /// 图在正文里的位置就是存下的位置：还没存的图这时才写进「_附件」，临时链接原地换成真链接（1.6.0）。
    func commit() {
        live = false                                // 这次打开到此为止：后面不再往硬盘存
        let text = state.words.trimmingCharacters(in: .whitespacesAndNewlines)
        var note = saved
        if note == nil, !text.isEmpty { note = try? model.store.add(thing: state.thing, words: Markup.strippingImages(text)) }
        if let current = note, state.editing || !text.isEmpty {
            let words = storeFresh(in: text, for: current)
            let wouldBeEmpty = words.isEmpty && current.excerpt.isEmpty         // 改成一条空的 = 没改
            if !wouldBeEmpty, words != current.words {
                // 改已有的才算「改过」（文件头记 edited）；刚记下的一条补上话和图是记，不是改
                if state.editing { try? model.store.edit(current) { $0.words = words } } else { try? model.store.update(current) { $0.words = words } }
                let kept = Markup.images(in: words)
                for removed in current.images where !kept.contains(removed) {     // 被拿掉的图一起进废纸篓
                    try? model.store.trashAttachment(removed, of: current)
                }
            }
        }
        if let note = saved { drafts?.clear(note: note.id) } else { draft = ""; draftPictures = [:]; drafts?.clear(note: nil) }
        close()
    }

    /// Esc。记想法时：没写完的留作草稿，下次还在。补摘录或改已有的时：放弃这次打的字。
    private func cancel() {
        live = false
        if let note = saved {
            drafts?.clear(note: note.id)            // 放弃这次打的字：硬盘上那份也不要了
        } else {
            draft = state.words.trimmingCharacters(in: .whitespacesAndNewlines)
            draftPictures = state.pictures
            if draft.isEmpty { drafts?.clear(note: nil) }
            else { drafts?.write(Draft(note: nil, words: draft), pictures: freshPictures(in: draft), announce: true) }
        }
        close()
    }

    private func close() {
        persist(announce: true)                     // 点别处收起：最后一下改动不等 0.5 秒（记下和 Esc 已先结束了这次打开，这里不再写）
        live = false
        if let clicks { NSEvent.removeMonitor(clicks) }
        if let ownClicks { NSEvent.removeMonitor(ownClicks) }
        clicks = nil
        ownClicks = nil
        saved = nil
        state.pinned = false                        // 下次用「记一条」打开时不钉住
        panel.orderOut(nil)
        keys.hover(false)                           // 窗口收了：快捷键卡片跟着收，下次打开不带着
        model.reload()
        onClose()
    }

    // MARK: - 按键（换行和排版归编辑器；全选、粘贴、撤销归 KeyPanel）

    /// 窗口这一层先看的按键（KeyPanel.onKey）。返回 true = 接走了，输入框和输入法都看不到它。
    /// 选事时一律不接：在这里接走 ⇧Tab、⇧↓ 这类键，输入法只看到 Shift 按下又松开，当成单按 Shift，
    /// 搜狗就切成了英文（1.4.2 实测 E3a / E3b）。选事的按键改由输入框先交给输入法，输入法不要，
    /// 编辑器要执行命令时再经 commandKey 回到这里。
    func handle(_ event: NSEvent) -> Bool {
        let code = event.keyCode
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if state.picking { return false }
        let suggestions = state.tagOptions.count + state.mentionOptions.count          // 两种候选不会同时出现
        if suggestions > 0, flags.isEmpty,
           navigate(code, count: suggestions, cancel: { self.state.suggest = nil }, accept: {
               if !self.state.tagOptions.isEmpty { self.acceptTag(self.state.tagOptions[$0]) }
               else { self.acceptMention(self.state.mentionOptions[$0]) }
           }) { return true }
        switch (code, flags) {
        case (_, []) where Key.enter.contains(code), (_, .command) where Key.enter.contains(code): commit()
        case (Key.tab, []): togglePicking()
        case (Key.escape, []): cancel()
        case (Key.delete, .command) where canDropExcerpt && state.words.isEmpty: dropExcerpt()
        default: return false
        }
        return true
    }

    /// 输入法放过来的按键，编辑器正要执行它对应的命令（插入 Tab、换行、移动光标、取消……）时先问这里。
    /// 选事时归选事：返回 true，编辑器就不再执行（不会往筛选框里插 Tab、换行）。打字不会走到这里，照常进输入框去筛。
    func commandKey(_ event: NSEvent) -> Bool {
        guard state.picking else { return false }
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        return pickKey(event.keyCode, back: flags == .shift)
    }

    private func pickKey(_ code: UInt16, back: Bool) -> Bool {
        switch state.pick(key: code, back: back) {
        case nil: return false
        case .moved: break
        case .leave: togglePicking()
        case .choose(let thing): choose(thing)
        }
        return true
    }

    /// 标签和引用的候选列表的按键：↑↓ 移动，回车或 Tab 选定，Esc 退出。
    private func navigate(_ code: UInt16, count: Int, cancel: () -> Void, accept: (Int) -> Void) -> Bool {
        switch code {
        case Key.down: state.highlight = count == 0 ? 0 : (state.highlight + 1) % count
        case Key.up: state.highlight = count == 0 ? 0 : (state.highlight - 1 + count) % count
        case Key.escape: cancel()
        case Key.tab, _ where Key.enter.contains(code):
            if state.highlight < count { accept(state.highlight) }
        default: return false
        }
        return true
    }

    /// 不要上次留下的草稿了（「清空」按钮；不设 private：单测调它，进程里按不到 SwiftUI 的按钮）。
    func clearDraft() {
        draft = ""
        draftPictures = [:]
        drafts?.clear(note: nil)
        state.words = ""
        state.pictures = [:]
        state.fromDraft = false
        state.focus += 1
    }

    /// Aa：在最下面一行的下方展开 / 收起排版行。按钮点的就是它（单测也调它，进程里按不到 SwiftUI 的按钮）。
    func toggleFormatting() {
        state.formatting.toggle()
    }

    private func togglePicking() {
        state.picking.toggle()
        state.query = ""
        state.focus += 1
    }

    private func choose(_ thing: String) {
        try? model.store.createThing(thing)
        if let note = saved { saved = try? model.store.move(note, to: thing) }
        state.thing = saved?.thing ?? thing
        state.things = model.store.recentThings()
        state.picking = false
        state.query = ""
        state.focus += 1
        if !state.editing { model.lastThing = state.thing }
        model.reload()
    }

    private func acceptTag(_ tag: String) {
        guard case .tag(let prefix) = state.suggest else { return }
        state.editor?.acceptTag(tag, replacing: prefix)
    }

    private func acceptMention(_ note: Note) {
        guard case .mention(let prefix) = state.suggest else { return }
        state.editor?.acceptReference(Markup.reference(to: note), replacing: prefix)
    }

    /// 只有刚抓的摘录能丢；正在改的已有条目不能这样删。
    private var canDropExcerpt: Bool { saved != nil && !state.editing }

    private func dropExcerpt() {
        guard canDropExcerpt, let note = saved else { return }
        try? model.store.trash(note)
        drafts?.clear(note: note.id)
        saved = nil
        state.excerpt = ""
        model.reload()
    }

    // MARK: - 位置：记新的贴着鼠标，拖过之后摆在拖到的地方；改已有的贴在浮窗旁边。内容向下长，整窗不出屏幕
    // 一次打开期间只在打开时摆一次：钉住后切走再回来、展开收起排版、输入条变高，位置都不动（窗口一直是最高时的大小，内容在里面往下长）

    private func place(_ beside: NSRect?) {
        remember()
        let mouse = NSEvent.mouseLocation
        let anchor = beside.map { NSPoint(x: $0.minX, y: $0.maxY) } ?? mouse
        let screen = NSScreen.screens.first { $0.frame.contains(anchor) } ?? NSScreen.main
        let bounds = screen?.visibleFrame ?? .zero
        let size = panel.frame.size
        let margin = Self.margin                                // 窗口比卡片大这么一圈，下面算的都是卡片的位置
        var x = mouse.x + 12, top = mouse.y - 12
        if let beside {
            x = beside.minX - (size.width - margin * 2) - 6     // 优先放浮窗左边，放不下就放右边
            if x < bounds.minX + 8 { x = beside.maxX + 6 }
            top = beside.maxY - 30
        } else if let spot, let screen, screen.frame.contains(NSPoint(x: spot.x + margin, y: spot.y - margin)) {
            x = spot.x + margin; top = spot.y - margin          // 拖到过的地方（鼠标在另一块屏幕上时照旧贴着鼠标）
        }
        x = min(max(x, bounds.minX + 8), bounds.maxX - (size.width - margin * 2) - 8)
        top = min(max(top, bounds.minY + (size.height - margin * 2) + 8), bounds.maxY - 8)
        placed = NSPoint(x: x - margin, y: top + margin)
        panel.setFrameTopLeftPoint(placed!)
    }

    /// 再摆之前：窗口不在上次摆的地方了，就是被拖过，记下拖到的地方。
    private func remember() {
        let now = NSPoint(x: panel.frame.minX, y: panel.frame.maxY)
        if let placed, now != placed { spot = now }
    }
}

/// 卡片四周的留白（1.9.2 下边收到 12）、最下面一行、排版行和快捷键卡片的尺寸（1.5.0 定稿）。键盘按钮是参照物，不跟着变（图标 13 点、点击区域 26 点）。
enum BarLook {
    static let glyph: CGFloat = 12          // 左边四个（# @ 图片 Aa）和排版行的图标点数
    static let pinGlyph: CGFloat = 11       // 图钉的图标点数（和键盘按钮看起来一样大）
    static let hit: CGFloat = 26            // 每个按钮的点击区域（正方形边长）
    static let box: CGFloat = 24            // 悬停 / 生效时浮出的淡底（正方形边长），键盘按钮也用它
    static let gap: CGFloat = 2             // 左边四个之间、排版行各按钮之间的间距
    static let keysGap: CGFloat = 8         // 快捷键卡片和输入条之间的缝
    static let pad: CGFloat = 16            // 卡片上、左、右的留白
    // 卡片下边的留白比上边少 4 点（1.9.2）：最下面一行的图标 12 点摆在 26 点的点击区里，字形底比点击区底高约 6.5 点，
    // 下边也留 16 的话，图标底到下沿 22.5 点、字顶到上沿 18.5 点，看着下边空。收到 12，两边都是 18.5
    static let bottom: CGFloat = 12
}

private struct CaptureBarView: View {
    struct Actions {
        let commit: () -> Void
        let pick: () -> Void
        let choose: (String) -> Void
        let acceptTag: (String) -> Void
        let acceptMention: (Note) -> Void
        let dropExcerpt: () -> Void
        let add: ([Picture]) -> Void
        let remove: (String) -> Void
        let choosePictures: () -> Void
        let close: () -> Void
        let clearDraft: () -> Void
        let discardResumed: () -> Void
        let toggleFormatting: () -> Void
        let commandKey: (NSEvent) -> Bool
    }

    @ObservedObject var state: CaptureState
    @ObservedObject var keymap: Keymap              // 钉住按钮和快捷键卡片里写出「记一条并钉住」现在是哪个组合
    @ObservedObject var keysHover: KeysHover        // 键盘按钮悬停着：快捷键卡片挂在输入条下面
    let actions: Actions
    @State private var excerptHeight: CGFloat = 16
    @State private var barHeight: CGFloat = 0        // 卡片（输入条）多高，算快捷键卡片下面还剩多少地方
    @State private var cardHeight: CGFloat = 0       // 快捷键卡片现在多高

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SwiftUI.Group {
                if state.editing { status }             // 钉住不在这里写字：只靠最下面一行的图钉亮起来，钉住前后高度不变（1.8.0）
                if state.fromDraft { draftNotice }
                if state.resumed { resumedNotice }
                if !state.excerpt.isEmpty { excerpt }
                Editor(text: state.picking ? $state.query : $state.words, height: $state.height, focus: state.focus,
                       onReady: { state.editor = $0 }, placeholder: placeholder,
                       onSuggest: { state.suggest = $0 }, onPictures: actions.add, onCommandKey: actions.commandKey,
                       image: { state.pictures[$0]?.image }, hovered: state.hovered,
                       onHover: { if state.hovered != $0 { state.hovered = $0 } })
                    .frame(height: state.height)
            }
            .padding(.trailing, 22)                 // 右上角留给关闭按钮
            if !state.picking, !state.shots.isEmpty {        // 编号缩略图排：和字里的胶囊一一对应
                PictureStrip(links: state.shots, image: { state.pictures[$0]?.image }, hovered: $state.hovered, remove: actions.remove)
            }
            if state.picking {
                ThingChips(options: state.options, current: state.thing, highlight: state.highlight, shown: state.shown,
                           report: { frames in state.chipFrames = frames.sorted { $0.key < $1.key }.map(\.value) },
                           pick: { actions.choose(state.options[$0].name) })
            } else if !state.tagOptions.isEmpty {
                choices(state.tagOptions.map { ("#" + $0, "") }) { actions.acceptTag(state.tagOptions[$0]) }
            } else if !state.mentionOptions.isEmpty {
                choices(state.mentionOptions.map { (Markup.alias(for: $0), state.shown($0.thing)) }) { actions.acceptMention(state.mentionOptions[$0]) }
            }
            VStack(alignment: .leading, spacing: 4) {
                toolbar
                if state.formatting { formatRow }     // 排版行向下展开，Aa 是它的开关；最下面那一行不因它变
            }
        }
        .padding(EdgeInsets(top: BarLook.pad, leading: BarLook.pad, bottom: BarLook.bottom, trailing: BarLook.pad))
        .frame(width: 440, alignment: .leading)
        // 拖着挪（1.5.1）：整张卡片除了按钮和输入框，哪里都能抓（四周的留白、最上面一行、工具行中间的空白、摘录、缩略图）。
        // 窗口的「拖背景就挪」在这里不起作用（整块都是 SwiftUI 的内容视图，真鼠标实测拖不动），所以由卡片自己发起拖动。
        // 按钮和输入框各自先接走按下：点按钮、在输入框里选字、往输入框里拖图都不受影响。
        // 不换「抓手」光标：输入条不让本程序到前台，系统不给非前台程序换光标（实测连输入框上的 I 形光标也不出现）
        .dragsWindow(RoundedRectangle(cornerRadius: 22))
        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { barHeight = $0 }
        .overlay(alignment: .topTrailing) { closeButton }
        .tint(Ink.tint)                             // 文字里的链接跟着强调色走，不用系统蓝
        .glass(radius: 22)
        .outerShadow(radius: 22)
        .overlay(alignment: .topTrailing) {
            if keysHover.on { keysCard }
        }
        .padding(CaptureBar.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var placeholder: String {
        if state.picking { return t("记到哪件事？输入可筛选，没有就新建", "Save to which topic? Type to filter or add a new one") }
        return state.excerpt.isEmpty ? t("现在的想法是…", "What's on your mind?") : t("补一句（可不写）", "Add a thought (optional)")
    }

    private func label(_ symbol: String, _ title: String, _ tint: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).foregroundStyle(tint)
            Text(title)
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
    }

    /// 最上面一行：只在改已有的时候有。钉住不占这一行（1.8.0：原来钉住时多一行字、输入条变高，多余）。
    private var status: some View {
        label("pencil.circle.fill", t("修改这一条", "Editing this note"), Ink.tint)
    }

    private var excerpt: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !state.editing {
                HStack {
                    label("checkmark.circle.fill", t("已收", "Saved"), .green)
                    Spacer()
                    Button(t("⌘⌫ 不要这段", "⌘⌫ Discard"), action: actions.dropExcerpt)
                        .buttonStyle(.plain)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            // 摘录完整显示；太长时在这块里滚动，不再只露出前几行。高度 = 内容多高就多高，到上限为止
            ScrollView {
                quote.onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { excerptHeight = $0 }
            }
            .frame(height: min(max(excerptHeight, 16), 170))
            .padding(.leading, 10)
            .overlay(alignment: .leading) { Capsule().fill(.tertiary).frame(width: 3) }
        }
    }

    private var quote: some View {
        Text(markdown: state.excerpt)
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 输入框里的是上次按 Esc 留下的：说一声，并给一个不要它的出口。
    private var draftNotice: some View {
        HStack {
            label("clock.arrow.circlepath", t("上次没写完的", "Unfinished draft"), Ink.tint)
            Spacer()
            Button(t("清空", "Clear"), action: actions.clearDraft)
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .accessibilityLabel(t("清空草稿", "Clear draft"))
        }
    }

    /// 接着上次没记下的（程序被关掉前，1.11.0）：说一声，「放弃」回到那一条在磁盘上的样子。
    private var resumedNotice: some View {
        HStack {
            label("clock.arrow.circlepath", state.editing ? t("上次没改完，接着改", "Unsaved edits restored")
                                                          : t("上次没写完的补充", "Unsaved note restored"), Ink.tint)
            Spacer()
            Button(t("放弃", "Discard"), action: actions.discardResumed)
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .accessibilityLabel(t("放弃上次没记下的", "Discard restored changes"))
        }
    }

    /// 关闭。记新的时没写完的留作草稿；改已有的时放弃这次改动。和 Esc 是同一个动作。
    private var closeButton: some View {
        Button(action: actions.close) {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .frame(width: 22, height: 22)
                .background(Ink.veil, in: Circle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help(state.editing ? t("放弃改动并关闭（Esc）", "Discard changes and close (Esc)")
                            : t("关闭，没写完的留作草稿（Esc）", "Close and keep what you wrote as a draft (Esc)"))
        .accessibilityLabel(t("关闭输入条", "Close capture bar"))
        .padding(10)
    }

    /// 候选列表：选标签、选要引用的条目共用（选事用胶囊，见 ThingPicker.swift）。右边的小字是补充说明（引用时写它属于哪件事）。
    /// 有多少摆多少，不截断：超过七项就露出半行并能滚，键盘移到哪一项就滚到哪一项。
    private func choices(_ rows: [(String, String)], pick: @escaping (Int) -> Void) -> some View {
        let row: CGFloat = 24, gap: CGFloat = 2
        let shown = min(CGFloat(rows.count), 7.5)
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: gap) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { index, item in
                        Button { pick(index) } label: {
                            HStack(spacing: 8) {
                                Text(item.0).lineLimit(1)
                                Spacer(minLength: 0)
                                Text(item.1).font(.system(size: 11)).foregroundStyle(.tertiary).lineLimit(1)
                            }
                            .font(.system(size: 13))
                            .padding(.horizontal, 8)
                            .frame(maxWidth: .infinity, minHeight: row, maxHeight: row, alignment: .leading)
                            .background(index == state.highlight ? Ink.lift : .clear, in: RoundedRectangle(cornerRadius: 6))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(index)
                    }
                }
            }
            .frame(height: shown * (row + gap) - (rows.count > 7 ? 0 : gap))
            .onChange(of: state.highlight) { _, now in proxy.scrollTo(now) }
        }
    }

    // MARK: - 最下面一行：# @ 图 排版 ｜ 钉住 · 快捷键 · 记到哪件事 · 记下
    // 常驻的只有打字打不出来的三样（标签、引用、图片）和一个「排版」开关；
    // 加粗、斜体、删除线、代码、高亮、列表、编号都有快捷键、也能直接打 Markdown，收在「排版」里，点开才摆出来。

    private var keys: [KeySection] { Shortcuts.bar(keymap) }         // 每次画都现取：换了语言跟着换；有什么在 Shortcuts.swift

    private var toolbar: some View {
        HStack(spacing: 0) {
            HStack(spacing: BarLook.gap) {
                tool("number", t("标签", "Tag")) { state.editor?.insertTag() }
                tool("at", t("引用", "Link")) { state.editor?.insertMention() }
                tool("photo", t("图片", "Image")) { actions.choosePictures() }
                tool("textformat", t("排版", "Format"), help: state.formatting ? t("收起排版", "Hide formatting") : t("排版：在下面展开一行", "Formatting: show a row below"),
                     lit: state.formatting, action: actions.toggleFormatting)
            }
            Spacer(minLength: 4)
            // 钉住：和浮窗顶栏的钉住同一个图标、同一种说法；生效时浮出淡底、图钉变实心。选事时也能点
            // 钉住的状态只靠它表示（1.8.0 起最上面不再写「已钉住」）：读屏说「已钉住」，悬停写明点了是取消
            IconButton(symbol: state.pinned ? "pin.fill" : "pin", name: state.pinned ? t("已钉住", "Pinned") : t("钉住", "Pin"),
                       help: state.pinned ? t("已钉住：点别处不收起，记下后收起。点一下取消钉住", "Pinned: stays open until you save. Click to unpin")
                                          : t("钉住：一直显示，记下后收起（\(keymap.label(.pin))）", "Pin: keep it open until you save (\(keymap.label(.pin)))"),
                       lit: state.pinned, size: BarLook.pinGlyph, width: BarLook.hit, height: BarLook.hit, box: BarLook.box) { state.pinned.toggle() }
            KeysButton(sections: keys, box: BarLook.box, hover: keysHover)
            // 事的名字是这一排里唯一会伸缩的：别的都是固定宽度，剩多少地方它就占多少，放不下就截断。
            // 不能给它固定尺寸，否则名字一长就把右边的发送按钮挤出边界。
            Button(action: actions.pick) {
                HStack(spacing: 4) {
                    Image(systemName: "tray")
                    Text(state.shown(state.thing)).lineLimit(1).truncationMode(.tail)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 8, weight: .semibold))
                }
                .font(.system(size: 11.5, weight: .medium))
                .padding(.horizontal, 9).frame(height: 26)
                .background(state.picking ? Ink.lift : Ink.veil, in: Capsule())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help(t("记到：\(state.shown(state.thing))（⇥ 换一件事）", "Save to: \(state.shown(state.thing)) (⇥ to change)"))
            .accessibilityLabel(t("记到", "Save to"))
            .padding(.horizontal, 6)

            // 记下：墨色实心，不上彩色。整条输入条上只有它是实心的，所以它就是最显眼的那个。
            Button(action: actions.commit) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Ink.paper)
                    .frame(width: 26, height: 26)
                    .background(Color.primary.opacity(state.canSave ? 0.88 : 0.2), in: Circle())
            }
            .buttonStyle(.plain)
            .fixedSize()                               // 发送按钮永远完整显示
            .disabled(!state.canSave)
            .help(state.editing ? t("保存（↩）", "Save changes (↩)") : t("记下（↩）", "Save (↩)"))
            .accessibilityLabel(state.editing ? t("保存", "Save changes") : t("记下", "Save"))
        }
        .zIndex(1)
    }

    private func tool(_ symbol: String, _ name: String, help: String? = nil, lit: Bool = false, action: @escaping () -> Void) -> some View {
        IconButton(symbol: symbol, name: name, help: help, lit: lit, size: BarLook.glyph, width: BarLook.hit, height: BarLook.hit, box: BarLook.box, action: action)
            .disabled(state.picking)
    }

    /// 排版行：Aa 展开时摆在最下面一行的下方，第一个按钮和左边的 # 对齐，尺寸和间距与左边四个一样。
    private var formatRow: some View {
        HStack(spacing: BarLook.gap) {
            tool("bold", t("加粗", "Bold")) { state.editor?.apply(.bold) }
            tool("italic", t("斜体", "Italic")) { state.editor?.apply(.italic) }
            tool("strikethrough", t("删除线", "Strikethrough")) { state.editor?.apply(.strike) }
            tool("chevron.left.forwardslash.chevron.right", t("代码", "Code")) { state.editor?.apply(.code) }
            tool("highlighter", t("高亮", "Highlight")) { state.editor?.apply(.highlight) }
            tool("list.bullet", t("列表", "Bulleted list")) { state.editor?.apply(.bullets) }
            tool("list.number", t("编号", "Numbered list")) { state.editor?.apply(.numbers) }
        }
    }

    /// 快捷键卡片：挂在输入条正下方、隔一道固定的缝，按内容宽、右边和输入条的右边对齐（从键盘按钮这一侧垂下来）；
    /// 玻璃底、圆角、阴影和输入条是同一套，像它往下的延伸。排法和浮窗那张一样：左右两栏（输入条够宽，两种语言都是两栏）。
    /// 输入条长到卡片放不下时（长摘录 + 七八行字 + 图），只好让卡片的底边停在窗口底边、盖住输入条下面一截，也不让它被窗口切掉。
    private var keysCard: some View {
        KeysGrid(sections: keys)
            .padding(16)
            .fixedSize()                                        // 按内容宽：输入条 440 宽，中英两栏都放得下（KeysCardTests 管着），修饰的先后和 1.7.3 那张一样
            .glass(radius: 22)
            .outerShadow(radius: 22)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { cardHeight = $0 }
            // 顶边落在输入条底边下面一道缝的位置；放不下才往上收，底边贴着窗口底边（留出阴影）
            .offset(y: min(barHeight + BarLook.keysGap, CaptureBar.height + CaptureBar.margin - 10 - cardHeight))
            .allowsHitTesting(false)
    }
}
