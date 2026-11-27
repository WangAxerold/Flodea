// [INPUT]: 一份 appcast（Sparkle 的更新清单，RSS 格式）· 这一版的版本号、构建号、下载地址、安装包的更新签名与字节数 · CHANGELOG.md 里这一版那一节
// [OUTPUT]: check：构建号必须比清单里每一条都大（同一版本重出同一个构建号除外），不然退出码 1 并说明
//           write：把这一版的条目写进清单（同一构建号的旧条目换掉，新条目排最前），可标测试版渠道；更新说明取 CHANGELOG 里这一版那一节（Markdown）
// [POS]: 发版脚本 release.sh 和更新演练 trial.sh 共用的清单读写，只在本机改文件、不上传。渠道名和 FlodeaCore 的 Config.betaChannel 一致（beta）
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
//
// 用法：swift appcast.swift check <清单> <版本号> <构建号>
//       swift appcast.swift write <清单> <版本号> <构建号> <下载地址> <字节数> <更新签名> [beta|-] [CHANGELOG.md|-]
import Foundation

let sparkle = "http://www.andymatuschak.org/xml-namespaces/sparkle"
let args = CommandLine.arguments.dropFirst().map { $0 }
func fail(_ message: String) -> Never { FileHandle.standardError.write(Data((message + "\n").utf8)); exit(1) }
guard args.count >= 4 else { fail("用法见文件头") }
let (mode, file, version, build) = (args[0], URL(fileURLWithPath: args[1]), args[2], args[3])

/// 读清单；还没有就从一份空的开始。
func load() -> XMLDocument {
    if let doc = try? XMLDocument(contentsOf: file, options: []) { return doc }
    let empty = """
    <?xml version="1.0" encoding="utf-8"?>
    <rss version="2.0" xmlns:sparkle="\(sparkle)">
      <channel>
        <title>Flodea</title>
        <link>https://wangaxerold.github.io/Flodea/</link>
        <description>Flodea updates</description>
        <language>en</language>
      </channel>
    </rss>
    """
    return try! XMLDocument(xmlString: empty)
}

func text(_ item: XMLElement, _ name: String) -> String? { item.elements(forName: name).first?.stringValue }

let doc = load()
guard let channel = try? doc.nodes(forXPath: "/rss/channel").first as? XMLElement else { fail("\(file.path) 不是 Sparkle 的清单") }
let items = channel.elements(forName: "item")
guard let mine = Int(build) else { fail("构建号要是整数：\(build)") }

// 同一个构建号只能是同一个版本（重出这一版时换掉旧条目）；别的条目的构建号都得比这次小
for item in items {
    guard let theirs = text(item, "sparkle:version"), let number = Int(theirs) else { continue }
    let same = number == mine && text(item, "sparkle:shortVersionString") == version
    if number >= mine && !same {
        fail("构建号 \(build) 不比清单里的 \(theirs)（\(text(item, "sparkle:shortVersionString") ?? "?")）大：改 version.yaml 的 build，只增不减")
    }
}
if mode == "check" { exit(0) }
guard mode == "write", args.count >= 7 else { fail("用法见文件头") }
let (url, length, signature) = (args[4], args[5], args[6])
let beta = args.count > 7 && args[7] == "beta"
let changelog = args.count > 8 && args[8] != "-" ? args[8] : nil

/// CHANGELOG 里「## 1.4.0 …」到下一个「## 」之间那一节。
func notes() -> String? {
    guard let changelog, let all = try? String(contentsOfFile: changelog, encoding: .utf8) else { return nil }
    var lines: [String] = [], inside = false
    for line in all.components(separatedBy: "\n") {
        if line.hasPrefix("## ") { if inside { break }; inside = line.hasPrefix("## \(version) ") || line == "## \(version)"; continue }
        if inside { lines.append(line) }
    }
    let body = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    return body.isEmpty ? nil : body
}

for item in items where text(item, "sparkle:version") == build { item.detach() }

let item = XMLElement(name: "item")
func add(_ name: String, _ value: String) { item.addChild(XMLElement(name: name, stringValue: value)) }
add("title", "Flodea \(version)" + (beta ? " beta" : ""))
add("pubDate", { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"; return f.string(from: Date()) }())
add("sparkle:version", build)
add("sparkle:shortVersionString", version)
add("sparkle:minimumSystemVersion", "26.0.0")
if beta { add("sparkle:channel", "beta") }
add("link", "https://github.com/WangAxerold/Flodea/releases/tag/v\(version)")
if let notes = notes() {
    let description = XMLElement(name: "description")
    description.addAttribute(XMLNode.attribute(withName: "sparkle:format", stringValue: "markdown") as! XMLNode)
    description.addChild(XMLNode.text(withStringValue: notes) as! XMLNode)
    item.addChild(description)
}
let enclosure = XMLElement(name: "enclosure")
for (key, value) in [("url", url), ("length", length), ("type", "application/octet-stream"), ("sparkle:edSignature", signature)] {
    enclosure.addAttribute(XMLNode.attribute(withName: key, stringValue: value) as! XMLNode)
}
item.addChild(enclosure)

// 新条目排在所有条目最前（频道的标题、链接之后）
let first = channel.elements(forName: "item").first.map { $0.index } ?? channel.childCount
channel.insertChild(item, at: first)

let output = XMLDocument(rootElement: nil)
output.version = "1.0"
output.characterEncoding = "utf-8"
output.setRootElement(doc.rootElement()!.copy() as! XMLElement)
let data = output.xmlData(options: [.nodePrettyPrint])
try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
try data.write(to: file, options: .atomic)
print("清单已写 \(file.path)：\(version)（构建号 \(build)\(beta ? "，测试版" : "")）")
