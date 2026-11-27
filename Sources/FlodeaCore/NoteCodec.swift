// [INPUT]: Note / Source
// [OUTPUT]: NoteCodec.encode / decode（条目 ⇄ Markdown 文件正文）· NoteID（文件名 ⇄ 时间）
// [POS]: FlodeaCore 唯一的文件格式定义；浮窗、命令行、测试都经它读写。文件头：created · done（空 = 没用过）· edited（改过内容才有）· archived（归档了才有）· 来源四项（有才写）
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import Foundation

public enum NoteID {
    private static func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = format
        return f
    }
    static let file = formatter("yyyyMMdd-HHmmss-SSS")
    static let stamp = formatter("yyyy-MM-dd HH:mm:ss")

    public static func make(_ date: Date) -> String { file.string(from: date) }
    /// 文件头里时间的写法（`2026-11-19 18:51:02`），命令行打印修改时间也用它。
    public static func describe(_ date: Date) -> String { stamp.string(from: date) }
}

public enum NoteCodec {
    /// 文件正文：frontmatter + 引用块（摘录）+ 我的话。
    public static func encode(_ note: Note) -> String {
        var head = ["created: \(NoteID.stamp.string(from: note.created))",
                    "done:" + (note.done.map { " " + NoteID.stamp.string(from: $0) } ?? "")]
        // 1.8.0 新增的两行只在有值时写：没改过、没归档的条目文件和以前一字不差
        for (key, date) in [("edited", note.edited), ("archived", note.archived)] {
            if let date { head.append("\(key): \(NoteID.stamp.string(from: date))") }
        }
        let s = note.source
        for (key, value) in [("app", s.app), ("title", s.title), ("url", s.url), ("by", s.by)]
        where !value.isEmpty {
            head.append("\(key): \(oneLine(value))")
        }
        var parts = ["---\n" + head.joined(separator: "\n") + "\n---"]
        if !note.excerpt.isEmpty { parts.append(quote(note.excerpt)) }
        if !note.words.isEmpty { parts.append(guardLeadingQuote(note.words)) }
        return parts.joined(separator: "\n\n") + "\n"
    }

    public static func decode(_ text: String, id: String, thing: String) -> Note {
        let (fields, body) = splitFrontmatter(text)
        let (excerpt, words) = splitBody(body)
        return Note(
            id: id, thing: thing,
            created: fields["created"].flatMap(NoteID.stamp.date(from:))
                ?? NoteID.file.date(from: id) ?? .distantPast,
            done: fields["done"].flatMap(NoteID.stamp.date(from:)),
            edited: fields["edited"].flatMap(NoteID.stamp.date(from:)),
            archived: fields["archived"].flatMap(NoteID.stamp.date(from:)),
            excerpt: excerpt, words: words,
            source: Source(app: fields["app"] ?? "", title: fields["title"] ?? "",
                           url: fields["url"] ?? "", by: fields["by"] ?? ""))
    }

    // MARK: - frontmatter

    private static func splitFrontmatter(_ text: String) -> ([String: String], String) {
        let lines = text.components(separatedBy: "\n")
        guard lines.first == "---",
              let end = lines.dropFirst().firstIndex(of: "---") else { return ([:], text) }
        var fields: [String: String] = [:]
        for line in lines[1..<end] {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            fields[String(line[..<colon])] = value
        }
        return (fields, lines[(end + 1)...].joined(separator: "\n"))
    }

    // MARK: - 正文：开头连续的引用行 = 摘录，其余 = 我的话

    private static func splitBody(_ body: String) -> (excerpt: String, words: String) {
        let lines = body.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n")
        let quoted = lines.prefix { $0.hasPrefix(">") }
        let excerpt = quoted.map { line -> String in
            let rest = line.dropFirst()
            return String(rest.hasPrefix(" ") ? rest.dropFirst() : rest)
        }.joined(separator: "\n")
        var words = lines.dropFirst(quoted.count).joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if words.hasPrefix("\\>") { words.removeFirst() }
        return (excerpt, words)
    }

    private static func quote(_ text: String) -> String {
        text.components(separatedBy: "\n")
            .map { $0.isEmpty ? ">" : "> " + $0 }
            .joined(separator: "\n")
    }

    /// 我的话如果以 > 开头，转义一下，否则读回来会被当成摘录。
    private static func guardLeadingQuote(_ words: String) -> String {
        words.hasPrefix(">") ? "\\" + words : words
    }

    private static func oneLine(_ value: String) -> String {
        value.components(separatedBy: .newlines).joined(separator: " ")
    }
}
