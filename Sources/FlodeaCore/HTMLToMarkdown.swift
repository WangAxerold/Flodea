// [INPUT]: 无（纯字符串处理）
// [OUTPUT]: HTMLToMarkdown.convert：剪贴板里的 HTML 片段 → Markdown，文字一字不改，只保留结构
// [POS]: FlodeaCore 的抓取保真环节；FlodeaApp/Selection 拿到富文本后调它，失败时退回纯文本
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import Foundation

public enum HTMLToMarkdown {
    public static func convert(_ html: String) -> String {
        var writer = Writer()
        var rest = Substring(html)
        while let open = rest.firstIndex(of: "<") {
            writer.text(String(rest[..<open]))
            let tail = rest[open...]
            if tail.hasPrefix("<!--") {
                rest = tail.range(of: "-->").map { tail[$0.upperBound...] } ?? ""
            } else if let close = tail.firstIndex(of: ">") {
                writer.tag(String(tail[tail.index(after: open)..<close]))
                rest = tail[tail.index(after: close)...]
            } else {
                rest = ""
            }
        }
        writer.text(String(rest))
        return writer.finish()
    }
}

/// 边读边写。行内标记（粗体、斜体、代码、链接）延迟到下一段真实文字前才落笔，
/// 这样标记永远贴着文字，不会写出 `** 粗体 **` 这种不生效的形状。
private struct Writer {
    private var out = ""
    private var pending: [String] = []          // 已开未落笔的行内标记
    private var open: [String: Int] = [:]       // 行内标记的嵌套深度
    private var spans: [String] = []            // <span> 对应的标记（或空）
    private var links: [String] = []
    private var lists: [Int?] = []              // nil = 无序，数字 = 有序且下一个序号
    private var skip = 0                        // style / script / head 内
    private var pre = false

    private static let blocks: Set = ["p", "div", "section", "article", "table", "ul", "ol",
                                      "blockquote", "header", "footer", "figure"]
    private static let skipped: Set = ["style", "script", "head", "title", "svg"]

    mutating func tag(_ raw: String) {
        let closing = raw.hasPrefix("/")
        let body = closing ? String(raw.dropFirst()) : raw
        let name = body.prefix { !$0.isWhitespace && $0 != "/" }.lowercased()

        if Self.skipped.contains(name) { skip += closing ? -1 : 1; return }
        guard skip <= 0 else { return }

        switch name {
        case "b", "strong": inline("**", closing)
        case "i", "em": inline("*", closing)
        case "code" where !pre: inline("`", closing)
        case "span":
            if closing { if let mark = spans.popLast(), !mark.isEmpty { inline(mark, true) } }
            else { let mark = Self.spanMark(body); spans.append(mark); if !mark.isEmpty { inline(mark, false) } }
        case "a":
            if closing { closeLink() } else { links.append(Self.attribute("href", in: body)); pending.append("[") }
        case "br": out += "\n"
        case "pre":
            if closing { line(); out += "```" } else { paragraph(); out += "```\n" }
            pre = !closing
            if closing { paragraph() }
        case "h1", "h2", "h3", "h4", "h5", "h6":
            paragraph()
            if !closing { out += String(repeating: "#", count: Int(name.dropFirst()) ?? 1) + " " }
        case "ul", "ol":
            if closing { _ = lists.popLast() } else { lists.append(name == "ol" ? 1 : nil) }
            if lists.isEmpty { paragraph() }
        case "li" where !closing:
            line()
            out += String(repeating: "  ", count: max(lists.count - 1, 0))
            if let last = lists.indices.last, let n = lists[last] { out += "\(n). "; lists[last] = n + 1 }
            else { out += "- " }
        case "tr": line()
        case "td", "th": if closing { out += " | " }
        case _ where Self.blocks.contains(name): paragraph()
        default: break
        }
    }

    mutating func text(_ raw: String) {
        guard skip <= 0, !raw.isEmpty else { return }
        let decoded = Entities.decode(raw)
        if pre { out += decoded; return }
        let squeezed = decoded.replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        let core = squeezed.trimmingCharacters(in: .whitespaces)
        guard !core.isEmpty else {
            if !out.isEmpty, !out.hasSuffix("\n"), !out.hasSuffix(" ") { out += " " }
            return
        }
        if squeezed.hasPrefix(" "), !out.isEmpty, !out.hasSuffix("\n"), !out.hasSuffix(" ") { out += " " }
        out += pending.joined() + core
        pending = []
        if squeezed.hasSuffix(" ") { out += " " }
    }

    mutating func finish() -> String {
        out.replacingOccurrences(of: #" \| (?=\n|$)"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"[ \t]+\n"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - 行内标记

    private mutating func inline(_ mark: String, _ closing: Bool) {
        let depth = (open[mark] ?? 0) + (closing ? -1 : 1)
        open[mark] = max(depth, 0)
        if !closing, depth == 1 { pending.append(mark) }
        if closing, depth == 0 { closeMark(opened: mark, with: mark) }
    }

    private mutating func closeLink() {
        guard let href = links.popLast() else { return }
        let usable = !href.isEmpty && !href.hasPrefix("javascript:") && !href.hasPrefix("#")
        closeMark(opened: "[", with: usable ? "](\(href))" : "")
        if !usable, let bracket = out.range(of: "[", options: .backwards) { out.removeSubrange(bracket) }
    }

    /// 标记还没落笔（元素是空的）就直接撤掉；否则贴着文字收尾，尾随空格挪到标记外面。
    private mutating func closeMark(opened: String, with closer: String) {
        if let index = pending.lastIndex(of: opened) { pending.remove(at: index); return }
        let trailing = out.hasSuffix(" ")
        if trailing { out.removeLast() }
        out += closer + (trailing ? " " : "")
    }

    // MARK: - 分段

    private mutating func line() {
        if !out.isEmpty, !out.hasSuffix("\n") { out += "\n" }
    }

    private mutating func paragraph() {
        guard !out.isEmpty, lists.isEmpty else { line(); return }
        while out.hasSuffix(" ") { out.removeLast() }
        if !out.hasSuffix("\n\n") { out += out.hasSuffix("\n") ? "\n" : "\n\n" }
    }

    // MARK: - 属性

    private static func attribute(_ key: String, in tag: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: "\(key)\\s*=\\s*[\"']([^\"']*)[\"']", options: .caseInsensitive),
              let match = regex.firstMatch(in: tag, range: NSRange(tag.startIndex..., in: tag)),
              let range = Range(match.range(at: 1), in: tag) else { return "" }
        return Entities.decode(String(tag[range]))
    }

    /// 浏览器复制时常把粗体、斜体写成 span 的内联样式。
    private static func spanMark(_ tag: String) -> String {
        let style = attribute("style", in: tag).lowercased().replacingOccurrences(of: " ", with: "")
        if style.range(of: #"font-weight:(bold|[6-9]00)"#, options: .regularExpression) != nil { return "**" }
        if style.contains("font-style:italic") { return "*" }
        return ""
    }
}

private enum Entities {
    private static let named: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ",
        "mdash": "—", "ndash": "–", "hellip": "…", "middot": "·", "rarr": "→", "larr": "←",
        "lsquo": "‘", "rsquo": "’", "ldquo": "“", "rdquo": "”", "times": "×", "copy": "©",
    ]
    private static let pattern = try! NSRegularExpression(pattern: #"&(#x?[0-9a-fA-F]+|[a-zA-Z]+);"#)

    static func decode(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var result = ""
        var cursor = text.startIndex
        for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let whole = Range(match.range, in: text), let inner = Range(match.range(at: 1), in: text) else { continue }
            result += text[cursor..<whole.lowerBound]
            result += resolve(String(text[inner])) ?? String(text[whole])
            cursor = whole.upperBound
        }
        return result + text[cursor...]
    }

    private static func resolve(_ name: String) -> String? {
        if name.hasPrefix("#x") || name.hasPrefix("#X") {
            return UInt32(name.dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init).map { String($0) }
        }
        if name.hasPrefix("#") {
            return UInt32(name.dropFirst()).flatMap(Unicode.Scalar.init).map { String($0) }
        }
        return named[name]
    }
}
