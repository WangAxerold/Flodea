// [INPUT]: Foundation · Language（引用的那一条没有字时，显示的字用哪种语言）
// [OUTPUT]: Markup：「我的话」里两种内嵌物的读写。图片 `![](链接)`（在正文里的位置就是它在文字里的位置；label 是交给 AI 时的编号「图 N」）· 引用另一条 `[[条目名|显示的字]]`
// [POS]: FlodeaCore 的内嵌语法定义。图片和引用都只存在正文里，没有第二份记录；编辑器、卡片、命令行都经这里认它们
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import Foundation

public enum Markup {
    public struct Reference: Equatable, Sendable {
        public let id: String           // 被引用条目的文件名（不含扩展名）
        public let alias: String        // 显示的字
        public let range: NSRange
    }

    private static let image = try! NSRegularExpression(pattern: #"!\[[^\]\n]*\]\(([^)\s]+)\)"#)
    /// 条目名的形状是 年月日-时分秒-毫秒，和 Obsidian 的双链写法兼容：`[[文件名|别名]]`。
    private static let reference = try! NSRegularExpression(pattern: #"\[\[(\d{8}-\d{6}-\d{3})(?:\|([^\]\n]*))?\]\]"#)

    // MARK: - 图片

    public static func images(in text: String) -> [String] {
        image.matches(in: text, range: whole(text)).compactMap { Range($0.range(at: 1), in: text).map { String(text[$0]) } }
    }

    public static func imageLine(_ link: String) -> String { "![](\(link))" }

    /// 正文拆成一段段：文字，或一张图的链接，按原来的先后。输入条把它摆成「文字 + 编号胶囊」，卡片照它画。
    public enum Piece: Equatable, Sendable {
        case text(String)
        case image(String)
    }

    public static func pieces(in text: String) -> [Piece] {
        var out: [Piece] = []
        var last = text.startIndex
        for match in image.matches(in: text, range: whole(text)) {
            guard let all = Range(match.range, in: text), let link = Range(match.range(at: 1), in: text) else { continue }
            if last < all.lowerBound { out.append(.text(String(text[last..<all.lowerBound]))) }
            out.append(.image(String(text[link])))
            last = all.upperBound
        }
        if last < text.endIndex { out.append(.text(String(text[last...]))) }
        return out
    }

    /// 去掉图片后的文字。图片单独成行时连那一行一起去掉，不留空行。
    public static func strippingImages(_ text: String) -> String {
        let stripped = image.stringByReplacingMatches(in: text, range: whole(text), withTemplate: "")
        return stripped.components(separatedBy: "\n")
            .reduce(into: [String]()) { lines, line in
                let blank = line.trimmingCharacters(in: .whitespaces).isEmpty
                if blank, lines.last?.trimmingCharacters(in: .whitespaces).isEmpty ?? true { return }     // 连续空行并成一个
                lines.append(blank ? "" : line)
            }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 第 n 张图（从 1 数）叫什么：界面上的编号胶囊和交给 AI 的文字用同一个叫法。
    public static func label(_ n: Int, language: Language = .current) -> String { language.text("图 \(n)", "Image \(n)") }

    /// 交给 AI：图片留在原位，写成 `![图 N](完整路径)`。编号按在这一条里出现的先后数；
    /// 路径里有空格或括号时用尖括号包起来，Markdown 才认得出整条路径。
    public static func labelingImages(in text: String, language: Language = .current, _ transform: (String) -> String) -> String {
        replacingImages(in: text) { n, link in "![\(label(n, language: language))](\(bracketed(transform(link))))" }
    }

    /// 把每张图换成 mark(第几张, 链接) 给的字，别的字不动。复制给 AI 的几种写法都经它。
    public static func replacingImages(in text: String, _ mark: (Int, String) -> String) -> String {
        var result = text
        let matches = image.matches(in: text, range: whole(text))
        for (index, match) in matches.enumerated().reversed() {
            guard let range = Range(match.range, in: result), let link = Range(match.range(at: 1), in: text) else { continue }
            result.replaceSubrange(range, with: mark(index + 1, String(text[link])))
        }
        return result
    }

    /// 路径里有空格或括号时用尖括号包起来，Markdown 链接才认得出整条路径。
    public static func bracketed(_ path: String) -> String {
        path.contains(where: { $0 == " " || $0 == "(" || $0 == ")" }) ? "<\(path)>" : path
    }

    /// 文字 + 图片 → 存盘的正文：图片各占一行，放在最后。（老写法：1.6.0 起输入条把图写在原位，不再用它拼）
    public static func compose(text: String, images: [String]) -> String {
        ([text.trimmingCharacters(in: .whitespacesAndNewlines)] + images.map(imageLine))
            .filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    /// 把图片链接换一遍（比如相对路径换成完整路径，交给 AI 时用）。
    public static func mappingImages(in text: String, _ transform: (String) -> String) -> String {
        var result = text
        for match in image.matches(in: text, range: whole(text)).reversed() {
            guard let range = Range(match.range(at: 1), in: result) else { continue }
            result.replaceSubrange(range, with: transform(String(result[range])))
        }
        return result
    }

    // MARK: - 引用

    public static func references(in text: String) -> [Reference] {
        reference.matches(in: text, range: whole(text)).compactMap { match in
            guard let id = Range(match.range(at: 1), in: text) else { return nil }
            let alias = Range(match.range(at: 2), in: text).map { String(text[$0]) } ?? ""
            return Reference(id: String(text[id]), alias: alias.isEmpty ? String(text[id]) : alias, range: match.range)
        }
    }

    public static func reference(to note: Note) -> String {
        "[[\(note.id)|\(alias(for: note))]]"
    }

    /// 引用显示的字：那一条的第一行，去掉会破坏语法的字符，最多 18 个字。
    public static func alias(for note: Note) -> String {
        var source = note.text.isEmpty ? note.excerpt : note.text
        for nested in references(in: source).reversed() {            // 它自己引用了别的条目：用那个引用显示的字，不露出条目名
            if let range = Range(nested.range, in: source) { source.replaceSubrange(range, with: nested.alias) }
        }
        let line = source.components(separatedBy: "\n").first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? ""
        let clean = line.filter { !"[]|*`=#>".contains($0) }.trimmingCharacters(in: .whitespaces)
        return clean.count > 18 ? String(clean.prefix(18)) + "…" : (clean.isEmpty ? Language.current.text("一条记录", "A note") : clean)
    }

    private static func whole(_ text: String) -> NSRange { NSRange(text.startIndex..., in: text) }
}

extension Note {
    /// 我的话里附的图片（链接，按出现顺序）。
    public var images: [String] { Markup.images(in: words) }
    /// 我的话去掉图片后的文字。
    public var text: String { Markup.strippingImages(words) }
    /// 引用了哪些条目。
    public var references: [String] { Markup.references(in: words).map(\.id) }
}
