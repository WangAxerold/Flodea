// [INPUT]: AppKit；参数 1 = 停留秒数（默认 6）· 参数 2 = center 时垫在屏幕正中（设置窗口和引导出现的地方），否则垫在右缘
// [OUTPUT]: 在预览窗口会出现的位置（鼠标所在屏幕的右缘：浮窗；正中：设置和引导）垫一块上黑下白的底，到时间自己退出
// [POS]: scripts/preview.sh 的帮手。玻璃底的深浅取决于它后面是什么窗口，垫一块已知的底，截图才能比较
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let mouse = NSEvent.mouseLocation
let bounds = (NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main!).visibleFrame
let centered = CommandLine.arguments.dropFirst(2).first == "center"
let h = centered ? min(900, bounds.height) : min(660, bounds.height - 40)
let frame = centered
    ? NSRect(x: bounds.midX - 330, y: bounds.midY + 40 - h / 2, width: 660, height: h)       // GlassWindow.present 摆在正中偏上 40
    : NSRect(x: bounds.maxX - 380 - 16 - 30, y: bounds.midY - h / 2 - 30, width: 380 + 60, height: h + 60)
let w = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
w.level = .floating
w.ignoresMouseEvents = true
let v = NSView(frame: NSRect(origin: .zero, size: frame.size)); v.wantsLayer = true
let top = CALayer(); top.frame = CGRect(x: 0, y: frame.height / 2, width: frame.width, height: frame.height / 2); top.backgroundColor = NSColor(white: 0.08, alpha: 1).cgColor
let bottom = CALayer(); bottom.frame = CGRect(x: 0, y: 0, width: frame.width, height: frame.height / 2); bottom.backgroundColor = NSColor(white: 0.97, alpha: 1).cgColor
v.layer?.addSublayer(top); v.layer?.addSublayer(bottom)
w.contentView = v
w.orderFrontRegardless()
DispatchQueue.main.asyncAfter(deadline: .now() + (Double(CommandLine.arguments.dropFirst().first ?? "") ?? 6)) { exit(0) }
app.run()
