// [INPUT]: 无（纯字符串规则）
// [OUTPUT]: Typing：输入规则。newline（换行时续列表）· toggleList（多行切换列表）· toggleWrap（加粗等成对标记的加与去）· tagPrefix / mentionPrefix（光标是否正在打标签 / 正在 @ 另一条）
// [POS]: FlodeaCore 的输入规则；FlodeaApp/Capture/Editor 在换行时调它
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import Foundation

public enum Typing {
    public enum Newline: Equatable {
        case plain                          // 普通换行
        case continueWith(String)           // 换行并自动补上这段前缀（缩进 + 列表标记）
        case endList(remove: Int)           // 空的列表项：不换行，删掉这 remove 个字符（标记本身）
    }

    private static let markers = ["- [ ] ", "- [x] ", "- ", "* ", "+ ", "> "]

    /// line = 光标所在行里、光标之前的文字。
    public static func newline(after line: String) -> Newline {
        let indent = String(line.prefix { $0 == " " || $0 == "\t" })
        let rest = line.dropFirst(indent.count)

        for marker in markers where rest.hasPrefix(marker) {
            let next = marker == "- [x] " ? "- [ ] " : marker        // 新的待办项默认没勾
            return finish(body: rest.dropFirst(marker.count), line: line, next: indent + next)
        }
        let digits = rest.prefix(while: \.isNumber)
        let tail = rest.dropFirst(digits.count)
        if let number = Int(digits), let mark = tail.first, mark == "." || mark == ")", tail.dropFirst().hasPrefix(" ") {
            return finish(body: tail.dropFirst(2), line: line, next: "\(indent)\(number + 1)\(mark) ")
        }
        return .plain
    }

    private static func finish(body: Substring, line: String, next: String) -> Newline {
        body.allSatisfy(\.isWhitespace) ? .endList(remove: line.count) : .continueWith(next)
    }

    // MARK: - 列表按钮：选中的几行一起变成列表，已经是就变回去

    /// 一行拆成 缩进 · 列表标记 · 正文。不是列表行时标记为空。
    public static func split(_ line: String) -> (indent: String, marker: String, body: String) {
        let indent = String(line.prefix { $0 == " " || $0 == "\t" })
        let rest = line.dropFirst(indent.count)
        for marker in markers where rest.hasPrefix(marker) {
            return (indent, marker, String(rest.dropFirst(marker.count)))
        }
        let digits = rest.prefix(while: \.isNumber)
        let tail = rest.dropFirst(digits.count)
        if !digits.isEmpty, let mark = tail.first, mark == "." || mark == ")", tail.dropFirst().hasPrefix(" ") {
            return (indent, "\(digits)\(mark) ", String(tail.dropFirst(2)))
        }
        return (indent, "", String(rest))
    }

    /// ordered = 编号列表。几行已经全是这种列表 → 去掉标记；否则统一换成这种（原来是另一种的直接替换）。空行不动。
    public static func toggleList(_ lines: [String], ordered: Bool) -> [String] {
        let parts = lines.map(split)
        let filled = parts.filter { !$0.body.trimmingCharacters(in: .whitespaces).isEmpty || lines.count == 1 }
        let isKind: (String) -> Bool = { marker in ordered ? marker.first?.isNumber == true : marker == "- " }
        let allAlready = !filled.isEmpty && filled.allSatisfy { isKind($0.marker) }
        var number = 0
        return zip(lines, parts).map { line, part in
            if part.body.trimmingCharacters(in: .whitespaces).isEmpty && lines.count > 1 { return line }
            if allAlready { return part.indent + part.body }
            number += 1
            return part.indent + (ordered ? "\(number). " : "- ") + part.body
        }
    }

    // MARK: - 加粗、斜体、删除线、代码、高亮：成对标记

    public struct Edit: Equatable {
        public let replace: NSRange         // 把这一段
        public let with: String             // 换成这个
        public let select: NSRange          // 然后选中这里
    }

    /// 选区两侧已经是这对标记 → 去掉；否则包上。没选中时插入一对标记，光标落在中间。
    public static func toggleWrap(in text: String, selection: NSRange, marker: String) -> Edit {
        let string = text as NSString
        let size = (marker as NSString).length
        let inner = string.substring(with: selection)
        let before = NSRange(location: selection.location - size, length: size)
        let after = NSRange(location: NSMaxRange(selection), length: size)
        let wrapped = before.location >= 0 && NSMaxRange(after) <= string.length
            && string.substring(with: before) == marker && string.substring(with: after) == marker
            && !isPartOfLongerRun(string, before, after, marker)
        if wrapped {
            return Edit(replace: NSRange(location: before.location, length: selection.length + size * 2),
                        with: inner, select: NSRange(location: before.location, length: selection.length))
        }
        return Edit(replace: selection, with: marker + inner + marker,
                    select: NSRange(location: selection.location + size, length: selection.length))
    }

    /// 单个 * 的斜体不能把 ** 粗体的半边当成自己的标记。
    private static func isPartOfLongerRun(_ string: NSString, _ before: NSRange, _ after: NSRange, _ marker: String) -> Bool {
        guard marker == "*" else { return false }
        let left = before.location > 0 && string.substring(with: NSRange(location: before.location - 1, length: 1)) == "*"
        let right = NSMaxRange(after) < string.length && string.substring(with: NSRange(location: NSMaxRange(after), length: 1)) == "*"
        return left || right
    }

    // MARK: - 标签补全

    private static let mentionTail = try! NSRegularExpression(pattern: #"(?:^|[\s])@([^\s@\[\]]*)$"#)
    private static let tagTail = try! NSRegularExpression(pattern: #"(?:^|[\s])#([\p{L}\p{N}_-]*)$"#)

    /// 光标正跟在一个 @词 后面（@ 前是行首或空白，所以邮箱地址不算）→ 返回已打的那部分。用来引用另一条。
    public static func mentionPrefix(before head: String) -> String? {
        let line = head.components(separatedBy: "\n").last ?? ""
        guard let match = mentionTail.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
              let range = Range(match.range(at: 1), in: line) else { return nil }
        return String(line[range])
    }

    /// head = 光标之前的文字。光标正跟在一个 #词 后面（# 前是行首或空白）→ 返回已经打出的那部分，否则 nil。
    public static func tagPrefix(before head: String) -> String? {
        let line = head.components(separatedBy: "\n").last ?? ""
        guard let match = tagTail.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
              let range = Range(match.range(at: 1), in: line) else { return nil }
        return String(line[range])
    }
}

