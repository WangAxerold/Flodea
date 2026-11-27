#!/bin/bash
# [INPUT]: swift build 的产物目录（FlodeaApp · flodea · Sparkle.framework）· version.yaml（版本号 + 构建号）· skill/（随包带的 Claude Code skill，zh-Hans/ 和 en/ 各一份，设置里按界面语言装）
#          · Resources/AppIcon.icon 与 AppIconDev.icon（应用图标源文件）· Xcode 的 actool（只装命令行工具没有它）
#          · LICENSE 与 THIRD_PARTY_NOTICES.md（Flodea 自己的许可和 Sparkle 的许可声明，原样拷进包里）
# [OUTPUT]: assemble <产物目录> <应用包路径> [release|dev|preview|trial]：把两个可执行文件、Sparkle.framework、skill、许可文件、应用图标和 Info.plist 摆成一个没签名的应用包
#           release = Flodea（com.axe.flodea，纸底图标）· dev = Flodea Dev（com.axe.flodea.dev，深松绿底图标）· preview = 截图用的预览壳（用开发版的图标）
#           · trial = 更新演练用的一次性副本 Flodea Update Trial（com.axe.flodea.updatetrial，只由 scripts/updates/trial.sh 摆，更新源由它写进去）
#           四份的进程名各不相同（Flodea · FlodeaDev · FlodeaPreview · FlodeaUpdateTrial），pkill -x 只停得到自己那一份
#           会更新的两份（release · trial）的 Info.plist 带 Sparkle 的公钥和开关；只有 release 带写死的更新源 FEED_URL（不读任何环境变量）
#           sign_app <应用包> <签名身份> [发布]：从里到外签名（Sparkle 的 Autoupdate → Updater.app → 框架 → 命令行 → 应用包），三个脚本共用
#           FEED_URL · UPDATE_KEY：更新清单的地址、验更新签名的公钥（私钥只在发布者的登录钥匙串里，release.sh 核对两边对得上）
#           MIN_MACOS：最低系统版本，Info.plist 的 LSMinimumSystemVersion 和编图标的部署目标都读它；要和 Package.swift 的 platforms 一致（改法见 CONTRIBUTING.md）
# [POS]: 应用包长什么样只在这里定义；build.sh（开发版）、release.sh（正式版）、preview.sh（预览）都 source 它，不各写一份。
#        程序里「我是哪一份」只看应用标识（FlodeaCore 的 Flavor），这里只负责把标识写进 Info.plist
# [PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md

FEED_URL="https://wangaxerold.github.io/Flodea/appcast.xml"
UPDATE_KEY="VdybZeV2/fOL/VCVMZYgxVUIL6T4wPthhhj6sV+iopc="
MIN_MACOS="26.0"

assemble() {
  local bin="$1" stage="$2" flavor="${3:-release}" root version build id name exe icon updates=""
  root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
  version="$(awk '/^version:/ {print $2}' "$root/version.yaml")"
  build="$(awk '/^build:/ {print $2}' "$root/version.yaml")"
  case "$flavor" in
    release) id=com.axe.flodea;             name="Flodea";              exe=Flodea;            icon=AppIcon ;;
    dev)     id=com.axe.flodea.dev;         name="Flodea Dev";          exe=FlodeaDev;         icon=AppIconDev ;;
    preview) id=com.axe.flodea.previewapp;  name="Flodea Preview";      exe=FlodeaPreview;     icon=AppIconDev ;;
    trial)   id=com.axe.flodea.updatetrial; name="Flodea Update Trial"; exe=FlodeaUpdateTrial; icon=AppIconDev ;;
    *) echo "assemble：不认识的版本 $flavor"; return 1 ;;
  esac
  # 会更新的那几份带 Sparkle 的设置。更新源只有正式版写死在这里；试用副本的由 trial.sh 写成本机地址。程序里会不会更新只问 Config.flavor
  case "$flavor" in release|trial)
    updates="  <key>SUPublicEDKey</key><string>$UPDATE_KEY</string>
  <key>SUEnableAutomaticChecks</key><true/>
  <key>SUEnableSystemProfiling</key><false/>
  <key>SUVerifyUpdateBeforeExtraction</key><true/>"
  esac
  [ "$flavor" = release ] && updates="  <key>SUFeedURL</key><string>$FEED_URL</string>
$updates"
  rm -rf "$stage"
  mkdir -p "$stage/Contents/MacOS" "$stage/Contents/Resources" "$stage/Contents/Frameworks"
  cp "$bin/FlodeaApp" "$stage/Contents/MacOS/$exe"
  cp "$bin/flodea" "$stage/Contents/Resources/flodea-cli"
  # Sparkle：原样拷（保留符号链接），去掉只有沙盒程序才用的 XPC 服务。开发版和预览也带着（程序链接了它），但从不启动它
  ditto "$bin/Sparkle.framework" "$stage/Contents/Frameworks/Sparkle.framework"
  rm -rf "$stage/Contents/Frameworks/Sparkle.framework/Versions/B/XPCServices" "$stage/Contents/Frameworks/Sparkle.framework/XPCServices"
  cp -R "$root/skill" "$stage/Contents/Resources/skill"       # 给 Claude Code 的 skill，设置里一键装进 ~/.claude/skills/
  cp "$root/LICENSE" "$root/THIRD_PARTY_NOTICES.md" "$stage/Contents/Resources/"   # MIT 要求随副本带上许可声明：Flodea 自己的和 Sparkle 的
  compile_icon "$root/Resources/$icon.icon" "$stage/Contents/Resources" "$icon" || return 1
  cat > "$stage/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>$name</string>
  <key>CFBundleDisplayName</key><string>$name</string>
  <key>CFBundleIdentifier</key><string>$id</string>
  <key>CFBundleExecutable</key><string>$exe</string>
  <key>CFBundleIconName</key><string>$icon</string>
  <key>CFBundleIconFile</key><string>$icon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$build</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleAllowMixedLocalizations</key><true/>
  <key>LSMinimumSystemVersion</key><string>$MIN_MACOS</string>
  <key>LSUIElement</key><true/>
$updates
</dict></plist>
EOF
}

# 从里到外签名：Sparkle 的辅助程序先签，再签框架、命令行，最后签应用包。不用 --deep（会把同一套参数盖到每一层）。
# 第三个参数给 release 时开加固运行时（公证的前提）；有 Developer ID 时再打时间戳（要联网）。
sign_app() {
  local app="$1" identity="$2" mode="${3:-}" fw opts=(--force --sign "$2")
  fw="$app/Contents/Frameworks/Sparkle.framework"
  [ "$mode" = release ] && opts+=(--options runtime)
  [ "$mode" = release ] && [ -n "${TIMESTAMP:-}" ] && opts+=(--timestamp)
  codesign "${opts[@]}" "$fw/Versions/B/Autoupdate"
  codesign "${opts[@]}" "$fw/Versions/B/Updater.app"
  codesign "${opts[@]}" "$fw"
  codesign "${opts[@]}" "$app/Contents/Resources/flodea-cli"
  codesign "${opts[@]}" "$app"
  codesign --verify --strict --deep "$app"
}

# 把 Icon Composer 文件编译进应用包：Assets.car 是 macOS 26 起系统读的（分层 · 深色 / 透明 / 着色），Info.plist 的
# CFBundleIconName 指向它；<名字>.icns 是 actool 顺带出的位图，只给读 CFBundleIconFile 的旧工具。
# 编不出来就让整个打包失败：缺图标不报错，只会在访达里静默变成空白，必须在这里拦住。
compile_icon() {
  local src="$1" res="$2" name="$3" partial
  partial="$(mktemp -t flodea-icon)"
  xcrun actool "$src" --compile "$res" --platform macosx --minimum-deployment-target "$MIN_MACOS" \
    --app-icon "$name" --output-partial-info-plist "$partial" --errors --warnings >/dev/null
  rm -f "$partial"
  [ -s "$res/Assets.car" ] && [ -s "$res/${name}.icns" ] \
    || { echo "assemble：应用图标没编出来（${src}）。要装完整的 Xcode，并且 xcode-select -p 指向它"; return 1; }
}

# 某个进程名在屏幕上有没有开着的窗口（菜单栏图标不算：只数宽高都超过 40 点的）。有就打印宽度并返回 0。
# 装新版本前用它确认用户没在用：输入条、浮窗、设置窗口开着时不替换应用包。
open_windows() {
  swift - "$1" <<'SWIFT'
import CoreGraphics
import Foundation
let name = CommandLine.arguments[1]
let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
let widths = list.compactMap { w -> Int? in
    guard let pid = w[kCGWindowOwnerPID as String] as? Int32,
          let path = proc(pid), (path as NSString).lastPathComponent == name,
          let b = w[kCGWindowBounds as String] as? [String: Any],
          let width = b["Width"] as? Int, let height = b["Height"] as? Int, width > 40, height > 40 else { return nil }
    return width
}
func proc(_ pid: Int32) -> String? {
    var buffer = [CChar](repeating: 0, count: 4096)
    return proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 ? String(cString: buffer) : nil
}
if widths.isEmpty { exit(1) }
print(widths)
SWIFT
}
