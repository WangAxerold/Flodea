// [INPUT]: FlodeaCore.NoteStore / Query / CopyFormat；Keymap（快捷键现在是什么）；FSEvents 目录监听；UserDefaults（偏好）
// [OUTPUT]: Model：浮窗的全部状态（条目、筛选分组排序〔默认不分组、新的在前；装过旧版的升级时切一次〕、顶栏开着哪张悬浮卡片〔popover，卡片里的内容和键盘在 Choices.swift〕、用过的排到最后〔sinksUsed，设置里的一项〕、固定入口、选中、钉住、上次用的事）
//           和动作（到开头 / 到末尾在 Jump.swift 的扩展里、选中经 land 落下；勾掉〔开着「用过的排到最后」就立刻收到这一组最后〕、归档与放回、⌘Z 撤回刚才的勾掉或归档、复制、贴到前台〔交给 onPasteToFront〕、删除、打开、跳到某条、换数据目录）
//           · shown(事)（事在界面上怎么写：未分组按当前语言写，别的照目录名）
// [POS]: FlodeaApp 的状态中心；视图只读它，磁盘只经 NoteStore 改；筛选逻辑本身在 FlodeaCore.Query
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import FlodeaCore
import SwiftUI

extension Note {
    /// 跨「事」唯一的标识。
    var key: String { thing + "/" + id }
}

/// 卡片菜单里的一项。
struct CardAction {
    let title: String
    var destructive = false
    let run: () -> Void
}

/// 固定入口：一组存下来的筛选 + 分组 + 排序，点一下就到。
struct SavedView: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var name: String
    var query: Query
}

final class Model: ObservableObject {
    private(set) var store: NoteStore                    // 换数据目录时整个换掉（relocate）
    let keymap: Keymap                                   // 三个全局快捷键现在是什么：浮窗里提到快捷键的地方都读它
    private let defaults: UserDefaults
    private let board: NSPasteboard                      // 复制写到哪块剪贴板；测试时换成自己的，不动系统的
    var onEdit: (Note) -> Void = { _ in }              // 要改某一条：由 main 接到输入条
    var onPasteToFront: ([Note]) -> Void = { _ in }    // 贴到前台（1.7.1：备好）：由 main 接到 PasteToFront.arm
    var onHide: () -> Void = {}                         // 要收起浮窗：由 FloatPanel 接

    @Published private(set) var notes: [Note] = []
    @Published private(set) var things: [String] = []
    @Published var filter: Query { didSet { remember(filter.clearingText, as: "filter") } }
    @Published var views: [SavedView] { didSet { remember(views, as: "views") } }
    @Published var selection: Set<String> = []
    @Published var expanded: Set<String> = []           // 展开了「已用」的段
    @Published var unfolded: Set<String> = []           // 展开看全文的条目（长内容默认只显示前几行）
    @Published var naming: String?                      // 不为空 = 正在给新的固定入口起名
    /// 顶栏的两张悬浮卡片开着哪一张（分组排序 · 筛选）。一个值只能是一张，「同时开两张」写不出来；收起 = nil。Esc、点卡片外面先收它。
    @Published var popover: Popover? { didSet { if popover != oldValue { choiceCursor = nil } } }
    @Published var choiceCursor: String?                 // 卡片开着时方向键停在哪一项（Choice.id）；没按过方向键 = nil
    @Published var sinksUsed: Bool { didSet { defaults.set(sinksUsed, forKey: Self.sinkKey) } }
    @Published private(set) var landed: Set<String> = []  // 刚收进「已用」的那几段：段底那一行亮一下，看得出去了哪儿
    @Published private(set) var toast: String?          // 刚做完一件事的一句回执，过一会儿自己消失
    private(set) var toastTone: Receipt.Tone = .done    // 这一句的语气：做成了是绿勾，没做成、备好、取消各有自己的墨色图标
    private var toastTurn = 0
    @Published var searchTick = 0                        // 加一 = 请搜索框接管键盘
    @Published var scrollTarget: String?                 // 请把这一条滚进视野
    @Published var scrollRequest: ScrollRequest?         // 请把列表滚到开头 / 末尾 / 某段的「已用」（Jump.swift）
    @Published var pinned: Bool { didSet { defaults.set(pinned, forKey: "pinned") } }
    private var undoable: [(note: Note, done: Date?, archived: Date?)] = []   // ⌘Z 撤回的是最近一次勾掉或归档：记下那几条原来的样子
    private var anchor: String?                          // Shift 连选的起点
    private var cursor: String?                          // 方向键当前所在的那一条
    private var stream: FSEventStreamRef?
    private let thumbnails = NSCache<NSString, NSImage>()

    init(store: NoteStore, defaults: UserDefaults = .standard, board: NSPasteboard = .general, keymap: Keymap? = nil) {
        self.store = store
        self.keymap = keymap ?? Keymap(defaults: defaults)
        self.defaults = defaults
        self.board = board
        filter = Self.recall("filter", from: defaults) ?? Query()
        views = Self.recall("views", from: defaults) ?? []
        sinksUsed = defaults.object(forKey: Self.sinkKey) as? Bool ?? true
        pinned = defaults.bool(forKey: "pinned")
        adoptLayoutDefaults()
        try? store.createThing(store.inbox)
        reload()
        watch()
    }

    /// 偏好键：用过的排到最后（设置窗口写同一个键，改了经 main 通知这里）。
    static let sinkKey = "sinkUsed"
    private static let layoutKey = "layoutDefaults"      // 已经切到第几版的默认分组排序

    /// 1.8.0 起默认不分组、新的在前。装过旧版的人记着的分组排序是当时的默认（「按事」），不是他自己选的：升级后切到新默认一次，
    /// 之后他选什么就记什么。其余筛选条件、固定入口里存的分组排序都不动。
    private func adoptLayoutDefaults() {
        guard defaults.integer(forKey: Self.layoutKey) < 1 else { return }
        filter.grouping = Query().grouping                  // 经方法改，didSet 照常把它存进偏好（单测「切过的存下来了」）
        filter.sort = Query().sort
        defaults.set(1, forKey: Self.layoutKey)
    }

    /// 上次记到的那件事；目录不在了就回到未分组。
    var lastThing: String {
        get {
            let saved = defaults.string(forKey: "lastThing") ?? store.inbox
            return store.things().contains(saved) ? saved : store.inbox
        }
        set { defaults.set(newValue, forKey: "lastThing") }
    }

    /// 换数据目录：只换指向，不搬、不删任何文件。原来目录里的条目原样留着。
    func relocate(to root: URL) {
        stopWatching()
        store = NoteStore(root: root)
        try? store.createThing(store.inbox)
        selection = []; expanded = []; unfolded = []; undoable = []
        reload()
        watch()
    }

    func reload() {
        notes = store.all()
        things = store.things()
        selection.formIntersection(notes.map(\.key))
    }

    // MARK: - 给视图的派生数据

    /// 事在界面上怎么写。未分组的目录名是新建时的语言定的（老用户是「未分组」），界面上一律按当前语言写；别的事照目录名。
    func shown(_ thing: String) -> String { store.isInbox(thing) ? Self.inboxName : thing }
    static var inboxName: String { t("未分组", "Inbox") }

    /// 筛选、分组、排序后的几段。开着「用过的排到最后」时，勾掉的立刻收到它那一段最后的「已用」里；关着就留在按时间排的原位。
    var sections: [NoteGroup] {
        filter.sections(of: notes, sinkUsed: sinksUsed)
    }

    /// 已有的全部标签，用得多的在前。输入条里打 # 时、浮窗按标签筛选时都用它。
    var tags: [String] {
        Dictionary(grouping: notes.flatMap(\.tags), by: { $0 }).sorted { ($0.value.count, $1.key) > ($1.value.count, $0.key) }.map(\.key)
    }

    /// 搜索时已用的直接展开，否则看这一段有没有被点开。
    func showsDone(_ section: NoteGroup) -> Bool {
        expanded.contains(section.id) || !filter.text.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// 屏幕上从上到下的顺序，方向键和连选都按它走。按标签分组时同一条会出现在几段里，这里只算第一次。
    var visible: [Note] {
        var seen = Set<String>()
        return sections.flatMap { $0.open + (showsDone($0) ? $0.done : []) }.filter { seen.insert($0.key).inserted }
    }

    private var selected: [Note] { visible.filter { selection.contains($0.key) } }

    /// 选中的条目，按屏幕上的顺序。
    var chosen: [Note] { selected }

    func selectAll() {
        selection = Set(visible.map(\.key))
    }

    // MARK: - 展开看全文

    func isUnfolded(_ note: Note) -> Bool { unfolded.contains(note.key) }

    /// open 不传 = 切换；传了 = 明确展开或收起。targets 不传 = 选中的那些。
    func unfold(_ targets: [Note]? = nil, _ open: Bool? = nil) {
        let keys = (targets ?? selected).map(\.key)
        guard !keys.isEmpty else { return }
        let opening = open ?? !keys.allSatisfy(unfolded.contains)
        if opening { unfolded.formUnion(keys) } else { unfolded.subtract(keys) }
    }

    // MARK: - 回执

    /// 闪一句回执。复制、删除这类动作在界面上没有别的痕迹，不说一声用户不知道成没成。
    func flash(_ message: String, tone: Receipt.Tone = .done) {
        toastTone = tone
        toast = message
        toastTurn += 1
        let turn = toastTurn
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in
            if self?.toastTurn == turn { self?.toast = nil }
        }
    }

    // MARK: - 固定入口

    func saveView(named name: String) {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        views.removeAll { $0.name == name }
        views.append(SavedView(name: name, query: filter.clearingText))
    }

    func deleteView(_ view: SavedView) {
        views.removeAll { $0.id == view.id }
    }

    func isCurrent(_ view: SavedView) -> Bool { filter.clearingText == view.query }

    // MARK: - 选中

    func click(_ note: Note, command: Bool, shift: Bool) {
        let order = visible.map(\.key)
        cursor = note.key
        if shift, let from = anchor.flatMap(order.firstIndex(of:)), let to = order.firstIndex(of: note.key) {
            selection = Set(order[min(from, to)...max(from, to)])
            return
        }
        if command { selection.formSymmetricDifference([note.key]) } else { selection = [note.key] }
        anchor = note.key
    }

    /// 方向键移动；extend = 按着 Shift，从起点连选到当前这条。
    func step(_ delta: Int, extend: Bool = false) {
        let order = visible.map(\.key)
        guard !order.isEmpty else { return }
        let current = (cursor ?? anchor).flatMap(order.firstIndex(of:)) ?? (delta > 0 ? -1 : order.count)
        let next = order[min(max(current + delta, 0), order.count - 1)]
        land(on: next, extend: extend)
        scrollTarget = next
    }

    /// 选中落到这一条；extend = 从起点连选到它。方向键和 ⌘↑ ⌘↓ 共用（滚动各自管）。
    func land(on key: String, extend: Bool = false) {
        let order = visible.map(\.key)
        guard let next = order.firstIndex(of: key) else { return }
        cursor = key
        guard extend, let from = anchor.flatMap(order.firstIndex(of:)) else {
            selection = [key]
            anchor = key
            return
        }
        selection = Set(order[min(from, next)...max(from, next)])
    }

    // MARK: - 卡片里的链接：点标签 = 按它筛；点引用 = 跳到那一条

    func open(_ url: URL) {
        let value = url.lastPathComponent.removingPercentEncoding ?? url.lastPathComponent
        switch url.host {
        case "tag":
            filter.tags.formSymmetricDifference([value])        // 筛选按钮上的痕迹跟着亮，不再另外展开一排
        case "note":
            reveal(value)
        default:
            NSWorkspace.shared.open(url)
        }
    }

    /// 跳到某一条：清掉会把它筛掉的条件，选中它并滚进视野。
    func reveal(_ id: String) {
        guard let note = notes.first(where: { $0.id == id }) else { return }
        var query = filter.keepingLayout
        if note.isArchived { query.status = .archived }      // 引用的那条归档了：到「已归档」里找它
        filter = query
        if let section = sections.first(where: { $0.done.contains(note) }) { expanded.insert(section.id) }
        selection = [note.key]
        anchor = note.key
        cursor = note.key
        scrollTarget = note.key
    }

    // MARK: - 动作

    /// 一张卡片能做的所有事，nil 是分隔线。右键菜单、卡片上的「…」和预览摆的菜单都由这一份画，永远一致。
    func actions(for note: Note) -> [CardAction?] {
        let targets = targets(of: note)
        return [
            CardAction(title: t("复制", "Copy")) { self.copy(targets, asList: false) },
            CardAction(title: t("复制成编号列表", "Copy as Numbered List")) { self.copy(targets, asList: true) },
            CardAction(title: t("贴到前台（⌥↩）", "Paste into Front App (⌥↩)")) { self.pasteToFront(targets) },
            nil,
            CardAction(title: t("修改", "Edit")) { self.onEdit(note) },
            CardAction(title: targets.contains { !$0.isDone } ? t("勾掉", "Mark as Used") : t("取消勾选", "Mark as Unused")) { self.toggleDone(targets) },
            CardAction(title: targets.allSatisfy(\.isArchived) ? t("放回（⌘E）", "Restore (⌘E)") : t("归档（⌘E）", "Archive (⌘E)")) { self.archive(targets) },
            CardAction(title: isUnfolded(note) ? t("收起", "Collapse") : t("展开全文", "Expand")) { self.unfold([note]) },
            CardAction(title: t("在编辑器中打开", "Open in Editor")) { self.openInEditor(note) },
            nil,
            CardAction(title: t("移到废纸篓", "Move to Trash"), destructive: true) { self.trash(targets) },
        ]
    }

    /// 右键菜单作用的对象：点在选中的条目上就是整个选区，否则就是这一条。
    func targets(of note: Note) -> [Note] {
        selection.contains(note.key) ? selected : [note]
    }

    func toggleDone(_ targets: [Note]? = nil) {
        let targets = targets ?? selected
        guard !targets.isEmpty else { return }
        let finish = targets.contains { !$0.isDone }         // 有一条没勾就全勾，否则全部取消
        keepForUndo(targets)
        for note in targets {
            try? store.update(note) { $0.done = finish ? Date() : nil }
        }
        settle(targets)
        guard finish else { return }
        // 勾掉的离开了原位（收进「已用」，或只看没用过的时从列表里消失）：说一声去了哪儿、怎么撤回
        let n = count(targets.count, "条", "note", "notes")
        if filter.status == .open {
            flash(t("已勾掉 \(n) · 在「只看已用的」里 · ⌘Z 撤回", "Marked \(n) as used. See Used only · ⌘Z to undo"))
        } else if sinksUsed, filter.status == .any {
            flash(t("已勾掉 \(n) · 排到了这一组最后 · ⌘Z 撤回", "Marked \(n) as used and moved to the end · ⌘Z to undo"))
        }
    }

    /// 归档或放回：选中的里有一条没归档就全部归档，全是已归档的就全部放回。文件不搬，只在文件头记一行。
    func archive(_ targets: [Note]? = nil) {
        let targets = targets ?? selected
        guard !targets.isEmpty else { return }
        let restoring = targets.allSatisfy(\.isArchived)
        keepForUndo(targets)
        for note in targets { try? store.archive(note, !restoring) }
        settle(targets)
        let n = count(targets.count, "条", "note", "notes")
        flash(restoring ? t("已放回 \(n) · ⌘Z 撤回", "Restored \(n) · ⌘Z to undo")
                        : t("已归档 \(n) · 在「状态 › 已归档」里放回 · ⌘Z 撤回", "Archived \(n). Restore from Status › Archived · ⌘Z to undo"))
    }

    /// ⌘Z：撤回最近一次勾掉或归档（只这一步）。没有可撤回的返回 false，按键交还给窗口。
    @discardableResult
    func undo() -> Bool {
        guard !undoable.isEmpty else { return false }
        let undoing = undoable
        undoable = []
        for (note, done, archived) in undoing {
            try? store.update(note) { $0.done = done; $0.archived = archived }
        }
        settle(undoing.map(\.note))
        let back = visible.map(\.key).filter(Set(undoing.map(\.note.key)).contains)     // 撤回来的那几条重新选中
        if let first = back.first { selection = Set(back); anchor = first; cursor = first; scrollTarget = first }
        flash(t("已撤回", "Undone"), tone: .undone)
        return true
    }

    /// 选中的那几条离开了列表（收进折叠着的「已用」、归档了、只看没用过的时勾掉了）：选中顺到原来位置的下一条（没有就上一条），
    /// 接着按空格、⌘E 处理的是眼前这一条，不会落空。
    private func follow(from before: [String]) {
        let now = visible.map(\.key)
        guard before.contains(where: selection.contains), !now.contains(where: selection.contains),
              let start = before.firstIndex(where: selection.contains) else { return }
        let shown = Set(now)
        let next = before[start...].first(where: shown.contains) ?? before[..<start].last(where: shown.contains)
        selection = next.map { [$0] } ?? []
        anchor = next; cursor = next; scrollTarget = next
    }

    private func keepForUndo(_ targets: [Note]) {
        undoable = targets.map { ($0, $0.done, $0.archived) }
    }

    /// 改完状态后刷新，带一个短过渡：卡片滑到新位置（或收进段底的「已用」），收进去的那一段「已用」亮一下。
    private func settle(_ targets: [Note]) {
        let before = visible.map(\.key)
        withAnimation(.easeInOut(duration: 0.3)) { reload() }
        follow(from: before)
        let keys = Set(targets.map(\.key))
        landed = Set(sections.filter { !$0.done.filter { keys.contains($0.key) }.isEmpty }.map(\.id))
        guard !landed.isEmpty else { return }
        let marked = landed
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            if self?.landed == marked { withAnimation(.easeOut(duration: 0.4)) { self?.landed = [] } }
        }
    }

    /// 复制给 AI：图片留在原位、写成完整路径，对方（尤其是能读文件的会话）可以直接打开。
    func copy(_ targets: [Note]? = nil, asList: Bool) {
        let targets = targets ?? selected
        guard !targets.isEmpty else { return }
        // 1.6.1：图在原位写成 Ghostex 的写法 [Image #N](完整路径)——贴进 Ghostex 就是缩略图 + 原位标记，终端里的 agent 照路径读图；
        // 有图时同一项里再放一份 HTML（图按原位内嵌），给文本编辑、备忘录这类认图文的去处。没图的条目只放纯文字，和以前一样
        let resolve: (Note, String) -> String = { self.store.attachmentURL($1, of: $0).path }
        let item = NSPasteboardItem()
        item.setString(asList ? CopyFormat.list(targets, style: .ghostex, resolve: resolve) : CopyFormat.plain(targets, style: .ghostex, resolve: resolve), forType: .string)
        if targets.contains(where: { !$0.images.isEmpty }) {
            item.setString(CopyFormat.html(targets, asList: asList) { note, link in
                let url = self.store.attachmentURL(link, of: note)
                return (try? Data(contentsOf: url)).map { ($0, Self.mime(url.pathExtension)) }
            }, forType: .html)
        }
        board.clearContents()
        board.writeObjects([item])
        let n = count(targets.count, "条", "note", "notes")
        flash(asList ? t("已复制成编号列表 · \(n)", "Copied \(n) as a numbered list") : t("已复制 \(n)", "Copied \(n)"))
    }

    /// 图片文件的类型（HTML 里内嵌用）。认不出来的按 PNG。
    static func mime(_ ext: String) -> String {
        switch ext.lowercased() {
        case "jpg", "jpeg": "image/jpeg"
        case "gif": "image/gif"
        case "webp": "image/webp"
        case "heic": "image/heic"
        case "tif", "tiff": "image/tiff"
        default: "image/png"
        }
    }

    func trash(_ targets: [Note]? = nil) {
        let targets = targets ?? selected
        guard !targets.isEmpty else { return }
        targets.forEach { try? store.trash($0) }
        reload()
        let n = count(targets.count, "条", "note", "notes")
        flash(t("已移到废纸篓 · \(n)，可在废纸篓里放回", "Moved \(n) to the Trash. You can put \(targets.count == 1 ? "it" : "them") back from there."))
    }

    /// 贴到前台：把选中的几条（或给定的）备好，到要贴的地方按 ⌥↩ 再一段一段贴进去（1.7.1 起分两步）。没选中就说一句。
    func pasteToFront(_ targets: [Note]? = nil) {
        let targets = targets ?? selected
        guard !targets.isEmpty else { flash(t("没有可贴的内容：先选中要贴的条目", "Nothing to paste. Select the notes first."), tone: .failed); return }
        onPasteToFront(targets)
    }

    /// 选中恰好一条时，改它。
    func editSelected() {
        if selected.count == 1 { onEdit(selected[0]) }
    }

    func openInEditor(_ note: Note) {
        NSWorkspace.shared.open(store.url(of: note))
    }

    // MARK: - 图片

    func imageURL(_ link: String, of note: Note) -> URL { store.attachmentURL(link, of: note) }

    /// 卡片上的缩略图。按文件路径缓存，不每次重画都读盘。
    func thumbnail(_ link: String, of note: Note) -> NSImage? {
        let url = imageURL(link, of: note)
        if let hit = thumbnails.object(forKey: url.path as NSString) { return hit }
        guard let image = NSImage(contentsOf: url) else { return nil }
        thumbnails.setObject(image, forKey: url.path as NSString)
        return image
    }

    // MARK: - 偏好的存取

    private func remember<T: Encodable>(_ value: T, as key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }

    private static func recall<T: Decodable>(_ key: String, from defaults: UserDefaults) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    // MARK: - 监听数据目录：会话或访达改了文件，浮窗立刻跟上

    /// 对象没了就停掉监听。否则监听的回调会打到已经释放的对象上（单测里反复创建销毁时偶发崩溃）。
    deinit { stopWatching() }

    private func stopWatching() {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
    }

    private func watch() {
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                           retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            let model = Unmanaged<Model>.fromOpaque(info).takeUnretainedValue()
            DispatchQueue.main.async { model.reload() }
        }
        guard let stream = FSEventStreamCreate(nil, callback, &context, [store.root.path] as CFArray,
                                               FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.2,
                                               FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents)) else { return }
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
        self.stream = stream
    }
}

extension Query {
    /// 搜索的字是临时的，不随筛选一起记住、也不进固定入口。
    var clearingText: Query {
        var copy = self
        copy.text = ""
        return copy
    }
}
