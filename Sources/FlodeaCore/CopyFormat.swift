// [INPUT]: Note · Markup（replacingImages：每张图换成哪种写法）
// [OUTPUT]: CopyFormat.plain / list：把若干条目拼成交给 AI 的文字，图片留在原位，写法看 ImageStyle：
//           markdown `![图 N](完整路径)`（命令行）· ghostex `[Image #N](完整路径)`（浮窗的复制，1.6.1：贴进 Ghostex 就是缩略图 + 原位标记）；
//           html：同样的内容做成 HTML，图片按原位内嵌（data:），复制时和纯文字放在同一项里，给认图文的去处；
//           pasteSteps：「贴到前台」的分段（1.7.0）：文字、图、文字、图……字里图的位置留 [图 N]，图的文件名带同一个编号，多条之间空一行
// [POS]: FlodeaCore 的输出格式；浮窗的复制和命令行的 ls / show 共用
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import Foundation

public enum CopyFormat {
    /// 图片在文字里写成什么样。编号每条从 1 数。
    public enum ImageStyle: Sendable {
        case markdown       // ![图 N](完整路径)：命令行，终端里的 agent 照路径读图
        case ghostex        // [Image #N](完整路径)：浮窗的复制。Ghostex 粘贴时认这个写法，变成缩略图和原位的图片标记（1.6.1 实测）

        func mark(_ n: Int, _ path: String, language: Language) -> String {
            switch self {
            case .markdown: "![\(Markup.label(n, language: language))](\(Markup.bracketed(path)))"
            case .ghostex: "[Image #\(n)](\(Markup.bracketed(path)))"
            }
        }
    }

    /// 单条的文字：摘录用引用块，我的话接在后面。只有我的话时就是原话，方便直接当 prompt 发。
    /// resolve：把正文里的图片链接换成对方能直接打开的路径（完整路径），图片留在原位、按 style 写。不传就原样。
    public static func text(_ note: Note, style: ImageStyle = .markdown, language: Language = .current, resolve: ((String) -> String)? = nil) -> String {
        render(note) { n, link in resolve.map { style.mark(n, $0(link), language: language) } }
    }

    /// 复制：多条之间空一行。
    public static func plain(_ notes: [Note], style: ImageStyle = .markdown, language: Language = .current, resolve: ((Note, String) -> String)? = nil) -> String {
        joined(notes, asList: false) { note in text(note, style: style, language: language, resolve: resolve.map { r in { r(note, $0) } }) }
    }

    /// 复制成编号列表：`1. …`，条目内的续行缩进三格，粘进对话框仍是一个列表。
    public static func list(_ notes: [Note], style: ImageStyle = .markdown, language: Language = .current, resolve: ((Note, String) -> String)? = nil) -> String {
        joined(notes, asList: true) { note in text(note, style: style, language: language, resolve: resolve.map { r in { r(note, $0) } }) }
    }

    /// 和 plain / list 一样的内容做成 HTML：字原样（转义、换行变 <br>），每张图在原位换成内嵌的图（data:），读不到的图写成「图 N」。
    /// 复制时和纯文字放在同一项里：终端和 Ghostex 只取纯文字，文本编辑、备忘录这类认 HTML 的去处拿到按原位排好的图。
    public static func html(_ notes: [Note], asList: Bool, language: Language = .current, image: (Note, String) -> (data: Data, type: String)?) -> String {
        var tags: [String] = []
        let text = joined(notes, asList: asList) { note in
            render(note) { n, link in
                let alt = Markup.label(n, language: language)
                tags.append(image(note, link).map { "<img src=\"data:\($0.type);base64,\($0.data.base64EncodedString())\" alt=\"\(alt)\" style=\"max-width:480px\">" } ?? escape(alt))
                return "\u{E000}\(tags.count - 1)\u{E001}"         // 先占位，转义完再换成图
            }
        }
        var body = escape(text).replacingOccurrences(of: "\n", with: "<br>\n")
        for (index, tag) in tags.enumerated() { body = body.replacingOccurrences(of: "\u{E000}\(index)\u{E001}", with: tag) }
        return "<meta charset=\"utf-8\"><div>\(body)</div>"
    }

    // MARK: - 贴到前台（1.7.0）

    /// 贴到前台的一段：一段文字，或一张图（完整路径 + 贴过去用的文件名）。
    public enum PasteStep: Equatable, Sendable {
        case text(String)
        case image(path: String, name: String)
    }

    /// 把几条拆成一段段：文字里图的位置留「[图 N]」，紧跟着贴这张图；图的文件名用同一个编号（图 1.png）。
    /// 编号在这一次要贴的几条里连着数：去处（Claude 桌面版、网页聊天）的附件是一整排，连着数才对得上。
    /// 摘录照复制的写法（引用块）；多条之间空一行；相邻的文字并成一段；没有内容的条目跳过。
    public static func pasteSteps(_ notes: [Note], language: Language = .current, resolve: (Note, String) -> String) -> [PasteStep] {
        var steps: [PasteStep] = []
        var number = 0
        func addText(_ t: String) {
            guard !t.isEmpty else { return }
            if case .text(let last)? = steps.last { steps[steps.count - 1] = .text(last + t) } else { steps.append(.text(t)) }
        }
        for note in notes {
            var found: [Int: (path: String, name: String)] = [:]       // 第几张（这一条里）→ 图；替换是从后往前做的，按编号收好再排
            let base = number
            let text = render(note) { n, link in
                let path = resolve(note, link)
                let ext = (path as NSString).pathExtension.lowercased()
                found[n] = (path, Markup.label(base + n, language: language) + "." + (ext.isEmpty ? "png" : ext))
                return "\u{E000}[\(Markup.label(base + n, language: language))]\u{E001}"
            }
            guard !text.isEmpty else { continue }
            number += found.count
            let images = found.keys.sorted().map { found[$0]! }
            if !steps.isEmpty { addText("\n\n") }
            var rest = Substring(text)
            for image in images {                                   // 记号之后切开，插进这张图
                guard let close = rest.range(of: "\u{E001}") else { break }
                addText(String(rest[..<close.lowerBound]).replacingOccurrences(of: "\u{E000}", with: ""))
                steps.append(.image(path: image.path, name: image.name))
                rest = rest[close.upperBound...]
            }
            addText(String(rest))
        }
        return steps
    }

    // MARK: -

    private static func render(_ note: Note, mark: (Int, String) -> String?) -> String {
        let quoted = note.excerpt.isEmpty ? "" : note.excerpt
            .components(separatedBy: "\n").map { $0.isEmpty ? ">" : "> " + $0 }.joined(separator: "\n")
        let words = Markup.replacingImages(in: note.words) { n, link in mark(n, link) ?? Markup.imageLine(link) }
        return [quoted, words].filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    private static func joined(_ notes: [Note], asList: Bool, _ one: (Note) -> String) -> String {
        guard asList else { return notes.map(one).joined(separator: "\n\n") }
        return notes.enumerated().map { index, note in
            let lines = one(note).components(separatedBy: "\n")
            let head = "\(index + 1). \(lines.first ?? "")"
            let rest = lines.dropFirst().map { $0.isEmpty ? "" : "   " + $0 }
            return ([head] + rest).joined(separator: "\n")
        }.joined(separator: "\n")
    }

    private static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
    }
}
