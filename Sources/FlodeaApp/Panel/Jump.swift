// [INPUT]: Model（sections / showsDone / expanded / land / scrollRequest）· Ink（chip：胶囊的底）· popCard · t()
// [OUTPUT]: 一下到开头、一下到末尾。ListEdge · ScrollRequest（请列表滚到哪头）· ScrollSpot（列表停在哪、该给哪几头的入口）
//           · Model.jump（⌘↑ ⌘↓ 连选中一起挪、⇧ 连选 · Home / End 和点胶囊只滚）· JumpPill（滚动时浮出的胶囊，edge 算该在哪头出）· PillFade（胶囊出来时列表那一头淡出一截）· JumpLook（预览摆状态用）
// [POS]: FlodeaApp/Panel 的「到开头 / 到末尾」；PanelView 持有「刚滚过」的开关，按列表停在哪、最近往哪滚算出胶囊在哪头，交给 JumpPill 和 PillFade；按键在 Panel.swift
//        胶囊只在需要时出现：往下滚就在底边浮出「到末尾」，往上滚就在顶边浮出「回到开头」，停下 1.4 秒后淡出；到了那一头不出，一屏放得下不出；
//        不占布局高度、不推动列表，只有胶囊本身接点击（卡片的选中、双击，空处拖浮窗都不受影响）。不滚时发现不了，由快捷键卡片里的 ⌘↑ ⌘↓ 兜着
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import SwiftUI

/// 列表的两头。
enum ListEdge: Hashable { case top, bottom }

/// 请列表滚到哪头。由 PanelView 接，带过渡滚过去。
enum ScrollRequest: Equatable {
    case edge(ListEdge)
}

/// 列表现在停在哪儿。只看几何：内容比视野高多少、滚到了哪里。
enum ScrollSpot: Equatable {
    case fits, top, middle, bottom

    /// offset：内容顶上被滚出去多少；content：内容多高；container：视野多高。差几点也算到了（slack），免得手指一碰就闪。
    static func of(offset: CGFloat, content: CGFloat, container: CGFloat, slack: CGFloat = 4) -> ScrollSpot {
        guard content > container + slack else { return .fits }
        if offset <= slack { return .top }
        if offset >= content - container - slack { return .bottom }
        return .middle
    }

    /// 该给哪几头的入口：已经在的那一头不给，一屏放得下什么都不给。
    var offers: Set<ListEdge> {
        switch self {
        case .fits: []
        case .top: [.bottom]
        case .bottom: [.top]
        case .middle: [.top, .bottom]
        }
    }
}

extension Model {
    /// 到开头 / 到末尾。select：选中也挪过去（⌘↑ ⌘↓，extend = 按着 ⇧ 从起点连选过去）；不选：只滚（点胶囊、Home / End），选中留在原处。
    /// 到末尾时最后一段的「已用」收着就展开，落在真正的最后一条：到末尾多半是为了看用过的。分了组也只展开最后一段，别的段不动。
    func jump(_ edge: ListEdge, select: Bool = false, extend: Bool = false) {
        guard let last = sections.last else { return }
        if edge == .bottom, !last.done.isEmpty, !showsDone(last) { expanded.insert(last.id) }
        let ends = sections.flatMap { $0.open + (showsDone($0) ? $0.done : []) }
        guard let target = edge == .top ? ends.first : ends.last else { return }
        if select { land(on: target.key, extend: extend) }
        scrollRequest = .edge(edge)
    }
}

/// 预览摆状态用。正式运行都是 nil。
enum JumpLook {
    static var awake: ListEdge?                         // 摆成刚往这个方向滚过、胶囊开着的样子
    static var hover: ListEdge?                         // 摆成鼠标停在这一头的胶囊上
}

/// 滚动时浮出的胶囊：盖在列表上面的一层，只有胶囊本身接点击。edge = 现在该在哪头浮出（nil = 不出），由 PanelView 按 `JumpPill.edge` 算好传进来；
/// awake 也放在 PanelView：胶囊出来时列表那一头同时淡出一截（PillFade），两边要看同一个开关。
struct JumpPill: View {
    let edge: ListEdge?
    @Binding var awake: Bool
    let scrolling: Bool
    let go: (ListEdge) -> Void
    @State private var turn = 0

    /// 该在哪头浮出：刚滚过（awake）· 往哪滚就是哪头 · 已经在那一头就不出、一屏放得下不出。
    static func edge(awake: Bool, heading: ListEdge, spot: ScrollSpot) -> ListEdge? {
        let edge = JumpLook.awake ?? heading
        return awake && spot.offers.contains(edge) ? edge : nil
    }

    var body: some View {
        ZStack {
            if let edge {
                Pill(edge: edge, hold: { inside in if inside { turn += 1 } else { doze() } }) { go(edge) }
                    .frame(maxHeight: .infinity, alignment: edge == .top ? .top : .bottom)
                    .padding(edge == .top ? .top : .bottom, edge == .top ? 4 : 6)
                    .transition(.opacity.combined(with: .offset(y: edge == .top ? -5 : 5)))
            }
        }
        .animation(.easeOut(duration: 0.18), value: edge)
        .onChange(of: scrolling) { if scrolling { awake = true; turn += 1 } else { doze() } }
    }

    /// 停下 1.4 秒后收起；鼠标停在胶囊上时不收（离开胶囊再算 1.4 秒）。
    private func doze() {
        turn += 1
        let mine = turn
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { if turn == mine, JumpLook.awake == nil { awake = false } }
    }
}

/// 胶囊出来时列表那一头的遮罩：最外 18 点完全淡掉、往里 22 点慢慢回来，胶囊下面的字退下去、不和胶囊打架；胶囊收起就撤掉。只管画面，不挡点击。
struct PillFade: View {
    let edge: ListEdge?

    var body: some View {
        VStack(spacing: 0) {
            band(edge == .top, stops: [(.clear, 0), (.clear, 0.45), (.black, 1)])
            Rectangle().fill(.black)
            band(edge == .bottom, stops: [(.black, 0), (.clear, 0.55), (.clear, 1)])
        }
        .animation(.easeOut(duration: 0.18), value: edge)
    }

    private func band(_ on: Bool, stops: [(Color, CGFloat)]) -> some View {
        LinearGradient(stops: on ? stops.map { .init(color: $0.0, location: $0.1) } : [.init(color: .black, location: 0), .init(color: .black, location: 1)],
                       startPoint: .top, endPoint: .bottom)
            .frame(height: 40)
    }
}

private struct Pill: View {
    let edge: ListEdge
    let hold: (Bool) -> Void
    let action: () -> Void
    @State private var hovering = false

    private var lit: Bool { hovering || JumpLook.hover == edge }
    private var name: String { edge == .top ? t("回到开头", "Back to top") : t("到末尾", "Go to bottom") }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: edge == .top ? "arrow.up.to.line" : "arrow.down.to.line").font(.system(size: 9, weight: .semibold))
                Text(edge == .top ? t("回到开头", "Top") : t("到末尾", "Bottom"))
            }
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(lit ? .primary : .secondary)
            .padding(.horizontal, 9).frame(height: 22)
            .background(lit ? Ink.chipLit : Ink.chip, in: Capsule())    // 压在卡片的字上也读得清：底差不多不透明，深浅色各一档
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .popCard()                                       // 描边、阴影和快捷键、分组筛选卡片同一个质感
        .onHover { hovering = $0; hold($0) }
        .help(name + (edge == .top ? "（⌘↑）" : "（⌘↓）"))
        .accessibilityLabel(name)
    }
}
