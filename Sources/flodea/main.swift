// [INPUT]: FlodeaCore 的 NoteStore / CopyFormat / Language
// [OUTPUT]: 命令行 flodea（开发版里叫 flodea-dev）：things（英文别名 topics）· ls（默认不含已归档的，--archived 只看已归档的；新的在前，改过的按修改时间）· add · show · archive / unarchive（归档 / 放回，文件不搬）· root，供会话读写条目；读的是所在那一份 App 的数据目录；
//           说哪种话跟所在那一份 App 的设置走（FLODEA_LANG > App 设置里选的 > 系统语言）；事的名字照目录名原样打印，「Inbox」「未分组」都认作未分组
// [POS]: 会话进出 Flodea 的唯一入口，与浮窗共用同一份读写代码
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import FlodeaCore
import Foundation

Language.current = Language.resolve(choice: Language.choice(for: Config.flavor))
func t(_ zh: String, _ en: String) -> String { Language.current.text(zh, en) }

let me = Config.flavor.command                   // 正式版叫 flodea，开发版叫 flodea-dev
let usage = t("""
\(me) — 读写 \(Config.flavor.name) 里的条目

  \(me) things                       列出所有「事」和各自没用过的条数（不含已归档的）
  \(me) ls [事] [--all]               列出条目（默认只列没用过的；--all 连用过的一起；不写「事」= 全部；已归档的不列）
  \(me) ls [事] --archived            只列已归档的
  \(me) add <事> <文字> [--by 会话名]   放一条进去（只在用户明确要求时用）
  \(me) show <条目名>                 看某一条（正文里 [[条目名|…]] 引用的就是它）
  \(me) archive <条目名>…             归档：平时的列表里不再出现，文件留在原处（只在用户明确要求时用）
  \(me) unarchive <条目名>…           放回已归档的
  \(me) root                         打印数据目录
  \(me) root --all                   正式版和开发版各自的数据目录（不看 FLODEA_DATA；自检脚本用来拒绝碰真实数据）

读取不改变任何条目的状态。条目有三种状态：没用过 · 用过（勾掉）· 已归档；删除是进废纸篓。
列表新的在前，改过内容的按最后一次修改的时间。输出里的图片是完整路径，可以直接打开看；[[条目名|显示的字]] 是对另一条的引用。
""", """
\(me) — read and add notes in \(Config.flavor.name)

  \(me) topics                           List topics with the number of unused notes in each (archived ones not counted)
  \(me) ls [topic] [--all]               List notes (unused only unless --all; no topic = all topics; archived ones left out)
  \(me) ls [topic] --archived            List archived notes only
  \(me) add <topic> <text> [--by NAME]   Add a note (only when the user asks for it)
  \(me) show <note-id>                   Show one note (the one a [[note-id|…]] link points to)
  \(me) archive <note-id>…               Archive notes: hidden from the list, files stay where they are (only when the user asks)
  \(me) unarchive <note-id>…             Restore archived notes
  \(me) root                             Print the data folder
  \(me) root --all                       Print the data folders of Flodea and Flodea Dev (ignores FLODEA_DATA)

Reading never changes a note. A note is unused, used (marked) or archived; deleting moves it to the Trash.
Lists show the newest first; an edited note counts from its last edit. Image paths in the output are full paths you can open.
[[note-id|text]] is a link to another note. `things` works as another name for `topics`.
""")

var args = Array(CommandLine.arguments.dropFirst())
func flag(_ name: String) -> Bool {
    guard let i = args.firstIndex(of: name) else { return false }
    args.remove(at: i); return true
}
func option(_ name: String) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    let value = args[i + 1]
    args.removeSubrange(i...i + 1); return value
}
func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8)); exit(1)
}

let store = NoteStore()
let showAll = flag("--all")
let showArchived = flag("--archived")
let by = option("--by") ?? ""

func show(_ thing: String) {
    // 和浮窗同一套规则：已归档的只在 --archived 里出现；排序用同一个时间（改过的按修改时间）
    let notes = store.notes(in: thing)
        .filter { showArchived ? $0.isArchived : !$0.isArchived && (showAll || !$0.isDone) }
        .sorted(by: Query.Sort.newest.precedes)
    guard !notes.isEmpty else { return }
    print(t("## \(thing)（\(notes.count)）\n", "## \(thing) (\(notes.count))\n"))
    for note in notes {
        let meta = [note.id, note.isDone ? t("已用", "used") : nil, note.isArchived ? t("已归档", "archived") : nil,
                    note.edited.map { t("改于 ", "edited ") + NoteID.describe($0) },
                    note.source.app.isEmpty ? nil : note.source.app,
                    note.source.url.isEmpty ? nil : note.source.url].compactMap { $0 }
        print("<!-- \(meta.joined(separator: " · ")) -->")
        print(CopyFormat.text(note, resolve: { store.attachmentURL($0, of: note).path }) + "\n")
    }
}

switch args.first {
case "things", "topics":
    for thing in store.things() {
        print("\(thing)\t\(store.notes(in: thing).filter { !$0.isDone && !$0.isArchived }.count)")
    }
case "ls":
    let wanted = args.dropFirst().first.map(store.folder(for:))      // 「Inbox」「未分组」都认作未分组
    if let wanted, !store.things().contains(wanted) {
        fail(t("没有「\(wanted)」这件事。现有：\(store.things().joined(separator: "、"))",
               "There's no topic called \"\(wanted)\". Topics: \(store.things().joined(separator: ", "))"))
    }
    (wanted.map { [$0] } ?? store.things()).forEach(show)
case "add":
    guard args.count >= 3 else { fail(usage) }
    let words = args.dropFirst(2).joined(separator: " ")
    do {
        let note = try store.add(thing: args[1], words: words, source: Source(by: by))
        print(t("已放进「\(note.thing)」：\(store.url(of: note).path)", "Added to \(note.thing): \(store.url(of: note).path)"))
    } catch { fail(t("写入失败：\(error.localizedDescription)", "Couldn't save the note: \(error.localizedDescription)")) }
case "show":
    guard args.count >= 2, let note = store.all().first(where: { $0.id == args[1] }) else {
        fail(t("没有这一条：\(args.dropFirst().first ?? "")", "No note with that ID: \(args.dropFirst().first ?? "")"))
    }
    print("## \(note.thing) · \(note.id)\(note.isDone ? t(" · 已用", " · used") : "")\(note.isArchived ? t(" · 已归档", " · archived") : "")\n")
    print(CopyFormat.text(note, resolve: { store.attachmentURL($0, of: note).path }))
case "archive", "unarchive":
    let on = args[0] == "archive"
    let ids = Array(args.dropFirst())
    guard !ids.isEmpty else { fail(usage) }
    let all = store.all()
    let missing = ids.filter { id in !all.contains { $0.id == id } }
    guard missing.isEmpty else { fail(t("没有这一条：\(missing.joined(separator: "、"))", "No note with that ID: \(missing.joined(separator: ", "))")) }
    for id in ids {
        guard let note = all.first(where: { $0.id == id }) else { continue }
        do {
            try store.archive(note, on)
            print(on ? t("已归档：\(note.thing) · \(id)", "Archived: \(note.thing) · \(id)") : t("已放回：\(note.thing) · \(id)", "Restored: \(note.thing) · \(id)"))
        } catch { fail(t("写入失败：\(error.localizedDescription)", "Couldn't save the note: \(error.localizedDescription)")) }
    }
case "root":
    guard showAll else { print(store.root.path); break }
    for flavor in Flavor.allCases { print("\(flavor.rawValue)\t\(Config.locate(flavor, environment: [:]).root.path)") }
default:
    print(usage)
}
