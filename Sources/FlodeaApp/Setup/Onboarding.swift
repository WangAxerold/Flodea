// [INPUT]: Setup（数据目录、辅助功能、打开输入条）· Keymap · Model 的条目（看第一条记下没有）· t() · GlassWindow / InkButtonStyle / Keycap / Receipt / AppIcon / Ink
// [OUTPUT]: FirstRun（引导要不要摆出来：只出现一次，老用户不打扰）· OnboardingWindow：首次打开的三步引导（这是什么〔名字旁边放应用图标〕+ 数据放哪 → 授权辅助功能 → 按一次快捷键记下第一条）
//           打开时整个摆进鼠标所在屏幕的可见范围（屏幕很矮时中间那一步在窗口里滚）；整张卡片除了按钮都能抓着挪
// [POS]: FlodeaApp/Setup 的引导界面；main 在新用户第一次启动时摆出来，设置里「再看一遍引导」也能打开。随时可跳过
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import Combine
import FlodeaCore
import SwiftUI

/// 引导只出现一次。看过（走完或跳过）记在偏好里；1.0.0 起就在用的人（偏好里有开机启动的记号）算看过，升级后不弹。
struct FirstRun {
    let defaults: UserDefaults
    static let seen = "onboarded"
    static let usedBefore = "loginItemSet"          // 1.0.0 第一次运行时写下的

    /// 启动时调一次：要不要摆出引导。老用户顺手记成看过。
    func shouldShow() -> Bool {
        if defaults.bool(forKey: Self.seen) { return false }
        if defaults.object(forKey: Self.usedBefore) != nil { finish(); return false }
        return true
    }

    func finish() { defaults.set(true, forKey: Self.seen) }
}

/// 三步走到哪了、第一条记下没有。
final class OnboardingFlow: ObservableObject {
    static let steps = 3
    @Published var step = 0 { didSet { if step == 2 { onLastStep() } } }
    @Published var recorded = false
    var onLastStep: () -> Void = {}
}

final class OnboardingWindow {
    private let window = GlassWindow(size: NSSize(width: 520, height: 420))
    private var host: FirstClickView<OnboardingView>?
    private let setup: Setup
    private let flow = OnboardingFlow()
    private let firstRun: FirstRun
    private var watching: AnyCancellable?
    private var timer: Timer?

    /// notes = 现在有几条，第三步拿它判断第一条记下没有。
    init(setup: Setup, firstRun: FirstRun, notes: @escaping () -> AnyPublisher<Int, Never>) {
        self.setup = setup
        self.firstRun = firstRun
        let close: () -> Void = { [weak self] in self?.finish() }
        let host = FirstClickView(rootView: OnboardingView(setup: setup, flow: flow, room: CGSize(width: 10_000, height: 10_000), close: close))
        self.host = host
        window.contentView = host
        window.fit = { [host, setup, flow] size in host.rootView = OnboardingView(setup: setup, flow: flow, room: size, close: close) }
        window.onKey = { [weak self] event in
            guard event.keyCode == Key.escape else { return false }
            self?.finish()
            return true
        }
        flow.onLastStep = { [weak self] in
            guard let self, self.watching == nil else { return }
            var baseline: Int?
            self.watching = notes().sink { [weak self] count in
                guard let start = baseline else { baseline = count; return }
                if count > start { self?.flow.recorded = true }
            }
        }
    }

    var isVisible: Bool { window.isVisible }

    /// step / recorded / visible 只给预览用：直接摆成某一步的样子、摆进一块给定的屏幕。
    func show(step: Int = 0, recorded: Bool = false, preview: Bool = false, in visible: NSRect? = nil) {
        setup.refresh()
        flow.step = step
        flow.recorded = recorded
        window.present(preview: preview, in: visible)
        guard !preview else { return }
        timer?.invalidate()                             // 授权是在系统设置里点的，回来要能看到变化
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.setup.checkTrust() }
    }

    /// 只按这块屏幕收住大小、摆好位置，不摆到屏幕上（单测）。
    func place(in visible: NSRect) { window.place(in: visible) }
    var frame: NSRect { window.frame }
    var content: NSView? { host }

    /// 走完、跳过、关掉都算看过，以后不再自己出现。
    private func finish() {
        firstRun.finish()
        timer?.invalidate()
        watching = nil
        window.close()
    }
}

private struct OnboardingView: View {
    @ObservedObject var setup: Setup
    @ObservedObject var flow: OnboardingFlow
    @ObservedObject private var keymap: Keymap
    let room: CGSize                                // 这块屏幕最多给多大：比它高就让中间那一步在里面滚
    let close: () -> Void

    init(setup: Setup, flow: OnboardingFlow, room: CGSize, close: @escaping () -> Void) {
        self.setup = setup
        self.flow = flow
        keymap = setup.keymap
        self.room = room
        self.close = close
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                dots
                Spacer()
                IconButton(symbol: "xmark", name: t("跳过引导", "Skip guide"),
                           help: t("跳过引导（Esc），以后可以在设置里再看", "Skip the guide (Esc). You can see it again in Settings."), action: close)
            }
            ScrollView(.vertical) {                     // 平时放得下、不出滚动条；屏幕很矮时这一步在里面滚，上下两行不动
                Group {
                    switch flow.step {
                    case 0: welcome
                    case 1: access
                    default: first
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 236, alignment: .topLeading)
                .dragsWindow()
            }
            .scrollBounceBehavior(.basedOnSize)
            .padding(.top, 14)
            footer
        }
        .padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 20)
        .frame(width: 440)
        .overlay(alignment: .bottom) {
            if let receipt = setup.receipt { Receipt(message: receipt.message, failed: receipt.failed).padding(.bottom, 64) }
        }
        .glass(radius: 22)
        .dragsWindow(RoundedRectangle(cornerRadius: 22))  // 整张卡片除了按钮都能抓着挪（窗口没有标题栏）
        .outerShadow(radius: 22)
        .padding(26)
        .frame(maxHeight: room.height)                  // 不比屏幕的可见范围高
        .fixedSize()
        .animation(.easeOut(duration: 0.15), value: flow.step)
        .animation(.easeOut(duration: 0.15), value: flow.recorded)
    }

    /// 走到第几步：当前那一点长一些、深一档。
    private var dots: some View {
        HStack(spacing: 5) {
            ForEach(0..<OnboardingFlow.steps, id: \.self) { index in
                Capsule().fill(index == flow.step ? Color.primary.opacity(0.6) : Ink.lift)
                    .frame(width: index == flow.step ? 16 : 6, height: 6)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(t("第 \(flow.step + 1) 步，共 \(OnboardingFlow.steps) 步", "Step \(flow.step + 1) of \(OnboardingFlow.steps)"))
    }

    // MARK: - 三步

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {                       // 第一次见面：名字旁边是它在访达和启动台里的样子
                AppIcon(size: 40).padding(.leading, -4)  // 图标自带一圈边，往左收一点和下面的字对齐
                title(Config.flavor.name)
            }
            para(t("在任何 App 里按 \(keymap.label(.capture))，把自己的想法、或者选中的一段话记下来，归到某件事里。要用的时候复制给 AI，或者让 AI 会话自己来读。",
                   "Press \(keymap.label(.capture)) in any app to write down an idea or save the text you've selected, filed under a topic. When you need it, copy it to an AI, or let an AI session read it directly."))
            para(t("每一条都是一个本地的 Markdown 文件，放在这个文件夹里：", "Each note is a Markdown file on your Mac, kept in this folder:"))
            HStack(spacing: 10) {
                Image(systemName: "folder").foregroundStyle(.secondary)
                Text(setup.root.abbreviated).font(.system(size: 12.5)).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 8)
                Button(t("更改…", "Change…"), action: setup.chooseRoot).buttonStyle(InkButtonStyle())
                    .disabled(setup.origin == .environment)
            }
            .padding(.leading, 12).padding(.trailing, 6).padding(.vertical, 6)
            .background(Ink.card, in: RoundedRectangle(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Ink.hairline) }
            note(t("以后也能在设置里改。", "You can change this later in Settings."))
        }
    }

    private var access: some View {
        VStack(alignment: .leading, spacing: 12) {
            title(t("允许抓取选中的文字", "Let Flodea grab selected text"))
            para(t("按 \(keymap.label(.capture)) 时，Flodea 会替你按一次复制，把选中的那段话抓进来，并记下它来自哪个 App、哪个窗口。这要用到 macOS 的「辅助功能」权限。",
                   "When you press \(keymap.label(.capture)), Flodea copies the text you've selected and notes which app and window it came from. This needs Accessibility access in macOS."))
            para(t("不授权也能用：照样能记自己打的字，只是抓不到选中的内容。",
                   "Flodea works without it. You can still write notes; it just can't grab selected text."))
            HStack(spacing: 10) {
                Image(systemName: setup.isTrusted ? "checkmark.circle.fill" : "circle.dashed")
                    .foregroundStyle(setup.isTrusted ? AnyShapeStyle(Color.green) : AnyShapeStyle(.secondary))
                Text(setup.isTrusted ? t("已授权", "Allowed") : t("还没授权", "Not allowed yet")).font(.system(size: 12.5))
                Spacer()
                if !setup.isTrusted {
                    Button(t("打开系统设置", "Open System Settings"), action: setup.askAccessibility).buttonStyle(InkButtonStyle())
                }
            }
            .padding(.leading, 12).padding(.trailing, 6).frame(minHeight: 38)
            .background(Ink.card, in: RoundedRectangle(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Ink.hairline) }
            if !setup.isTrusted {
                note(t("在列表里打开 Flodea 的开关，回到这里会自动变成「已授权」。",
                       "Turn on Flodea in the list. When you come back, this changes to \"Allowed\" by itself."))
            }
        }
    }

    private var first: some View {
        VStack(alignment: .leading, spacing: 12) {
            title(t("记下第一条", "Write your first note"))
            para(t("在任何地方按一下这个组合，打一句话，按 ↩ 记下。", "Press this shortcut anywhere, type something, and press ↩ to save it."))
            HStack {
                Spacer()
                Keycap(label: keymap.label(.capture), size: 22)
                Spacer()
            }
            .padding(.vertical, 6)
            if flow.recorded {
                Label(t("记下了。按 \(keymap.label(.panel)) 叫出浮窗，就能看到它。", "Saved. Press \(keymap.label(.panel)) to open the panel and see it."),
                      systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12.5))
                    .labelStyle(ReceiptLabel())
            } else if keymap.failed[.capture] != nil {
                note(t("\(keymap.label(.capture)) 没注册上，现在按它没有反应。先点下面的按钮记一条，再到设置里换一个组合。",
                       "\(keymap.label(.capture)) isn't working right now. Use the button below for now, then choose a different shortcut in Settings."))
            }
            if !flow.recorded {
                HStack {
                    Spacer()
                    Button(t("或者点这里打开输入条", "Or Open the Capture Bar"), action: setup.openCapture).buttonStyle(InkButtonStyle())
                    Spacer()
                }
            }
        }
    }

    // MARK: - 最下面一行：返回 ｜ 往前走（实心，一处只有它）

    private var footer: some View {
        HStack {
            if flow.step > 0 {
                Button(t("上一步", "Back")) { flow.step -= 1 }.buttonStyle(InkButtonStyle())
            } else {
                Button(t("跳过", "Skip"), action: close).buttonStyle(InkButtonStyle())
            }
            Spacer()
            if flow.step < OnboardingFlow.steps - 1 {
                Button(t("下一步", "Next")) { flow.step += 1 }.buttonStyle(InkButtonStyle(solid: true))
            } else {
                Button(t("完成", "Done"), action: close).buttonStyle(InkButtonStyle(solid: true))
            }
        }
        .padding(.top, 16)
    }

    private func title(_ text: String) -> some View {
        Text(text).font(.system(size: 20, weight: .semibold))
    }

    private func para(_ text: String) -> some View {
        Text(text).font(.system(size: 13)).lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 11.5)).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// 回执样式的一行：绿勾 + 墨色字。
private struct ReceiptLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.icon.foregroundStyle(.green)
            configuration.title
        }
    }
}
