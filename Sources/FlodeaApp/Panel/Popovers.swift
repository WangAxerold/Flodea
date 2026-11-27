// [INPUT]: Model（popover / choices(for:) / pick / choiceCursor / layoutChanged / filter / naming / views）· Choice / ChoiceGroup / Popover（Choices.swift）· Ink · IconButton · Flow · popCard · t()
// [OUTPUT]: PopoverButtons（顶栏里分组、筛选两个只有图标的按钮；收起时「不是默认」的痕迹：分组一个墨点、筛选一个数字）
//           · PopoverLayer（浮在列表上面的那张卡片 + 点卡片外面就收起的透明层；不占布局高度，列表不动）· PopoverAnchors（按钮在浮窗里的位置，卡片挂在它下面）
// [POS]: FlodeaApp/Panel 的悬浮卡片画法（1.8.0 第二轮定稿：图标按钮 + 紧凑分段卡片）；卡片里有什么在 Choices.swift
//        卡片画在浮窗自己的窗口里，不另开窗口：浮窗是不抢焦点的面板，键盘一直在列表的接键框上，卡片接不走键盘和输入法
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import FlodeaCore
import SwiftUI

/// 按钮在浮窗里的位置（浮窗内容的坐标）：卡片挂在按钮下面、右边和按钮对齐。
struct PopoverAnchors: PreferenceKey {
    static let defaultValue: [Popover: CGRect] = [:]
    static func reduce(value: inout [Popover: CGRect], nextValue: () -> [Popover: CGRect]) { value.merge(nextValue()) { $1 } }
    static let space = "panel"
}

private extension View {
    func anchors(_ which: Popover) -> some View {
        background { GeometryReader { box in Color.clear.preference(key: PopoverAnchors.self, value: [which: box.frame(in: .named(PopoverAnchors.space))]) } }
    }
}

// MARK: - 顶栏里的两个按钮

struct PopoverButtons: View {
    @ObservedObject var model: Model

    var body: some View {
        HStack(spacing: 2) { button(.layout); button(.filter) }
    }

    private func button(_ which: Popover) -> some View {
        IconButton(symbol: which == .layout ? "rectangle.grid.1x2" : "line.3.horizontal.decrease", name: name(which), lit: model.popover == which) {
            withAnimation(.easeOut(duration: 0.12)) { model.toggle(which) }
        }
        .overlay(alignment: .topTrailing) { trace(which) }
        .anchors(which)
    }

    /// 读屏念的：是哪个按钮 + 现在是什么样。
    private func name(_ which: Popover) -> String {
        switch which {
        case .layout: t("分组和排序：", "Group and sort: ") + model.filter.grouping.label + t("，", ", ") + model.filter.sort.label
        case .filter:
            model.filter.activeFilters == 0 ? t("筛选", "Filter")
                : t("筛选：\(model.filter.activeFilters) 项在生效", "Filter: \(model.filter.activeFilters) active")
        }
    }

    /// 收起时的痕迹：分组排序不是默认 = 右上角一个墨点；筛选有条件在生效 = 角上标几个。
    /// 都是实心墨色（深色下是近白），外面描一圈浮窗底色，压在图标的线条上也分得开；不用彩色。
    @ViewBuilder private func trace(_ which: Popover) -> some View {
        let count = model.filter.activeFilters
        switch which {
        case .layout where model.layoutChanged:
            Circle().fill(Ink.mark).frame(width: 6, height: 6)
                .background(Circle().fill(Ink.paper).padding(-1.5))
                .offset(x: -3, y: 3).allowsHitTesting(false)
        case .filter where count > 0:
            Text("\(count)")
                .font(.system(size: 9, weight: .bold)).monospacedDigit().foregroundStyle(Ink.paper)
                .frame(minWidth: 13, minHeight: 13).background(Ink.mark, in: Capsule())
                .background(Capsule().fill(Ink.paper).padding(-1.5))
                .offset(x: -3, y: -1).allowsHitTesting(false)              // 收在按钮里面：右边紧挨着图钉，伸出去会压到它的底色
        default: EmptyView()
        }
    }
}

// MARK: - 浮在列表上面的卡片

/// 盖在整个浮窗内容上的一层：卡片 + 卡片外面（顶栏以下）一层几乎透明的底，点一下就收起。顶栏不盖：点另一个按钮直接换成那一张。
/// 卡片挂在按钮正下方、右边和按钮对齐，左右不出浮窗；比浮窗剩下的高度还高时在卡片里面滚。
struct PopoverLayer: View {
    @ObservedObject var model: Model
    let anchors: [Popover: CGRect]

    var body: some View {
        GeometryReader { box in
            if let which = model.popover, let anchor = anchors[which] {
                // 两张卡片一样宽：268 正好是浮窗默认宽度下从左边留白到筛选按钮右沿，分段每格都留得出字距。
                // 右边尽量和自己的按钮对齐，往左放不下就贴着左边留白；浮窗再窄就只是不出浮窗。
                let width = min(268, box.size.width - 28)
                let left = min(max(anchor.maxX - width, 14), box.size.width - 14 - width)
                let top = anchor.maxY + 6
                ZStack(alignment: .topLeading) {
                    Color.black.opacity(0.001)
                        .frame(width: box.size.width, height: max(0, box.size.height - anchor.maxY))
                        .padding(.top, anchor.maxY)
                        .onTapGesture { withAnimation(.easeOut(duration: 0.12)) { model.popover = nil } }
                    PopoverCard(model: model, which: which)
                        .frame(width: width)
                        .frame(maxHeight: max(80, box.size.height - top - 14), alignment: .top)
                        .padding(.leading, left).padding(.top, top)
                        .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
                }
            }
        }
    }
}

private struct PopoverCard: View {
    @ObservedObject var model: Model
    let which: Popover

    var body: some View {
        ViewThatFits(in: .vertical) {                   // 放得下就按内容的高度；放不下就在卡片里滚
            content
            ScrollView { content }
        }
        .padding(.vertical, 12).padding(.horizontal, 14)
        .popCard()
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            if which == .filter { head }
            SegmentChoices(model: model, groups: model.choices(for: which))
            if which == .filter { SaveView(model: model) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 筛选卡片顶上：「筛选」+ 有条件在生效时的「清除」（放在顶上：事多了卡片要滚，放底下就看不到）。
    private var head: some View {
        HStack {
            Text(t("筛选", "Filter")).font(.system(size: 12, weight: .semibold))
            Spacer()
            if model.filter.activeFilters > 0 { Clear(model: model) }
        }
        .padding(.bottom, 10)
    }
}

/// 清掉筛选和搜索，分组排序留着。
private struct Clear: View {
    @ObservedObject var model: Model
    var body: some View {
        Button(t("清除", "Clear")) { model.filter = model.filter.keepingLayout }
            .buttonStyle(.plain).font(.system(size: 11.5)).foregroundStyle(.secondary)
            .accessibilityLabel(t("清除筛选", "Clear filters"))
    }
}

// MARK: - 卡片里：紧凑的分段，左边一列节名；事、标签、入口是一排小块

private struct PopChip: View {
    let title: String
    let name: String                                    // 读屏念的：完整说法
    let on: Bool
    let cursor: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: on ? .medium : .regular))
                .lineLimit(1)
                .padding(.horizontal, 10).frame(height: 22)
                .background(on ? Ink.lift : hovering ? Ink.lift.opacity(0.6) : Ink.veil, in: RoundedRectangle(cornerRadius: 6))
                .overlay { if cursor { RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.45), lineWidth: 1) } }
                .foregroundStyle(on ? HierarchicalShapeStyle.primary : .secondary)
                .fixedSize()
                .contentShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(name == title ? "" : name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct SegmentChoices: View {
    @ObservedObject var model: Model
    let groups: [ChoiceGroup]

    var body: some View {
        Grid(alignment: .topLeading, horizontalSpacing: 10, verticalSpacing: 9) {
            ForEach(groups) { group in
                GridRow {
                    Text(group.title).font(.system(size: 11)).foregroundStyle(.secondary).frame(height: 24).fixedSize()
                    if group.multi || group.id == "view" {
                        Flow(spacing: 5) {
                            ForEach(group.choices) { choice in
                                PopChip(title: choice.short, name: choice.title, on: choice.on, cursor: model.choiceCursor == choice.id) { model.pick(choice) }
                                    .removable(choice.remove)
                            }
                        }
                        .padding(.top, 1)
                    } else {
                        segments(group)
                    }
                }
            }
        }
    }

    private func segments(_ group: ChoiceGroup) -> some View {
        HStack(spacing: 0) {
            ForEach(group.choices) { choice in
                Button { model.pick(choice) } label: {
                    Text(choice.short)
                        .font(.system(size: 11.5, weight: choice.on ? .medium : .regular))
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity).frame(height: 22)
                        .background {
                            if choice.on { RoundedRectangle(cornerRadius: 6).fill(Ink.raised).shadow(color: .black.opacity(0.14), radius: 1, y: 0.5) }
                        }
                        .overlay { if model.choiceCursor == choice.id { RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.45)) } }
                        .foregroundStyle(choice.on ? HierarchicalShapeStyle.primary : .secondary)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(choice.title)
                .accessibilityAddTraits(choice.on ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Ink.veil, in: RoundedRectangle(cornerRadius: 8))
    }
}

// MARK: - 筛选卡片最下面：把当前条件存成固定入口

private struct SaveView: View {
    @ObservedObject var model: Model
    @FocusState private var typing: Bool

    private var canSave: Bool { !model.filter.clearingText.isDefault && !model.views.contains(where: model.isCurrent) }

    var body: some View {
        if let name = model.naming {
            TextField(t("入口的名字（回车存下，Esc 取消）", "View name (↩ to save, Esc to cancel)"), text: Binding(get: { name }, set: { model.naming = $0 }))
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .padding(.horizontal, 9).frame(height: 26)
                .background(Ink.veil, in: RoundedRectangle(cornerRadius: 7))
                .focused($typing)
                .onSubmit { model.saveView(named: name); model.naming = nil }
                .padding(.top, 12)
        } else if canSave {
            Button { model.naming = model.filter.summary(model.shown); typing = true } label: {
                Label(t("存为固定入口…", "Save as View…"), systemImage: "plus").labelStyle(.titleAndIcon)
                    .font(.system(size: 11.5)).frame(height: 24)
                    .foregroundStyle(.secondary)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 8)
            .accessibilityLabel(t("存为固定入口", "Save as View"))
        }
    }
}

private extension View {
    /// 能删的项（固定入口）右键「删除这个入口」；别的没有右键菜单。
    @ViewBuilder func removable(_ remove: (() -> Void)?) -> some View {
        if let remove {
            contextMenu { Button(t("删除这个入口", "Delete View"), role: .destructive, action: remove) }
        } else {
            self
        }
    }
}
