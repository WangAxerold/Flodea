// [INPUT]: FlodeaCore.Query / Heading · t()
// [OUTPUT]: Query 各取值（类型 · 状态 · 时间 · 分组 · 排序）和分段标题（Heading）在界面上怎么说（按界面语言）· Query.summary（给新的固定入口当默认名字）
// [POS]: FlodeaApp/Panel 的筛选说法；筛选、分组排序的卡片在 Popovers.swift（里面有什么在 Choices.swift），筛选逻辑在 FlodeaCore.Query
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import FlodeaCore
import SwiftUI

extension Query.Kind {
    var label: String {
        switch self {
        case .any: t("全部类型", "All types")
        case .idea: t("想法", "Ideas")
        case .excerpt: t("摘录", "Excerpts")
        case .image: t("带图", "With images")
        }
    }
}
extension Query.Status {
    var label: String {
        switch self {
        case .any: t("全部（不含已归档）", "All (not archived)")
        case .open: t("只看没用过的", "Unused only")
        case .done: t("只看已用的", "Used only")
        case .archived: t("已归档", "Archived")
        }
    }
    var short: String {
        switch self {
        case .any: t("状态", "Status")
        case .open: t("没用过", "Unused")
        case .done: t("已用", "Used")
        case .archived: t("已归档", "Archived")
        }
    }
}
extension Query.Period {
    var label: String {
        switch self {
        case .any: t("不限时间", "Any time")
        case .today: t("今天", "Today")
        case .week: t("近 7 天", "Last 7 days")
        case .month: t("近 30 天", "Last 30 days")
        }
    }
}
extension Query.Grouping {
    var label: String {
        switch self {
        case .thing: t("按事", "By topic")
        case .day: t("按日期", "By date")
        case .tag: t("按标签", "By tag")
        case .none: t("不分组", "No groups")
        }
    }
}
extension Query.Sort {
    var label: String {
        switch self {
        case .newest: t("新的在前", "Newest first")
        case .oldest: t("旧的在前", "Oldest first")
        }
    }
}

extension Heading {
    /// 段的标题。事的名字经 shown 写（未分组按界面语言写）。
    func title(_ shown: (String) -> String) -> String {
        switch self {
        case .none: ""
        case .thing(let thing): shown(thing)
        case .tag(let tag): "#" + tag
        case .untagged: t("无标签", "No tags")
        case .day(.today): t("今天", "Today")
        case .day(.yesterday): t("昨天", "Yesterday")
        case .day(.week): t("近 7 天", "Last 7 days")
        case .day(.month): t("近 30 天", "Last 30 days")
        case .day(.earlier): t("更早", "Earlier")
        }
    }
}

extension Query {
    /// 这组条件用一句话怎么说。给新的固定入口当默认名字。
    func summary(_ shown: (String) -> String) -> String {
        var parts = things.map(shown).sorted() + tags.sorted().map { "#" + $0 }
        if kind != .any { parts.append(kind.label) }
        if status != .any { parts.append(status.short) }
        if period != .any { parts.append(period.label) }
        if parts.isEmpty { parts.append(grouping.label) }
        return parts.joined(separator: " · ")
    }
}
