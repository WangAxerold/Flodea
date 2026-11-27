// [INPUT]: 仓库根目录的 Package.resolved（钉死的 Sparkle 版本）· THIRD_PARTY_NOTICES.md · scripts/bundle.sh
//          · swift test 解析依赖后才有的 .build/artifacts/sparkle/Sparkle/LICENSE（Sparkle 发布包自带的许可原文）
// [OUTPUT]: 许可声明的回归测试 3 项：声明里写的 Sparkle 版本就是钉死的那一版 · 声明里一字不差地带着这一版 Sparkle 的 LICENSE · 打包脚本把 LICENSE 和声明拷进应用包
// [POS]: 管住「升级了 Sparkle、声明没跟着换」和「应用包里漏了许可文件」这两件不报错就会坏的事；只读仓库里的文件，不碰网络和磁盘上别的地方
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import Foundation
import Testing

@Suite struct NoticesTests {
    private let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private func read(_ path: String) throws -> String {
        let url = root.appendingPathComponent(path)
        try #require(FileManager.default.fileExists(atPath: url.path), "找不到 \(path)（swift test 会先解析依赖，.build/artifacts 下才有 Sparkle 的 LICENSE）")
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// Package.resolved 里 Sparkle 钉死的版本号。
    private func pinnedSparkle() throws -> String {
        struct Resolved: Decodable { let pins: [Pin] }
        struct Pin: Decodable { let identity: String; let state: State }
        struct State: Decodable { let version: String? }
        let resolved = try JSONDecoder().decode(Resolved.self, from: Data(try read("Package.resolved").utf8))
        let version = try #require(resolved.pins.first { $0.identity == "sparkle" }?.state.version, "Package.resolved 里没有 Sparkle 的版本")
        return version
    }

    @Test func 声明里的Sparkle版本就是钉死的那一版() throws {
        let notices = try read("THIRD_PARTY_NOTICES.md")
        let version = try pinnedSparkle()
        #expect(notices.contains("## Sparkle \(version)\n"), "THIRD_PARTY_NOTICES.md 的标题要写 Sparkle \(version)（Package.resolved 钉的版本）")
    }

    @Test func 声明里一字不差地带着这一版Sparkle的许可原文() throws {
        let notices = try read("THIRD_PARTY_NOTICES.md")
        let license = try read(".build/artifacts/sparkle/Sparkle/LICENSE")
        #expect(license.count > 1000, "Sparkle 的 LICENSE 读出来太短，路径可能不对")
        #expect(notices.contains(license), "THIRD_PARTY_NOTICES.md 里的 Sparkle 许可和这一版发布包里的 LICENSE 对不上：升级 Sparkle 后要整段换成新的原文")
    }

    @Test func 打包脚本把许可文件拷进应用包() throws {
        let bundle = try read("scripts/bundle.sh")
        let copies = bundle.split(separator: "\n").filter { $0.contains("cp ") && $0.contains("Contents/Resources") }
        #expect(copies.contains { $0.contains("\"$root/LICENSE\"") && $0.contains("\"$root/THIRD_PARTY_NOTICES.md\"") },
                "scripts/bundle.sh 的 assemble 要把 LICENSE 和 THIRD_PARTY_NOTICES.md 拷进 Contents/Resources/")
    }
}
