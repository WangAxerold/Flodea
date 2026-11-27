// [INPUT]: Note / Tags
// [OUTPUT]: Query：浮窗的筛选 + 分组 + 排序，可组合、可存取。默认不分组、新的在前（1.8.0）。sections(of:sinkUsed:) 把全部条目变成要显示的几段；
//           每段带的是 Heading（哪件事 / 哪个标签 / 无标签 / 哪个日期段），怎么写成字由界面按语言定，这里不出任何界面文字。
//           时间一律用 Note.time（改过内容的按修改时间，没改过的按记下的时间）：排序、按日期分组、按时间筛选是同一个时间
// [POS]: FlodeaCore 的检索逻辑，全是纯函数；浮窗只负责把它画出来、把选项接上来
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import Foundation

/// 一段是按什么分出来的。界面按语言把它写成字；不分组时没有标题。
public enum Heading: Hashable, Sendable {
    case none
    case thing(String)
    case tag(String)
    case untagged
    case day(Day)

    /// 按日期分组的几段，从近到远。
    public enum Day: String, CaseIterable, Sendable { case today, yesterday, week, month, earlier }
}

/// 浮窗里的一段：怎么分出来的 + 直接显示的条目 + 收在段底的「已用」。
/// 「用过的排到最后」关着、只看某一种状态、看已归档时，done 是空的，全部按时间平铺在 open 里。
public struct NoteGroup: Equatable, Identifiable, Sendable {
    public let id: String
    public let heading: Heading
    public let open: [Note]
    public let done: [Note]
}

public struct Query: Equatable, Codable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable { case any, idea, excerpt, image }
    /// 状态：前三种都不含已归档的；已归档单独一种，只看它。
    public enum Status: String, Codable, CaseIterable, Sendable { case any, open, done, archived }
    public enum Period: String, Codable, CaseIterable, Sendable { case any, today, week, month }
    public enum Sort: String, Codable, CaseIterable, Sendable {
        case newest, oldest

        /// a 是否排在 b 前面。时间一样按条目名（也就是记下的时间）定，先后永远确定。
        public func precedes(_ a: Note, _ b: Note) -> Bool {
            self == .newest ? (a.time, a.id) > (b.time, b.id) : (a.time, a.id) < (b.time, b.id)
        }
    }
    public enum Grouping: String, Codable, CaseIterable, Sendable { case none, thing, day, tag }

    public var text = ""
    public var things: Set<String> = []         // 空 = 全部
    public var tags: Set<String> = []           // 空 = 全部；选了几个 = 带其中任一个
    public var kind = Kind.any
    public var status = Status.any
    public var period = Period.any
    public var grouping = Grouping.none
    public var sort = Sort.newest

    public init() {}

    /// 生效中的筛选条件个数（搜索、分组、排序不算）。
    public var activeFilters: Int {
        [!things.isEmpty, !tags.isEmpty, kind != .any, status != .any, period != .any].filter { $0 }.count
    }

    public var isDefault: Bool { self == Query() }

    /// 清掉筛选和搜索，分组和排序留着（它们在浮窗顶上单独摆着，不算筛选）。
    public var keepingLayout: Query {
        var plain = Query()
        plain.grouping = grouping
        plain.sort = sort
        return plain
    }

    // MARK: - 筛选

    public func matches(_ note: Note, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        // 已归档的只在「已归档」里出现；别的状态（含全部）一律不含它
        guard note.isArchived == (status == .archived) else { return false }
        if status == .open && note.isDone || status == .done && !note.isDone { return false }
        guard note.matches(text) else { return false }
        guard things.isEmpty || things.contains(note.thing) else { return false }
        guard tags.isEmpty || !tags.isDisjoint(with: note.tags) else { return false }
        switch kind {
        case .any: break
        case .idea: if note.isExcerpt { return false }
        case .excerpt: if !note.isExcerpt { return false }
        case .image: if note.images.isEmpty { return false }
        }
        switch period {
        case .any: return true
        case .today: return calendar.isDate(note.time, inSameDayAs: now)
        case .week: return note.time >= now.addingTimeInterval(-7 * 86400)
        case .month: return note.time >= now.addingTimeInterval(-30 * 86400)
        }
    }

    // MARK: - 分组与排序

    /// sinkUsed：用过的排到最后（设置里的一项，默认开）。开着且状态是「全部」时，每一段里已用的收到这一段的最后（done）；
    /// 否则已用的留在按时间排的原位。
    public func sections(of notes: [Note], sinkUsed: Bool = true, now: Date = Date(), calendar: Calendar = .current) -> [NoteGroup] {
        let kept = notes.filter { matches($0, now: now, calendar: calendar) }.sorted(by: sort.precedes)
        let sinks = sinkUsed && status == .any

        func section(_ id: String, _ heading: Heading, _ items: [Note]) -> NoteGroup? {
            guard !items.isEmpty else { return nil }
            return sinks ? NoteGroup(id: id, heading: heading, open: items.filter { !$0.isDone }, done: items.filter(\.isDone))
                         : NoteGroup(id: id, heading: heading, open: items, done: [])
        }

        switch grouping {
        case .none:
            return [section("all", .none, kept)].compactMap { $0 }
        case .thing:
            // 段的先后跟着排序走：新的在前时，最近有新条目（或刚改过）的事排前面
            var order: [String] = []
            for note in kept where !order.contains(note.thing) { order.append(note.thing) }
            return order.compactMap { thing in section("thing:" + thing, .thing(thing), kept.filter { $0.thing == thing }) }
        case .day:
            let buckets = Self.dayBuckets.map { day, test in (day, kept.filter { test($0.time, now, calendar) }) }
            var seen = Set<String>()
            let exclusive = buckets.map { day, items in (day, items.filter { seen.insert($0.thing + "/" + $0.id).inserted }) }
            let ordered = sort == .newest ? exclusive : exclusive.reversed()
            return ordered.compactMap { section("day:" + $0.0.rawValue, .day($0.0), $0.1) }
        case .tag:
            let counts = Dictionary(grouping: kept.flatMap(\.tags), by: { $0 }).mapValues(\.count)
            let names = counts.keys.sorted { (counts[$0]!, $1) > (counts[$1]!, $0) }
            return names.compactMap { tag in section("tag:" + tag, .tag(tag), kept.filter { $0.tags.contains(tag) }) }
                + [section("untagged", .untagged, kept.filter { $0.tags.isEmpty })].compactMap { $0 }
        }
    }

    /// 按日期分组的几段，从近到远；一条只落进它符合的第一段。
    private static let dayBuckets: [(Heading.Day, (Date, Date, Calendar) -> Bool)] = [
        (.today, { date, now, calendar in calendar.isDate(date, inSameDayAs: now) }),
        (.yesterday, { date, now, calendar in calendar.isDate(date, inSameDayAs: now.addingTimeInterval(-86400)) }),
        (.week, { date, now, _ in date >= now.addingTimeInterval(-7 * 86400) }),
        (.month, { date, now, _ in date >= now.addingTimeInterval(-30 * 86400) }),
        (.earlier, { _, _, _ in true }),
    ]
}
