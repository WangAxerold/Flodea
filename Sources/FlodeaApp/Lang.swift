// [INPUT]: FlodeaCore.Language（取值顺序与本进程的当前语言）· Observation
// [OUTPUT]: Lang（界面正在说哪种话，可观察：换了语言，所有读过它的界面自己重画，不用重开）· t(中文, 英文)（界面上每一句都经它挑）
//           · count(n, 中文量词, 英文单数, 英文复数)（「3 条」「3 notes」）
// [POS]: FlodeaApp 的语言入口。译文写在用到它的地方，不另建字表；SwiftUI 的界面在 body 里调 t() 就自动跟着换，
//        AppKit 的菜单每次打开时现建，也跟着换
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import FlodeaCore
import Observation

@Observable final class Lang {
    static let shared = Lang()

    /// 界面正在说的话。改它 = 整个界面换语言，FlodeaCore 新建目录时的叫法也跟着换。
    var language = Language.current { didSet { Language.current = language } }

    /// 按偏好里记的选择重新定一次（启动时、设置里换了之后）。
    func apply(choice: String?) { language = Language.resolve(choice: choice) }
}

/// 界面上的一句话，两种语言写在一起。在 SwiftUI 的 body 里调用时会被记下依赖，换语言时自己重画。
func t(_ zh: String, _ en: String) -> String { Lang.shared.language.text(zh, en) }

/// 数量：中文「3 条」，英文分单复数「1 note」「3 notes」。
func count(_ n: Int, _ zhUnit: String, _ one: String, _ many: String) -> String {
    t("\(n) \(zhUnit)", "\(n) \(n == 1 ? one : many)")
}
