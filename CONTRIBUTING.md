<!--
[INPUT]: CLAUDE.md 的铁律（只摘对外部贡献者有用的几条）· scripts/ 下各脚本的用法 · version.yaml · scripts/bundle.sh 的 MIN_MACOS / FEED_URL / UPDATE_KEY
[OUTPUT]: 外部贡献者的上手说明：环境 · 构建 · 单测 · 端到端实测的风险 · 代码硬规矩 · 提交与 PR 约定 · 改最低系统版本和自己出包时要改哪几处
[POS]: GitHub 社区文件之一；README 的「Development」一节指到这里。内部的开发地图在各级 CLAUDE.md（中文），这里不重复
[PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
-->
# Contributing to Flodea

Thanks for taking the time. Bug reports, fixes and small improvements are all welcome. For anything bigger than a small fix, please open an issue first so we can agree on the approach before you spend time on it.

## What you need

- A Mac running **macOS 26 or later**.
- **Xcode 27** (Flodea is built and tested with Xcode 27.2). Install the full Xcode app, not just the Command Line Tools: packaging compiles the app icon with Xcode's `actool`. Check that `xcode-select -p` points into Xcode.
- Optional: an **Apple Development** signing certificate in your keychain. Xcode creates one when you add your Apple ID under **Xcode → Settings → Accounts**; a free account is enough. Without one, `scripts/build.sh` signs ad hoc; that works, but macOS asks for Accessibility again after every rebuild. `SIGN_IDENTITY=<certificate name>` picks a certificate, `SIGN_IDENTITY=-` forces ad hoc.

Xcode 26 may also work, but nobody has tried it yet. If you do, please say how it went in an issue.

## Build and test

```sh
swift build          # builds the core library, the app and the command line
swift test           # all unit tests (an XCTest run and a Swift Testing run; both must pass)
```

The unit tests are safe to run on the Mac you're using. They work in temporary data folders, use their own preference domains and their own pasteboards, never put a window on screen, and never send a key press or a click.

To run your change as a real app:

```sh
scripts/build.sh --test   # runs the tests, then builds, signs, installs and starts Flodea Dev
```

This installs **Flodea Dev** in `~/Applications`, a separate app from Flodea, with its own data folder, preferences, log, command (`flodea-dev`) and shortcuts (⌃⇧⌘I, ⌃⇧⌘9, ⌃⇧⌘0). It never touches a regular Flodea or its notes, so you can keep using one while working on the other.

To look at the interface without installing anything, use the preview mode. It starts a separate instance with temporary data, takes a screenshot of its window and quits. The preview doesn't register shortcuts, never takes the keyboard and stays in the background:

```sh
swift build
mkdir -p /tmp/flodea-sample
DATA=/tmp/flodea-sample scripts/preview.sh panel.png FLODEA_PREVIEW=panel FLODEA_LANG=en
```

Other values are `bar`, `settings`, `onboarding` and `menu`. `PREVIEW_DARK=1` or `0` forces dark or light mode. The full list of options is in the comment above `PreviewDelegate` in `Sources/FlodeaApp/main.swift`. Never point `DATA` at a folder with real notes; the script refuses if it's the folder Flodea or Flodea Dev is using.

### End-to-end tests: read this before running them

`scripts/e2e.sh` drives the installed Flodea Dev with **real key presses and mouse clicks**. It brings TextEdit and Chrome to the front and takes over your keyboard and mouse for about ten minutes. It has safety checks (it waits until you've been idle, stops as soon as you touch anything or another app comes forward, and restores your clipboard), but don't run it on a Mac you're actively using, and don't run it in CI. Your terminal needs Accessibility permission. A pull request doesn't need an end-to-end run; the maintainer runs it before a release.

## Rules the code follows

These come up in review. The detailed version, in Chinese, is in `CLAUDE.md` at the top of the repository and in each folder.

- **The file format lives in one place.** Reading and writing notes happens only in `Sources/FlodeaCore`. The app and the command line both call it; don't write a second parser.
- **Every piece of information is stored once.** The folder is the topic, `#word` in the text is a tag, `done` / `edited` / `archived` in the header are the states. No index files, no caches on disk.
- **Every string in the interface is bilingual.** Write `t("中文", "English")` (and `count(n, "条", "note", "notes")` for numbers); a string with only one language doesn't compile. If you don't write Chinese, put your English in both places and say so in the pull request.
- **Colors are defined only in `Ink`** (`Sources/FlodeaApp/Theme.swift`). Controls are ink-colored; the accent color is only for clickable text and the cursor.
- **Tests never touch real things.** Use a temporary folder through `FLODEA_DATA`, `scratchDefaults()` for preferences, an injected pasteboard, and `KeyPanel.offstage = true` before showing a window. Tests that check exact wording fix the language.
- **Anything that sends keys or clicks checks the front app first**, and stops if it changed or if the user touched the keyboard or mouse.
- **Keys with only Shift go through the input method.** Don't handle Shift-only keys at the window level while a text field has focus: Chinese and Japanese input methods see a lone Shift and switch to English.
- **The update feed is fixed in the app's `Info.plist`.** Don't add a way to change it from outside (environment variables, preferences, arguments).
- **Files stay under 800 lines.** Split a file before it grows past that.
- If you change something visible, add a screenshot from the preview mode to your pull request, in both languages if the wording changed.

## Commits and pull requests

- Keep each pull request to one change, with tests for the behavior it changes. If you fixed a bug, add a test that fails without your fix.
- `swift build` and `swift test` must pass; CI runs both on every pull request.
- Write commit messages as one line that says what changed for the user, plus a body if the why isn't obvious. English or Chinese are both fine.
- Don't change `version.yaml` or `CHANGELOG.md`. Describe the user-visible change in the pull request; the maintainer writes the changelog entry (English, with a Chinese line under each item) and bumps the version when releasing.
- By contributing, you agree that your contribution is released under the [MIT License](LICENSE).

## Where things are

- `Sources/FlodeaCore`: notes, the file format, the data folder, filtering, interface language. No UI.
- `Sources/FlodeaApp`: the menu bar app (capture bar, panel, settings, welcome guide, updates).
- `Sources/flodea`: the command line.
- `Tests/`: unit tests for the core and the app.
- `scripts/`: building, packaging, preview, end-to-end tests and update rehearsal. `scripts/bundle.sh` is the one place that defines what the app bundle looks like.
- `skill/`: the Claude Code skill, in English and Chinese.
- `docs/`: the download page (not published yet) and the update feed.
- `version.yaml`: the version and build number. Every other place (the app's `Info.plist`, the update feed) reads it; nowhere else is the version written by hand except the changelog headings.

## Changing the minimum macOS version

It's written in a few places that must agree:

1. `Package.swift`: `platforms: [.macOS("26.0")]`.
2. `scripts/bundle.sh`: `MIN_MACOS` (used for `LSMinimumSystemVersion` and for compiling the icon).
3. The requirement lines in `README.md`, `README.zh-CN.md`, `docs/index.html` and `docs/en/index.html`.

`git grep -n 'macOS 26\|26\.0'` finds them all.

## Building your own signed copy for other people

`scripts/release.sh` is the maintainer's release script. It refuses to run unless the update-signing private key in your login keychain matches the public key built into the app, so it won't work on your machine as is. If you want to distribute your own build, give it its own identity first:

- Bundle identifiers: `scripts/bundle.sh` and `Flavor` in `Sources/FlodeaCore/NoteStore.swift` (the app decides which copy it is from its bundle identifier, so both must change together).
- Update feed and key: `FEED_URL` and `UPDATE_KEY` in `scripts/bundle.sh`. Generate your own key pair with Sparkle's `generate_keys` (in `.build/artifacts/sparkle/Sparkle/bin/` after `swift package resolve`).
- Download links: `scripts/release.sh` and `scripts/updates/appcast.swift`.
- Signing: `release.sh` picks the first **Developer ID Application** certificate in your keychain and notarizes with a `notarytool` keychain profile named `flodea` (override with `NOTARY_PROFILE`). Nothing in the scripts names a particular person, team or certificate.
