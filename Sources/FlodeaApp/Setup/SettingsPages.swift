// [INPUT]: SettingsGroup / SettingsCard（一组画成一张卡片）· Setup · Lang / t() · Ink · dragsWindow
// [OUTPUT]: SettingsPage（顶上一排分页的一页放哪几组：通用〔通用 + 数据目录〕· 快捷键 · AI 会话 · 关于〔更新 + 关于〕；没有更新一组时去掉、空页不留）
//           · SettingsBody（分页那一排 + 选中的那一页：所有页叠在一起只露出选中的一页，窗口一直是最高那一页的高度、换页不跳；内容放不下就在里面滚）
// [POS]: FlodeaApp/Setup 的设置版面（1.9.1 定稿：顶上分页；两栏和左边分类两个候选已删）；SettingsWindow 在页头和回执之间摆它
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import SwiftUI

/// 分页的一页。
struct SettingsPage: Identifiable {
    let id: String
    let title: String
    let groups: [SettingsGroup]

    /// 卡片（玻璃底那一块）多宽。
    static let cardWidth: CGFloat = 468

    /// 有哪几页。updates = 这一份会不会自动更新（开发版没有「更新」一组）；空了的页不留。
    /// 几页差不多高：窗口一直是最高那一页的高度，矮的页底下空得少。数据目录碰得少，放在通用页的下半。
    static func all(updates: Bool) -> [SettingsPage] {
        [
            SettingsPage(id: "general", title: t("通用", "General"), groups: [.general, .data]),
            SettingsPage(id: "shortcuts", title: t("快捷键", "Shortcuts"), groups: [.shortcuts]),
            SettingsPage(id: "agents", title: t("AI 会话", "AI Sessions"), groups: [.agents]),
            SettingsPage(id: "about", title: t("关于", "About"), groups: [.updates, .about]),
        ]
        .map { SettingsPage(id: $0.id, title: $0.title, groups: $0.groups.filter { updates || $0 != .updates }) }
        .filter { !$0.groups.isEmpty }
    }
}

/// 页头和回执之间的那一块：分页那一排 + 选中的那一页。
struct SettingsBody: View {
    @ObservedObject var setup: Setup
    let pages: [SettingsPage]
    @Binding var page: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            TabStrip(pages: pages, page: $page)
            ScrollView(.vertical) {                     // 放不下就在里面滚；放得下时和内容一样高，不留空白、不出滚动条
                ZStack(alignment: .topLeading) {
                    ForEach(pages) { part in
                        let on = part.id == page
                        VStack(alignment: .leading, spacing: 16) {
                            // 一页只有一组时不写组名：页名已经说了
                            ForEach(part.groups) { SettingsCard(setup: setup, group: $0, title: part.groups.count > 1 ? $0.title : nil) }
                        }
                        .opacity(on ? 1 : 0)
                        .allowsHitTesting(on)
                        .accessibilityHidden(!on)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(.bottom, 2)                    // 卡片的描边别贴着滚动区的下沿被切掉
                .dragsWindow()                          // 卡片之间、四周的留白也能抓着挪
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

/// 顶上一排分页：一条淡底的槽，选中的那一格浮起来一点（和浮窗卡片里的分段同一种）。
private struct TabStrip: View {
    let pages: [SettingsPage]
    @Binding var page: String

    var body: some View {
        HStack(spacing: 0) {
            ForEach(pages) { part in
                let on = part.id == page
                Button { page = part.id } label: {
                    Text(part.title)
                        .font(.system(size: 12, weight: on ? .medium : .regular))
                        .lineLimit(1).minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity).frame(height: 26)
                        .background {
                            if on { RoundedRectangle(cornerRadius: 7).fill(Ink.raised).shadow(color: .black.opacity(0.14), radius: 1, y: 0.5) }
                        }
                        .foregroundStyle(on ? HierarchicalShapeStyle.primary : .secondary)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(part.title)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Ink.veil, in: RoundedRectangle(cornerRadius: 9))
    }
}
