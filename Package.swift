// swift-tools-version: 6.0
// [INPUT]: Sparkle 2.10.1（自动更新，钉死确切版本；只有正式版会用到它，见 Sources/FlodeaApp/Setup/Updater.swift）；其余只用系统框架
// [OUTPUT]: FlodeaCore 库 · FlodeaApp 菜单栏程序 · flodea 命令行 · 两组单测
// [POS]: 包清单；三个目标共用 FlodeaCore，读写格式只此一份
// [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
import PackageDescription

let package = Package(
    name: "Flodea",
    platforms: [.macOS("26.0")],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1"),
    ],
    targets: [
        .target(name: "FlodeaCore"),
        .executableTarget(
            name: "FlodeaApp",
            dependencies: ["FlodeaCore", .product(name: "Sparkle", package: "Sparkle")],
            // Sparkle.framework 放在应用包的 Contents/Frameworks/ 里（bundle.sh 摆进去）
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]),
        .executableTarget(name: "flodea", dependencies: ["FlodeaCore"]),
        .testTarget(name: "FlodeaCoreTests", dependencies: ["FlodeaCore"]),
        .testTarget(name: "FlodeaAppTests", dependencies: ["FlodeaApp"]),
    ],
    swiftLanguageModes: [.v5]
)
