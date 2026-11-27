// [INPUT]: Model（filter / views / things / tags / shown / isCurrent / deleteView / popover / choiceCursor）· FlodeaCore.Query · t()
// [OUTPUT]: Popover（顶栏的两张悬浮卡片：分组排序 · 筛选）· Choice / ChoiceGroup（卡片里的一项和一节）
//           · Model.choices(for:)（每张卡片有哪几节、每节哪几项、哪项选着、点了做什么）· toggle(_:)（点按钮：开这张、关别的；再点收起）· pick(_:)
//           · layoutChanged（分组或排序不是默认：按钮上留痕迹）· 卡片开着时的键盘：moveCursor（↑↓ ←→ 在项之间走）· pickCursor（↩ 或空格选它）
// [POS]: FlodeaApp/Panel 的「卡片里有什么」，不管画成什么样；画法在 Popovers.swift，筛选逻辑在 FlodeaCore.Query（1.8.0 第二轮）
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import FlodeaCore
import SwiftUI

/// 顶栏的两张悬浮卡片。卡片浮在列表上面、不占布局高度：点开点关，列表一个像素都不动。
enum Popover: String, Equatable { case layout, filter }

/// 卡片里的一项。
struct Choice: Identifiable {
    let id: String                                  // 节 + 取值，键盘的落点按它认
    let title: String                               // 完整说法（一行一项的菜单用）
    let short: String                               // 短说法（小块、分段用）
    let on: Bool
    var remove: (() -> Void)?                       // 能删的（固定入口）：右键删
    let run: () -> Void
}

/// 卡片里的一节。multi = 可以同时选几项（事、标签），第一项「全部」= 一个都不选。
struct ChoiceGroup: Identifiable {
    let id: String
    let title: String
    var multi = false
    let choices: [Choice]
}

extension Model {
    /// 分组或排序不是默认的：分组按钮上留一个安静的痕迹，卡片收起后也看得出列表是怎么摆的。
    var layoutChanged: Bool { filter.grouping != Query().grouping || filter.sort != Query().sort }

    /// 点顶栏的按钮：开这张（另一张跟着收），已经开着就收起。
    func toggle(_ which: Popover) {
        popover = popover == which ? nil : which
    }

    func choices(for which: Popover?) -> [ChoiceGroup] {
        switch which {
        case nil: []
        case .layout: [
            single("grouping", t("分组", "Group"), \.grouping) { ($0.label, $0.short) },
            single("sort", t("排序", "Sort"), \.sort) { ($0.label, $0.short) },
        ]
        case .filter: ([
            single("status", t("状态", "Status"), \.status) { ($0.label, $0.segment) },
            single("period", t("时间", "Date"), \.period) { ($0.label, $0.segment) },
            single("kind", t("类型", "Type"), \.kind) { ($0.label, $0.segment) },
            many("thing", t("事", "Topic"), things, \.things, all: t("全部的事", "All topics"), name: shown),
            tags.isEmpty ? nil : many("tag", t("标签", "Tag"), tags, \.tags, all: t("全部标签", "All tags")) { "#" + $0 },
            views.isEmpty ? nil : ChoiceGroup(id: "view", title: t("固定入口", "Saved views"), choices: views.map { view in
                Choice(id: "view:" + view.id, title: view.name, short: view.name, on: isCurrent(view),
                       remove: { [weak self] in self?.deleteView(view) }) { [weak self] in self?.filter = view.query }
            }),
        ] as [ChoiceGroup?]).compactMap { $0 }
        }
    }

    /// 点了卡片里的一项：立刻生效，卡片留着（分组和排序在同一张卡片里，可能连着改两样；点外面、再点按钮、Esc 才收）。
    func pick(_ choice: Choice) {
        choice.run()
        choiceCursor = choice.id
    }

    // MARK: - 卡片开着时的键盘：方向键在项之间走（第一下落在第一项或最后一项），↩ 或空格选它

    func moveCursor(_ step: Int) {
        let ids = choices(for: popover).flatMap { $0.choices.map(\.id) }
        guard !ids.isEmpty else { return }
        guard let at = choiceCursor.flatMap(ids.firstIndex(of:)) else { choiceCursor = step > 0 ? ids.first : ids.last; return }
        choiceCursor = ids[min(max(at + step, 0), ids.count - 1)]
    }

    func pickCursor() {
        guard let choice = choices(for: popover).flatMap(\.choices).first(where: { $0.id == choiceCursor }) else { return }
        pick(choice)
    }

    // MARK: - 两种节

    private func single<Value: CaseIterable & Hashable & RawRepresentable>(
        _ id: String, _ title: String, _ path: WritableKeyPath<Query, Value>, _ names: (Value) -> (String, String)
    ) -> ChoiceGroup where Value.RawValue == String {
        ChoiceGroup(id: id, title: title, choices: Value.allCases.map { value in
            let (full, short) = names(value)
            return Choice(id: id + ":" + value.rawValue, title: full, short: short, on: filter[keyPath: path] == value) { [weak self] in
                self?.filter[keyPath: path] = value
            }
        })
    }

    private func many(_ id: String, _ title: String, _ values: [String], _ path: WritableKeyPath<Query, Set<String>>,
                      all: String, name: (String) -> String) -> ChoiceGroup {
        let everything = Choice(id: id + ":*", title: all, short: t("全部", "All"), on: filter[keyPath: path].isEmpty) { [weak self] in
            self?.filter[keyPath: path] = []
        }
        return ChoiceGroup(id: id, title: title, multi: true, choices: [everything] + values.map { value in
            Choice(id: id + ":" + value, title: name(value), short: name(value), on: filter[keyPath: path].contains(value)) { [weak self] in
                self?.filter[keyPath: path].formSymmetricDifference([value])
            }
        })
    }
}

// MARK: - 分段里用的短说法（四个排一行也放得下）

extension Query.Status {
    var segment: String {
        switch self {
        case .any: t("全部", "All")
        case .open: t("没用过", "Unused")
        case .done: t("已用", "Used")
        case .archived: t("已归档", "Archived")
        }
    }
}
extension Query.Period {
    var segment: String {
        switch self {
        case .any: t("不限", "Any")
        case .today: t("今天", "Today")
        case .week: t("7 天", "7 days")
        case .month: t("30 天", "30 days")
        }
    }
}
extension Query.Kind {
    var segment: String {
        switch self {
        case .any: t("全部", "All")
        case .idea: t("想法", "Ideas")
        case .excerpt: t("摘录", "Excerpts")
        case .image: t("带图", "Images")
        }
    }
}
extension Query.Grouping {
    var short: String {
        switch self {
        case .none: t("不分组", "None")
        case .thing: t("按事", "Topic")
        case .day: t("按日期", "Date")
        case .tag: t("按标签", "Tag")
        }
    }
}
extension Query.Sort {
    var short: String {
        switch self {
        case .newest: t("新的在前", "Newest")
        case .oldest: t("旧的在前", "Oldest")
        }
    }
}
