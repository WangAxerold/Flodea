// [INPUT]: Ink / Flow（Theme）· t() · CaptureState.options 给出的候选与 shown（未分组按界面语言写）
// [OUTPUT]: ThingChips（选事：全部的事排成几行胶囊）· ChipGrid（胶囊之间上下左右怎么走，纯函数）
// [POS]: FlodeaApp/Capture 里「选事」的样子，用胶囊：和「记到」按钮、浮窗的筛选按钮是同一种东西。
//        候选从哪来、选定后做什么在 CaptureBar；这里只管摆和走
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import SwiftUI

typealias ThingOption = (name: String, isNew: Bool)

/// 胶囊之间怎么走。左右按顺序走、到头绕回；上下找相邻那一行里横向最近的一个，没有那一行就不动。
enum ChipGrid {
    static func step(from index: Int, by offset: Int, count: Int) -> Int {
        count == 0 ? 0 : ((index + offset) % count + count) % count
    }

    /// frames 按候选的顺序给出每个胶囊的位置；direction 为 1 是往下一行，-1 是往上一行。
    static func row(from index: Int, by direction: Int, frames: [CGRect]) -> Int {
        guard frames.indices.contains(index) else { return index }
        let here = frames[index]
        let beyond = frames.indices.filter { (frames[$0].midY - here.midY) * CGFloat(direction) > here.height / 2 }
        guard let nearest = beyond.map({ abs(frames[$0].midY - here.midY) }).min() else { return index }
        return beyond.filter { abs(abs(frames[$0].midY - here.midY) - nearest) < 1 }
            .min { abs(frames[$0].midX - here.midX) < abs(frames[$1].midX - here.midX) } ?? index
    }
}

/// 全部的事排成几行胶囊，放不下就换行，一件不落。正在用的底深一档并打勾（不加粗）；键盘停在哪一个，哪一个描一圈细线。
/// 超过五行半才滚（二三十件事以上），键盘走到哪滚到哪。
struct ThingChips: View {
    let options: [ThingOption]
    let current: String
    let highlight: Int
    let shown: (String) -> String                   // 事在界面上怎么写
    let report: ([Int: CGRect]) -> Void             // 每个胶囊摆在哪，上下走的时候要用
    let pick: (Int) -> Void

    @State private var frames: [Int: CGRect] = [:]
    @State private var height: CGFloat = 24
    private static let tallest: CGFloat = 5.5 * 30 - 6

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                Flow(spacing: 6) {
                    ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                        chip(option, lit: index == highlight) { pick(index) }
                            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named("chips")) }) { frames[index] = $0 }
                            .id(index)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(1.5)                       // 描的那圈墨线不被滚动区切掉
                .coordinateSpace(name: "chips")
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { height = $0 }
            }
            .frame(height: min(height, Self.tallest))
            .padding(-1.5)
            .onChange(of: highlight) { _, now in proxy.scrollTo(now) }
            .onChange(of: frames) { _, now in report(now) }
        }
    }

    private func chip(_ option: ThingOption, lit: Bool, action: @escaping () -> Void) -> some View {
        let on = option.name == current && !option.isNew
        let title = option.isNew ? t("新建「\(option.name)」", "New topic \u{201C}\(option.name)\u{201D}") : shown(option.name)
        return Button(action: action) {
            HStack(spacing: 4) {
                if option.isNew { Image(systemName: "plus").font(.system(size: 9, weight: .medium)) }
                if on { Image(systemName: "checkmark").font(.system(size: 8.5, weight: .medium)).foregroundStyle(.secondary) }
                Text(title).lineLimit(1)
            }
            // 轻重和「记到」按钮一样：正在用的只是底深一档、字用正文色，不加粗；键盘停着的描一圈细线
            .font(.system(size: 11.5, weight: on ? .medium : .regular))
            .padding(.horizontal, 10).frame(height: 24)
            .background(on ? Ink.lift : Ink.veil, in: Capsule())
            .overlay { if lit { Capsule().strokeBorder(Color.primary.opacity(0.32), lineWidth: 1) } }
            .foregroundStyle(Color.primary.opacity(on || lit ? 0.82 : 0.5))       // 不用纯黑：比旁边的灰深一档就够了
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(on ? t("正在用", "Current") : "")
    }
}
