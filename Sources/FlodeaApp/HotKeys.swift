// [INPUT]: Carbon 的全局快捷键注册（不需要辅助功能权限）与系统快捷键表（CopySymbolicHotKeys，只读）· UserDefaults（用户改过的组合）· FlodeaCore.Flavor（默认组合按哪一份：正式版 ⇧⌘ · 开发版 ⌃⇧⌘ · 试用副本 ⌃⌥⇧⌘）· t()（不能用的原因按界面语言写）
// [OUTPUT]: HotKeyRefusal（注册不上的原因，只有查得到的三种：本程序自己已用 · 系统设置里开着 · 注册出错，1.7.4）· SystemShortcuts（系统设置里开着的组合）· Shortcut（一个「修饰键 + 按键」组合：怎么显示 · 从按键事件得来 · 能不能用）· HotKeySlot（本程序的三个全局快捷键：记一条 · 记一条并钉住 · 浮窗，和各自的默认组合；开发版多一个 ⌃，和正式版错开） · Keymap.hold / release（临时占用一个组合，贴到前台备好期间的 ⌥↩，1.7.1）
//           Keymap（三个快捷键现在是什么、哪个没注册上及原因；存取、改、恢复默认，界面上所有提到快捷键的地方都读它）· HotKeys（向系统注册与注销）
// [POS]: FlodeaApp 的全局按键入口；按下时系统直接交给本程序，前台 App 收不到这次按键（只收到修饰键的按下松开），每按一次记一行日志。预览只读 Keymap 来显示，从不注册
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import Carbon.HIToolbox
import FlodeaCore

/// 一个全局快捷键组合。key 是按键码，modifiers 是 Carbon 的修饰键位（cmdKey | shiftKey …）。
struct Shortcut: Codable, Equatable, Hashable {
    let key: UInt32
    let modifiers: UInt32

    init(key: Int, modifiers: Int) {
        self.key = UInt32(key)
        self.modifiers = UInt32(modifiers)
    }

    /// 从按键事件得来（设置里录新组合时）。
    init(event: NSEvent) {
        let flags = event.modifierFlags
        let pairs: [(NSEvent.ModifierFlags, Int)] = [(.control, controlKey), (.option, optionKey), (.shift, shiftKey), (.command, cmdKey)]
        self.init(key: Int(event.keyCode), modifiers: pairs.filter { flags.contains($0.0) }.reduce(0) { $0 | $1.1 })
    }

    /// 显示成 ⌃⌥⇧⌘ + 键名，修饰键的先后按系统菜单的习惯。
    var label: String {
        let marks: [(Int, String)] = [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
        return marks.filter { Int(modifiers) & $0.0 != 0 }.map(\.1).joined() + Self.name(of: Int(key))
    }

    private func has(_ flag: Int) -> Bool { Int(modifiers) & flag != 0 }

    /// 为什么不能用；能用返回 nil。others = 另一个快捷键现在的组合，不能撞上。
    func problem(others: [Shortcut]) -> String? {
        if !has(cmdKey) && !has(controlKey) && !has(optionKey) {
            return t("要带 ⌘、⌥ 或 ⌃ 其中一个，不然打字时会被它截走。", "Include ⌘, ⌥ or ⌃, or it will catch keys while you type.")
        }
        if Int(modifiers) == cmdKey {
            return t("只有 ⌘ 的组合会抢走各个 App 自己的快捷键（比如 ⌘C），再加一个 ⇧、⌥ 或 ⌃。",
                     "⌘ alone would override other apps' shortcuts, like ⌘C. Add ⇧, ⌥ or ⌃.")
        }
        if others.contains(self) { return t("\(label) 已经给了另一个快捷键。", "\(label) is already used for another shortcut.") }
        return nil
    }

    /// 键名。字母数字和常用键按美式键盘的刻字写，认不出的写按键码。
    static func name(of key: Int) -> String {
        if let name = names[key] { return name }
        if let index = functionKeys.firstIndex(of: key) { return "F\(index + 1)" }
        return t("键\(key)", "Key \(key)")
    }

    private static let names: [Int: String] = {
        let letters = [kVK_ANSI_A, kVK_ANSI_B, kVK_ANSI_C, kVK_ANSI_D, kVK_ANSI_E, kVK_ANSI_F, kVK_ANSI_G, kVK_ANSI_H, kVK_ANSI_I,
                       kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_M, kVK_ANSI_N, kVK_ANSI_O, kVK_ANSI_P, kVK_ANSI_Q, kVK_ANSI_R,
                       kVK_ANSI_S, kVK_ANSI_T, kVK_ANSI_U, kVK_ANSI_V, kVK_ANSI_W, kVK_ANSI_X, kVK_ANSI_Y, kVK_ANSI_Z]
        let digits = [kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]
        var table: [Int: String] = [
            kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟", kVK_Escape: "⎋",
            kVK_ANSI_Minus: "-", kVK_ANSI_Equal: "=", kVK_ANSI_LeftBracket: "[", kVK_ANSI_RightBracket: "]",
            kVK_ANSI_Semicolon: ";", kVK_ANSI_Quote: "'", kVK_ANSI_Comma: ",", kVK_ANSI_Period: ".",
            kVK_ANSI_Slash: "/", kVK_ANSI_Backslash: "\\", kVK_ANSI_Grave: "`",
        ]
        for (i, code) in letters.enumerated() { table[code] = String(UnicodeScalar(UInt8(65 + i))) }
        for (i, code) in digits.enumerated() { table[code] = String(i) }
        return table
    }()

    private static let functionKeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
                                       kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20]
}

/// 注册不上的原因（1.7.4）。只有查得到的这三种：别的程序占着同一个组合时，系统照样让注册、按下时两边都会响应
/// （RegisterEventHotKey 返回 0，实测），所以这里没有「被别的程序占用」，界面上也不承诺会提示它。
enum HotKeyRefusal: Equatable {
    case ownDuplicate                               // 本程序自己已经注册了同一个组合（eventHotKeyExistsErr）
    case system                                     // 系统设置「键盘快捷键」里开着的同一个组合（注册前只读地查）
    case error(OSStatus)                            // 别的注册失败，照系统返回的码说

    init(status: OSStatus) { self = status == OSStatus(eventHotKeyExistsErr) ? .ownDuplicate : .error(status) }

    /// 设置和菜单里说的话（快捷键的那一句）。
    func sentence(_ label: String) -> String {
        switch self {
        case .ownDuplicate: t("Flodea 自己已经在用 \(label)，换一个组合。", "Flodea already uses \(label). Choose a different shortcut.")
        case .system: t("\(label) 是系统设置里开着的快捷键，换一个组合。", "\(label) is a macOS shortcut that's on in System Settings. Choose a different shortcut.")
        case .error(let status): t("\(label) 没注册上（系统返回 \(status)），换一个组合。", "Couldn't set up \(label) (error \(status)). Choose a different shortcut.")
        }
    }
}

/// 系统设置「键盘快捷键」里开着的组合（截屏、调度中心、Spotlight……）。只读地查，不改系统设置。
/// RegisterEventHotKey 对这些也返回 0（实测 ⇧⌘3 · ⌘Space · ⌃↑ · ⌃←），所以要在注册前自己查。
enum SystemShortcuts {
    private static let mask = cmdKey | shiftKey | optionKey | controlKey

    /// 列表里有没有这个组合且开着。列表的样子照 CopySymbolicHotKeys：按键码、Carbon 修饰键位、开没开。
    static func matches(_ shortcut: Shortcut, in list: [[String: Any]]) -> Bool {
        list.contains { entry in
            (entry[kHISymbolicHotKeyEnabled] as? Bool) == true
                && (entry[kHISymbolicHotKeyCode] as? Int) == Int(shortcut.key)
                && ((entry[kHISymbolicHotKeyModifiers] as? Int) ?? -1) & mask == Int(shortcut.modifiers) & mask
        }
    }

    static func enabled(_ shortcut: Shortcut) -> Bool {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr, let all = list?.takeRetainedValue() as? [[String: Any]] else { return false }
        return matches(shortcut, in: all)
    }
}

/// 本程序的三个全局快捷键。排列顺序就是设置里的顺序：两个打开输入条的挨着。
enum HotKeySlot: String, CaseIterable {
    case capture, pin, panel                        // pin：直接以钉住的状态打开输入条（1.5.0）

    var title: String {
        switch self {
        case .capture: t("记一条", "New note")
        case .pin: t("记一条并钉住", "New pinned note")
        case .panel: t("叫出 / 收起浮窗", "Show or hide the panel")
        }
    }

    /// 默认组合。开发版多按一个 ⌃、更新演练的试用副本再多一个 ⌥，各自错开，同时开着也不抢别人的快捷键。
    func standard(_ flavor: Flavor = Config.flavor) -> Shortcut {
        let base = switch flavor {
        case .release: cmdKey | shiftKey
        case .dev: cmdKey | shiftKey | controlKey
        case .trial: cmdKey | shiftKey | controlKey | optionKey
        }
        let key = switch self {
        case .capture: kVK_ANSI_I
        case .pin: kVK_ANSI_9
        case .panel: kVK_ANSI_0
        }
        return Shortcut(key: key, modifiers: base)
    }

    /// 向系统注册用的编号，定了就不改（pin 是后加的，排第 3）。
    fileprivate var id: UInt32 {
        switch self {
        case .capture: 1
        case .panel: 2
        case .pin: 3
        }
    }
}

/// 三个快捷键现在是什么、哪个没注册上。存在偏好里，没存过就是默认组合。
/// 只有正式运行的那份调 start 去注册；预览和单测只用它来显示和存取。
final class Keymap: ObservableObject {
    @Published private(set) var shortcuts: [HotKeySlot: Shortcut]
    @Published private(set) var failed: [HotKeySlot: HotKeyRefusal] = [:]     // 没注册上的和原因
    private let defaults: UserDefaults
    private let flavor: Flavor                          // 默认组合按正式版还是开发版
    private let system: (Shortcut) -> Bool              // 是不是系统设置里开着的组合（单测注入）
    private var keys: HotKeys?
    private var actions: [HotKeySlot: () -> Void] = [:]
    private var extras: [UInt32: (Shortcut, () -> Void)] = [:]     // 临时占用的快捷键（贴到前台备好期间的 ⌥↩），录键暂停后跟着恢复

    init(defaults: UserDefaults, flavor: Flavor = Config.flavor, system: @escaping (Shortcut) -> Bool = SystemShortcuts.enabled) {
        self.defaults = defaults
        self.flavor = flavor
        self.system = system
        shortcuts = Dictionary(uniqueKeysWithValues: HotKeySlot.allCases.map { slot in
            let saved = defaults.data(forKey: Self.key(slot)).flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) }
            return (slot, saved ?? slot.standard(flavor))
        })
    }

    func standard(_ slot: HotKeySlot) -> Shortcut { slot.standard(flavor) }
    subscript(slot: HotKeySlot) -> Shortcut { shortcuts[slot] ?? standard(slot) }
    func label(_ slot: HotKeySlot) -> String { self[slot].label }
    var isStandard: Bool { HotKeySlot.allCases.allSatisfy { self[$0] == standard($0) } }

    /// 正式运行：把三个快捷键注册上。
    func start(_ actions: [HotKeySlot: () -> Void]) {
        self.actions = actions
        keys = HotKeys()
        resume()
    }

    /// 录新组合时先全部注销，按下去的组合才会送到设置窗口，而不是触发本程序自己。
    func pause() { keys?.removeAll() }

    /// 临时占用一个快捷键（只在需要的那段时间）。返回 nil = 占上了；否则是占不上的原因。
    /// 别的程序占着同一个组合时照样占得上（查不到），按下时两边都会响应。
    func hold(_ id: UInt32, _ shortcut: Shortcut, _ action: @escaping () -> Void) -> HotKeyRefusal? {
        guard let keys else { return .error(OSStatus(eventNotHandledErr)) }    // 没在正式运行（预览、单测）
        if system(shortcut) { return .system }
        if let refusal = keys.register(id, shortcut, action) { return refusal }
        extras[id] = (shortcut, action)
        return nil
    }

    /// 还回去：注销临时占用的那个快捷键，⌥↩ 回到各个应用原来的用途。
    func release(_ id: UInt32) {
        extras[id] = nil
        keys?.unregister(id)
    }

    func resume() {
        guard let keys else { return }
        for (id, extra) in extras where keys.register(id, extra.0, extra.1) != nil { extras[id] = nil }
        var refused: [HotKeySlot: HotKeyRefusal] = [:]
        for slot in HotKeySlot.allCases {
            refused[slot] = keys.register(slot.id, self[slot]) { [weak self] in
                // 排查「搜狗被切成英文」用：这一下主键被系统拦给本程序，前台 App 和它的输入法只收到修饰键的按下松开
                Log.write("快捷键：\(slot.rawValue) \(self?[slot].label ?? "")")
                self?.actions[slot]?()
            }
        }
        failed = refused
    }

    enum Outcome: Equatable {
        case saved
        case rejected(String)                           // 不能用，原因是一句完整的话
    }

    /// 改一个快捷键。先验能不能用、是不是系统设置里开着的，再试注册；注册不上就退回原来的组合，照实说原因。
    /// 别的程序占着同一个组合时查不到，照样存下（按下时两边都会响应）。
    @discardableResult
    func change(_ slot: HotKeySlot, to shortcut: Shortcut) -> Outcome {
        let others = HotKeySlot.allCases.filter { $0 != slot }.map { self[$0] }
        if let problem = shortcut.problem(others: others) { return .rejected(problem) }
        if system(shortcut) { return .rejected(HotKeyRefusal.system.sentence(shortcut.label)) }
        if let keys {
            keys.unregister(slot.id)
            if let refusal = keys.register(slot.id, shortcut, { [weak self] in self?.actions[slot]?() }) {
                failed[slot] = keys.register(slot.id, self[slot], { [weak self] in self?.actions[slot]?() })
                return .rejected(refusal.sentence(shortcut.label))
            }
            failed[slot] = nil
        }
        shortcuts[slot] = shortcut
        if shortcut == standard(slot) {
            defaults.removeObject(forKey: Self.key(slot))
        } else {
            defaults.set(try? JSONEncoder().encode(shortcut), forKey: Self.key(slot))
        }
        return .saved
    }

    /// 全部恢复默认。先全部注销再一起注册，免得 A 的默认正好是 B 现在的组合而互相挡住。
    /// 返回没注册上的那几句。
    func reset() -> [String] {
        keys?.removeAll()
        for slot in HotKeySlot.allCases {
            shortcuts[slot] = standard(slot)
            defaults.removeObject(forKey: Self.key(slot))
        }
        resume()
        return HotKeySlot.allCases.compactMap { slot in failed[slot]?.sentence(label(slot)) }
    }

    private static func key(_ slot: HotKeySlot) -> String { "shortcut." + slot.rawValue }
}

final class HotKeys {
    private var actions: [UInt32: () -> Void] = [:]
    private var refs: [UInt32: EventHotKeyRef] = [:]

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            if let context {
                Unmanaged<HotKeys>.fromOpaque(context).takeUnretainedValue().actions[id.id]?()
            }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    /// 返回 nil = 注册上了；否则是系统报的原因。同一个编号先注销旧的。
    /// 系统只在本程序自己已注册同一组合时报错（eventHotKeyExistsErr）；别的程序占着照样返回成功（1.7.4 实测）。
    func register(_ id: UInt32, _ shortcut: Shortcut, _ action: @escaping () -> Void) -> HotKeyRefusal? {
        unregister(id)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(shortcut.key, shortcut.modifiers, EventHotKeyID(signature: OSType(0x464C_4F44), id: id),      // 'FLOD'
                                         GetApplicationEventTarget(), 0, &ref)
        guard status == noErr, let ref else { return HotKeyRefusal(status: status) }
        refs[id] = ref
        actions[id] = action
        return nil
    }

    func unregister(_ id: UInt32) {
        if let ref = refs.removeValue(forKey: id) { UnregisterEventHotKey(ref) }
        actions[id] = nil
    }

    func removeAll() { refs.keys.forEach(unregister) }
}
