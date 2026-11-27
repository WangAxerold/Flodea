// [INPUT]: Foundation
// [OUTPUT]: Note（一条记录：三种状态 没用过 / 用过〔done〕/ 已归档〔archived〕，另有删除 = 进废纸篓；time = 改过内容的按修改时间、没改过的按记下的时间）· Source（来源）· 标签提取
// [POS]: FlodeaCore 的数据模型；编解码在 NoteCodec，落盘在 NoteStore
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import Foundation

/// 来源：全部可空。手写的想法四项都空。
public struct Source: Hashable, Sendable {
    public var app = ""
    public var title = ""
    public var url = ""
    public var by = ""      // 由会话放进来时的会话名

    public init(app: String = "", title: String = "", url: String = "", by: String = "") {
        self.app = app; self.title = title; self.url = url; self.by = by
    }
}

/// 一条记录。每样信息只存一处：
/// 归属 = thing（所在目录）· 标签 = words 里的 #词 · 摘录与否 = excerpt 是否为空 · 用过没有 = done · 收起来不看了 = archived · 改过内容 = edited。
public struct Note: Hashable, Identifiable, Sendable {
    public var id: String           // 文件名（不含扩展名），即创建时间
    public var thing: String
    public var created: Date
    public var done: Date?
    public var edited: Date?        // 最后一次改内容（摘录、我的话、图、标签）的时间；没改过 = nil。勾掉、换事、归档都不算改
    public var archived: Date?      // 归档的时间：平时的列表、搜索、计数都不含它；文件留在原处，随时放回
    public var excerpt: String      // 摘录原文，Markdown
    public var words: String        // 我的话
    public var source: Source

    public init(id: String, thing: String, created: Date, done: Date? = nil, edited: Date? = nil, archived: Date? = nil,
                excerpt: String = "", words: String = "", source: Source = Source()) {
        self.id = id; self.thing = thing; self.created = created; self.done = done; self.edited = edited; self.archived = archived
        self.excerpt = excerpt; self.words = words; self.source = source
    }

    public var isDone: Bool { done != nil }
    public var isArchived: Bool { archived != nil }
    /// 这一条的时间：改过内容的按最后一次修改，没改过的按记下的时候。排序、按日期分组、按时间筛选、卡片上写的都是它。
    public var time: Date { edited ?? created }
    public var isExcerpt: Bool { !excerpt.isEmpty }
    public var tags: [String] { Tags.extract(from: words) }

    /// 全文搜索用：摘录、我的话、来源都算。
    public func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return true }
        return [excerpt, words, source.app, source.title, source.url, thing]
            .contains { $0.localizedCaseInsensitiveContains(q) }
    }
}

public enum Tags {
    /// `#词`：# 前不能紧贴字母数字（排除网址锚点），词不能是纯数字（排除 #123）。
    private static let pattern = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\p{N}/&#])#([\p{L}\p{N}_-]+)"#)

    /// 文中每个 #词 的位置（含 # 号）。给编辑器和卡片上色用。
    public static func ranges(in text: String) -> [NSRange] {
        pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            guard let r = Range(match.range(at: 1), in: text), !text[r].allSatisfy(\.isNumber) else { return nil }
            return match.range
        }
    }

    public static func extract(from text: String) -> [String] {
        let range = NSRange(text.startIndex..., in: text)
        var seen = Set<String>()
        return pattern.matches(in: text, range: range).compactMap { match in
            guard let r = Range(match.range(at: 1), in: text) else { return nil }
            let tag = String(text[r])
            guard !tag.allSatisfy(\.isNumber), seen.insert(tag).inserted else { return nil }
            return tag
        }
    }
}
