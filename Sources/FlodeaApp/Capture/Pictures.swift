// [INPUT]: AppKit / SwiftUI · FlodeaCore 的 Markup（label：图 N 的叫法 · pieces：正文拆成文字和图）· t() · Ink
// [OUTPUT]: CaptureBar 的 add / remove / storeFresh / choosePictures（图片按钮的选文件窗口 ·加图插在光标处 · 叉 = 删胶囊 · 记下时临时链接原地换成真链接）· 图片在文字里的样子（1.6.0，候选稿里选定的 B）：Chip（编号胶囊：左边一张极小的缩略图 + 「图 N」，悬停时亮起；输入框和卡片共用一种画法）·
//           PictureAttachment（输入框里的一张图：文字里的一个字符，带着它的链接，画成编号胶囊）· PictureStrip（输入条下面的编号缩略图排，叉 = 拿掉这张图）·
//           FreshLink（刚加、还没存的图在正文里的临时链接）· cardText（卡片里的文字：胶囊嵌在原位）
// [POS]: FlodeaApp/Capture 的图片外观。编辑器（Editor.swift）把正文里的 `![](链接)` 换成 PictureAttachment，存的时候换回去；位置就是它在正文里的位置，不另记
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import AppKit
import FlodeaCore
import SwiftUI
import UniformTypeIdentifiers

// MARK: - 输入条里加图、拿掉图、存图（CaptureBar 的一部分，放在这里免得那个文件过长）

extension CaptureBar {
    /// 加图（粘贴、拖入、按钮选文件都走这里）：插在光标处，一次多张按顺序连着插。不在打字时（选事中）接在正文最后。
    func add(_ pictures: [Picture]) {
        let links = pictures.map { picture -> String in
            let link = FreshLink.make()
            state.pictures[link] = Attachment(origin: .fresh(picture), image: NSImage(data: picture.data))
            return link
        }
        guard !links.isEmpty else { return }
        if let editor = state.editor, !state.picking { editor.insertPictures(links) }
        else { state.words += links.map(Markup.imageLine).joined() }
    }

    /// 缩略图上的叉：和在字里删掉它的胶囊是同一件事（经编辑器删，能撤回）。
    func remove(_ link: String) {
        if let editor = state.editor, !state.picking { editor.removePicture(link) }
        else { state.words = state.words.replacingOccurrences(of: Markup.imageLine(link), with: "") }
        if state.hovered == link { state.hovered = nil }
    }

    /// 工具栏的图片按钮：用系统的选文件窗口挑图。挑完键盘回到输入条。
    func choosePictures() {
        let chooser = NSOpenPanel()
        chooser.allowedContentTypes = [.image]
        chooser.allowsMultipleSelection = true
        chooser.message = t("选要附上的图片", "Choose images to attach")
        choosingFile = true
        NSApp.activate(ignoringOtherApps: true)
        chooser.begin { [weak self] response in
            guard let self else { return }
            self.choosingFile = false
            if response == .OK {
                self.add(chooser.urls.compactMap { url in
                    (try? Data(contentsOf: url)).map { Picture(data: $0, ext: url.pathExtension.isEmpty ? "png" : url.pathExtension) }
                })
            }
            self.panel.makeKeyAndOrderFront(nil)
            if let editor = self.state.editor { self.panel.makeFirstResponder(editor) }     // 键盘回到输入框，光标留在刚插的图后面（不跳到末尾）
        }
    }

    /// 正文里的临时链接换成「_附件」里的真链接，位置不动；存不下的那张连同它的标记一起去掉，不留一个打不开的图。
    func storeFresh(in text: String, for note: Note) -> String {
        var stored: [String: String] = [:]
        for link in Markup.images(in: text) where FreshLink.isFresh(link) && stored[link] == nil {
            if case .fresh(let picture)? = state.pictures[link]?.origin,
               let saved = try? model.store.saveAttachment(picture.data, ext: picture.ext, for: note) { stored[link] = saved }
        }
        let mapped = Markup.mappingImages(in: text) { stored[$0] ?? $0 }
        return Markup.pieces(in: mapped).map { piece in
            switch piece {
            case .text(let part): part
            case .image(let link): FreshLink.isFresh(link) ? "" : Markup.imageLine(link)
            }
        }.joined().trimmingCharacters(in: .whitespacesAndNewlines)
    }

}

/// 刚加进来、还没存的图：正文里先用一个临时链接占住位置，记下时换成「_附件」里的真链接。只在内存里，不会写进磁盘。
enum FreshLink {
    static let prefix = "flodea-new:"
    static func make() -> String { prefix + UUID().uuidString }
    static func isFresh(_ link: String) -> Bool { link.hasPrefix(prefix) }
}

/// 编号胶囊：淡底的胶囊，左边一张圆形的极小缩略图，右边「图 N」。lit = 鼠标停在它或它对应的缩略图上。
enum Chip {
    static func height(font: CGFloat) -> CGFloat { font + 3 }

    private static func label(_ number: Int, font: CGFloat) -> NSAttributedString {
        NSAttributedString(string: t("图 \(number)", "Image \(number)"), attributes: [
            .font: NSFont.systemFont(ofSize: font - 2.5, weight: .medium), .foregroundColor: NSColor.secondaryLabelColor])
    }

    static func size(number: Int, font: CGFloat) -> NSSize {
        let h = height(font: font)
        return NSSize(width: 2 + (h - 4) + 4 + ceil(label(number, font: font).size().width) + 7, height: h)
    }

    /// 文字的基线往下挪多少，胶囊才和字的中线对齐、又不把这一行撑高。
    static func baseline(font: CGFloat) -> CGFloat {
        let f = NSFont.systemFont(ofSize: font)
        return ((f.capHeight - height(font: font)) / 2).rounded()
    }

    static func draw(in rect: NSRect, number: Int, thumb: NSImage?, lit: Bool, font: CGFloat) {
        let h = rect.height, inner = h - 4
        let capsule = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: h / 2, yRadius: h / 2)
        NSColor.labelColor.withAlphaComponent(lit ? 0.16 : 0.07).setFill(); capsule.fill()
        if lit { NSColor.labelColor.withAlphaComponent(0.4).setStroke(); capsule.lineWidth = 1; capsule.stroke() }
        let dot = NSRect(x: rect.minX + 2, y: rect.minY + 2, width: inner, height: inner)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(ovalIn: dot).addClip()
        if let thumb, thumb.size.width > 0, thumb.size.height > 0 {        // 铺满、居中裁
            let s = max(dot.width / thumb.size.width, dot.height / thumb.size.height)
            let w = thumb.size.width * s, hh = thumb.size.height * s
            thumb.draw(in: NSRect(x: dot.midX - w / 2, y: dot.midY - hh / 2, width: w, height: hh))
        } else {
            NSColor.labelColor.withAlphaComponent(0.12).setFill(); dot.fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        let text = label(number, font: font)
        text.draw(at: NSPoint(x: dot.maxX + 4, y: rect.minY + (h - text.size().height) / 2))
    }

    /// 画成一张图（卡片里的 SwiftUI 文字用）。跟着深浅色重画。
    static func image(number: Int, thumb: NSImage?, lit: Bool, font: CGFloat) -> NSImage {
        NSImage(size: size(number: number, font: font), flipped: false) { rect in
            draw(in: rect, number: number, thumb: thumb, lit: lit, font: font); return true
        }
    }
}

/// 输入框里的一张图：文字里的一个字符（U+FFFC），带着它在正文里的链接。光标停不进它里面，退格一次就整个删掉。
final class PictureAttachment: NSTextAttachment {
    let link: String
    let chip: ChipCell

    init(link: String, thumb: NSImage?) {
        self.link = link
        chip = ChipCell(thumb: thumb)
        super.init(data: nil, ofType: nil)
        attachmentCell = chip
    }

    required init?(coder: NSCoder) { fatalError("不从归档里读") }
}

/// 编号胶囊在输入框里的画法。编号和亮不亮由编辑器按位置和悬停随时改，改完重画这一个字符就行，不动文字。
final class ChipCell: NSTextAttachmentCell {
    static let font = Styler.font.pointSize
    var number = 1
    var lit = false
    var thumb: NSImage?

    init(thumb: NSImage?) {
        self.thumb = thumb
        super.init(imageCell: nil)
    }

    required init(coder: NSCoder) { fatalError("不从归档里读") }

    override func cellSize() -> NSSize { Chip.size(number: number, font: Self.font) }
    override func cellBaselineOffset() -> NSPoint { NSPoint(x: 0, y: Chip.baseline(font: Self.font)) }
    override func wantsToTrackMouse() -> Bool { false }          // 点在胶囊上就是把光标放到它旁边，不拖出文件
    override func draw(withFrame cellFrame: NSRect, in controlView: NSView?) {
        // 先画成一张图再贴上去：文字视图的坐标是翻转的，respectFlipped 让它正着摆
        Chip.image(number: number, thumb: thumb, lit: lit, font: Self.font)
            .draw(in: cellFrame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}

/// 输入条下面的编号缩略图排：编号和字里的胶囊一致；鼠标停在哪张，它和对应的胶囊一起亮；放不下就横着滚，停到哪张滚到哪张。
struct PictureStrip: View {
    let links: [String]
    let image: (String) -> NSImage?
    @Binding var hovered: String?
    let remove: (String) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(links.enumerated()), id: \.element) { index, link in
                        Thumb(image: image(link), number: index + 1, lit: hovered == link, dim: hovered != nil && hovered != link && links.contains(hovered!), size: 60)
                            .onHover { inside in
                                if inside { hovered = link } else if hovered == link { hovered = nil }
                            }
                            .overlay(alignment: .topTrailing) {
                                Button { remove(link) } label: {
                                    Image(systemName: "xmark.circle.fill").font(.system(size: 14))
                                        .symbolRenderingMode(.palette).foregroundStyle(.white, .black.opacity(0.55))
                                }
                                .buttonStyle(.plain)
                                .padding(2)
                                .help(t("拿掉这张图（和删掉字里的「图 \(index + 1)」一样，能撤回）", "Remove this image (same as deleting Image \(index + 1) in the text; you can undo)"))
                                .accessibilityLabel(t("拿掉图 \(index + 1)", "Remove image \(index + 1)"))
                            }
                            .id(link)
                    }
                }
                .padding(2)                                     // 亮起来的描边不被切掉
            }
            .onChange(of: hovered) { _, now in
                if let now, links.contains(now) { withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(now) } }
            }
        }
    }
}

/// 一张编号缩略图：左下角是编号；亮起来时描一圈墨色，同排别的几张淡下去，一眼看出是哪张。输入条和卡片共用。
struct Thumb: View {
    let image: NSImage?
    let number: Int
    let lit: Bool
    var dim = false
    let size: CGFloat

    var body: some View {
        SwiftUI.Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: "photo").foregroundStyle(.tertiary).frame(maxWidth: .infinity, maxHeight: .infinity).background(.quaternary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(Color.primary.opacity(lit ? 0.85 : 0), lineWidth: 2.5) }
        .opacity(dim ? 0.45 : 1)
        .animation(.easeOut(duration: 0.12), value: lit)
        .animation(.easeOut(duration: 0.12), value: dim)
        .overlay(alignment: .bottomLeading) {
            Text("\(number)").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 16, height: 16).background(.black.opacity(0.55), in: Circle()).padding(4)
        }
    }
}

/// 卡片里的文字：图片在原位画成编号胶囊（lit = 鼠标停在第几张缩略图上），其余照「我的话」的样子渲染。
func cardText(_ words: String, font: CGFloat, thumb: (String) -> NSImage?, lit: Int?) -> Text {
    var text = Text("")
    var number = 0
    for piece in Markup.pieces(in: words) {
        switch piece {
        case .text(let part):
            text = text + Text(markdown: part, decorated: true)
        case .image(let link):
            number += 1
            let chip = Chip.image(number: number, thumb: thumb(link), lit: lit == number, font: font)
            text = text + Text(Image(nsImage: chip)).baselineOffset(Chip.baseline(font: font))
        }
    }
    return text
}
