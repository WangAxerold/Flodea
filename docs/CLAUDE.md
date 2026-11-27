# docs/
> L2 | 父级: ../CLAUDE.md

Flodea 的下载页，纯静态、无构建步骤，给 GitHub Pages 从 `docs/` 发布（首页 = 中文，`en/` = 英文）。不加载任何第三方脚本、统计或字体，只用系统字体。版式是「稿纸」：左边一条页边栏放段落编号和小标签，一道细线隔开正文；第一屏用应用图标里那一笔墨线停在松绿光标前。颜色与 `Sources/FlodeaApp/Theme.swift` 的 `Ink` 同源（纸色 · 墨色 · 唯一强调色松绿），控件用墨色，松绿只给链接和光标。

## 成员清单

index.html: 中文页，内容顺序 = 一句话 → 怎么用四步（记 · 归 · 看 · 交给 AI）→ 隐私 → 下载 → 开源与更新记录；和 en/index.html 一一对应，改一版要同步另一版
en/index.html: 英文页，结构同中文页；截图是英文界面 + 英文示例数据。概念叫法和应用一致：事 = topic · 条目 = note · 未分组 = Inbox
site.css: 两页共用的全部样式，深浅色跟系统（`data-theme="light|dark"` 可强制）。**发布开关在文件最末尾**：安装包没发时按钮空心、旁边「即将提供」；发了以后删掉那一段即可，下载按钮本身一直指向 Releases 的 latest
icon.svg: 应用图标的平面版（源：`Resources/AppIcon.icon`），网页图标和页头用；改图标时跟着改
img/zh/ · img/en/: 各七张真实界面截图，深色外观、合成的示例数据，界面语言与目录一致（`FLODEA_LANG=zh|en`），用 `scripts/preview.sh` 对临时数据截。下载页用三张（1.8.0 前后截）：capture 输入条 · thing 选事 · panel 浮窗上半截；README 用三张（1.9.2 截，`PREVIEW_DARK=1`）：panel-filter 浮窗 400×600 开着筛选卡片（`PREVIEW_POPOVER=filter`）· keys 浮窗开着快捷键卡片（`PREVIEW_KEYS=1`，预览按开发版画，全局快捷键带 ⌃，README 的图注写明）· settings 设置窗口的通用页（`PREVIEW_SETTINGS_PAGE=general`，数据目录显示开发版的默认目录）；panel-groups 是 1.8.0 时 README 用的，现在没有页面引用它。改界面后对应的几张一起换
.nojekyll: 让 GitHub Pages 原样发布，不过 Jekyll
appcast.xml: 自动更新的清单（Sparkle 的 RSS 格式），发布后地址 `https://wangaxerold.github.io/Flodea/appcast.xml`（写死在正式版里）。只由 `scripts/release.sh`（经 `scripts/updates/appcast.swift`）写，不手改；现在没有条目。每一条的下载地址指向 GitHub Releases 的 `v<版本>/Flodea-<版本>.dmg`，测试版带 `<sparkle:channel>beta</sparkle:channel>`。发布顺序：先传安装包到 Release，再推这个文件

## 铁律

- 隐私一节说的联网要和程序实际做的一致：只为检查更新联网（每天一次可关），发的是程序名字和版本。
- 只写已经有的功能；宣传文字里不出现别的产品的名字（致谢只在 README）。
- 截图一律用临时数据和中性内容，不用真实数据；构图不要「屏幕右侧一条竖长半透明面板」。

[PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
