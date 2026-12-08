// [INPUT]: Foundation · FlodeaCore 的 Markup（图的链接）与 Config.draftsFolder（放哪，只经它取）· Log · CaptureBar / CaptureState / Attachment / Picture / FreshLink
// [OUTPUT]: Draft（硬盘上的一份草稿：接在哪一条上、是不是在改、正文、还没存的图）· DraftBox（一份 App 自己的草稿目录：写 · 读 · 列出接在条目上的 · 清；原子写、只有本人能读写、读不出来当作没有）·
//           CaptureBar 的草稿流程（persist 边打边存 · restore 启动时读回 · takePending 打开时先接上次没改完的 · discardResumed「放弃」）
// [POS]: FlodeaApp/Capture 的草稿落盘（1.11.0）。输入条里打过、还没记下的内容，程序崩溃、被强制结束、登录会话重启、整机重启后都还在。放在这里免得 CaptureBar.swift 超过 800 行
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import FlodeaCore

/// 硬盘上的一份草稿。note 为空 = 记新的想法；有值 = 接在那一条上（抓了摘录之后补的话，或改已有的那一条）。
struct Draft: Codable, Equatable {
    var note: String?                   // 接在哪一条上（条目名）
    var editing = false                 // 在改已有的那一条（否则是补摘录的话）
    var words: String                   // 正文，图在原位；还没存的图是临时链接
    var pictures: [String: String] = [:]    // 临时链接 → 草稿目录 pictures/ 里的文件名
    var saved = Date()
}

/// 一份 App 自己的草稿目录：`new.json`（新想法）· `note-<条目名>.json`（接在某一条上的，一条一份）· `pictures/`（还没存的图）。
/// 每个文件原子写（先写临时文件再换名），目录 0700、文件 0600；读不出来的当作没有，不让程序起不来。日志只记动作和字数，不记内容。
final class DraftBox {
    let folder: URL
    private let fm = FileManager.default
    private var shelf: URL { folder.appendingPathComponent("pictures") }

    init(folder: URL) { self.folder = folder }

    private func file(_ note: String?) -> URL {
        folder.appendingPathComponent(note.map { "note-\($0).json" } ?? "new.json")
    }

    /// 存下一份。pictures：正文里还没存的图（临时链接 → 图）；已经在磁盘上的图（改已有的条目里本来就有的）只记链接。
    func write(_ draft: Draft, pictures: [String: Picture], announce: Bool = false) {
        var draft = draft
        do {
            try ensure(folder)
            try ensure(shelf)
            for link in Set(Markup.images(in: draft.words)) where FreshLink.isFresh(link) {
                guard let picture = pictures[link] else { continue }
                let name = link.dropFirst(FreshLink.prefix.count) + "." + Self.safe(picture.ext)
                let url = shelf.appendingPathComponent(String(name))
                if !fm.fileExists(atPath: url.path) { try put(picture.data, at: url) }     // 同一个临时链接的图不会变，存过就不再写
                draft.pictures[link] = String(name)
            }
            try put(try JSONEncoder().encode(draft), at: file(draft.note))
            sweep()
            if announce { Log.write("草稿：存了\(Self.kind(draft)) · \(draft.words.count) 字 · \(draft.pictures.count) 张新图") }
        } catch {
            Log.write("草稿：存不下 \(error.localizedDescription)")
        }
    }

    /// 读回一份；没有、读不出来都当作没有。图的文件丢了的，那张图连同正文里的标记一起去掉。
    func read(note: String?) -> (draft: Draft, pictures: [String: Picture])? {
        guard let data = try? Data(contentsOf: file(note)) else { return nil }
        guard var draft = try? JSONDecoder().decode(Draft.self, from: data) else {
            Log.write("草稿：\(note == nil ? "新想法" : "接在条目上")的那份读不出来，当作没有")
            return nil
        }
        var pictures: [String: Picture] = [:]
        for (link, name) in draft.pictures {
            let url = shelf.appendingPathComponent(name)
            if let bytes = try? Data(contentsOf: url) { pictures[link] = Picture(data: bytes, ext: url.pathExtension) }
            else { draft.words = draft.words.replacingOccurrences(of: Markup.imageLine(link), with: "") }
        }
        draft.pictures = draft.pictures.filter { pictures[$0.key] != nil }
        return (draft, pictures)
    }

    /// 接在条目上的那几份，最近存的在前。
    func pending() -> [Draft] {
        let names = (try? fm.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.filter { $0.hasPrefix("note-") && $0.hasSuffix(".json") }
            .compactMap { read(note: String($0.dropFirst(5).dropLast(5)))?.draft }
            .sorted { $0.saved > $1.saved }
    }

    func clear(note: String?) {
        guard fm.fileExists(atPath: file(note).path) else { return }
        try? fm.removeItem(at: file(note))
        sweep()
        Log.write("草稿：清了\(note == nil ? "新想法" : "接在条目上")的那份")
    }

    // MARK: - 磁盘

    private func ensure(_ dir: URL) throws {
        try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
    }

    private func put(_ data: Data, at url: URL) throws {
        try data.write(to: url, options: .atomic)           // 写到一半断电：旧文件还在，或者新文件完整，不会是半个
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    /// 没有哪份草稿再用到的图删掉。
    private func sweep() {
        let names = (try? fm.contentsOfDirectory(atPath: folder.path)) ?? []
        let used = Set(names.filter { $0.hasSuffix(".json") }.flatMap { name -> [String] in
            guard let data = try? Data(contentsOf: folder.appendingPathComponent(name)),
                  let draft = try? JSONDecoder().decode(Draft.self, from: data) else { return [] }
            return Array(draft.pictures.values)
        })
        for name in (try? fm.contentsOfDirectory(atPath: shelf.path)) ?? [] where !used.contains(name) {
            try? fm.removeItem(at: shelf.appendingPathComponent(name))
        }
    }

    private static func safe(_ ext: String) -> String {
        let kept = ext.lowercased().filter { $0.isLetter || $0.isNumber }
        return kept.isEmpty ? "png" : kept
    }

    private static func kind(_ draft: Draft) -> String {
        draft.note == nil ? "新想法" : (draft.editing ? "改已有的" : "补摘录的话")
    }
}

// MARK: - 输入条的草稿流程（CaptureBar 的一部分）

extension CaptureBar {
    /// 把输入条里现在的样子存到硬盘（停手 0.5 秒、收起、程序退出时）。只在这次打开期间（live）存：
    /// 记下、Esc 之后的那一下不再写回去。记新的：正文空了就清；接在条目上的：和打开时一样就清。
    func persist(announce: Bool = false) {
        guard let drafts, live else { return }
        let words = state.words
        let fresh = freshPictures(in: words)
        guard let note = saved else {
            if words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return drafts.clear(note: nil) }
            return drafts.write(Draft(note: nil, words: words), pictures: fresh, announce: announce)
        }
        guard CaptureState.hasUnsaved(words, baseline: baseline) else { return drafts.clear(note: note.id) }
        drafts.write(Draft(note: note.id, editing: state.editing, words: words), pictures: fresh, announce: announce)
    }

    /// 启动后第一次建输入条时：把上次记新想法时没记下的读回内存（下次打开输入条就在）。
    func restore() {
        guard let (draft, pictures) = drafts?.read(note: nil) else { return }
        self.draft = draft.words.trimmingCharacters(in: .whitespacesAndNewlines)
        draftPictures = pictures.mapValues { Attachment(origin: .fresh($0), image: NSImage(data: $0.data)) }
        Log.write("草稿：读回了新想法 · \(self.draft.count) 字 · \(pictures.count) 张图")
    }

    /// 打开输入条（没有摘录）时先看有没有接在条目上、上次没记下的：有就接着那一条。
    /// 那一条已经不在了（删了、进了废纸篓）：退成新想法的草稿，接在已有的草稿后面，一个字不丢。
    func takePending() -> (draft: Draft, pictures: [String: Picture], note: Note)? {
        guard let drafts else { return nil }
        let notes = model.store.all()
        for pending in drafts.pending() {
            guard let id = pending.note, let (draft, pictures) = drafts.read(note: id) else { continue }
            if let note = notes.first(where: { $0.id == id }) {
                Log.write("草稿：读回了接在条目上的 · \(draft.words.count) 字 · \(pictures.count) 张新图")
                return (draft, pictures, note)
            }
            fold(draft, pictures: pictures)
            drafts.clear(note: id)
        }
        return nil
    }

    /// 那一条已经不在了：它的字和还没存的图并进新想法的草稿（原来那一条里的图随它进了废纸篓，标记去掉）。
    private func fold(_ orphan: Draft, pictures: [String: Picture]) {
        let words = orphan.words.replacingOccurrences(of: "!\\[\\]\\((?!\(FreshLink.prefix))[^)]*\\)", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return }
        draft = draft.isEmpty ? words : draft + "\n\n" + words
        for (link, picture) in pictures { draftPictures[link] = Attachment(origin: .fresh(picture), image: NSImage(data: picture.data)) }
        drafts?.write(Draft(note: nil, words: draft), pictures: freshPictures(in: draft, from: draftPictures), announce: true)
        Log.write("草稿：接着的那一条已不在，\(words.count) 字并进新想法的草稿")
    }

    /// 「放弃」：不要上次没记下的改动，回到磁盘上那一条的样子，接着照常用。
    func discardResumed() {
        guard let note = saved else { return }
        drafts?.clear(note: note.id)
        state.resumed = false
        state.words = baseline
        state.focus += 1
    }

    /// 接着上次没记下的（1.11.0）：改已有的那一条，或抓了摘录之后补的话。最上面一行说明，「放弃」回到那一条在磁盘上的样子。
    func resume(_ note: Note, words: String, pictures: [String: Picture], editing: Bool, pinned: Bool, beside: NSRect?) {
        state.editing = editing
        state.pinned = pinned
        state.fromDraft = false
        state.resumed = true
        state.editingID = editing ? note.id : ""
        state.excerpt = note.excerpt
        state.pictures = savedPictures(of: note).merging(pictures.mapValues { Attachment(origin: .fresh($0), image: NSImage(data: $0.data)) }) { a, _ in a }
        state.words = words
        baseline = editing ? note.words : ""
        state.thing = note.thing
        saved = note
        present(at: beside)
    }

    func savedPictures(of note: Note) -> [String: Attachment] {
        Dictionary(note.images.map { ($0, Attachment(origin: .saved, image: model.thumbnail($0, of: note))) }, uniquingKeysWith: { a, _ in a })
    }

    /// 正文里还没存的图（临时链接 → 图）。
    func freshPictures(in words: String, from pool: [String: Attachment]? = nil) -> [String: Picture] {
        var found: [String: Picture] = [:]
        for link in Markup.images(in: words) {
            if case .fresh(let picture)? = (pool ?? state.pictures)[link]?.origin { found[link] = picture }
        }
        return found
    }
}
