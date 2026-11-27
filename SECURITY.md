<!--
[INPUT]: 仓库的 Security 页（私下报告漏洞要在仓库设置里打开，公开时做）· README 的隐私一节 · scripts/bundle.sh 的更新签名设置
[OUTPUT]: 安全问题怎么报、报什么、多久回、哪些版本还修
[POS]: GitHub 社区文件之一；不写任何私人邮箱，只走 GitHub 的私下报告入口
[PROTOCOL]: 变更时更新此头部，然后检查 CLAUDE.md
-->
# Security policy

## Reporting a vulnerability

Please don't open a public issue for a security problem.

Report it privately through GitHub instead: on this repository's **Security** tab, choose **Report a vulnerability** (or go straight to https://github.com/WangAxerold/Flodea/security/advisories/new). Only you and the maintainers can see the report and the conversation that follows.

A useful report includes:

- The Flodea version (menu bar icon → **Settings…** → **About**) and your macOS version.
- What an attacker can do, and what they need first (another app running on the Mac, a crafted note file, a network position, and so on).
- Steps to reproduce, or a proof of concept.

Flodea is maintained by one person in their spare time. You can expect a first reply within a week. Once the problem is confirmed, the fix goes into the next release, the advisory is published with it, and you're credited unless you'd rather not be.

## Supported versions

Only the latest release gets security fixes. There are no long-term support branches.

## What's in scope

Flodea is a local app with a small surface. These are the places where a bug would matter most:

- **Accessibility permission.** Flodea uses it to read the selected text and the front window's title when you press the capture shortcut, and to check the focused window while pasting into another app. Anything that makes Flodea read or type more than that is in scope.
- **Keystrokes and the clipboard.** Grabbing sends one ⌘C; Paste into App sends ⌘V once per piece. Flodea saves your clipboard first and puts it back afterwards. Anything that leaks clipboard contents or sends keys somewhere you didn't ask for is in scope.
- **Note files.** Notes are plain Markdown files that other apps and AI sessions can write. A crafted note that makes Flodea or the `flodea` command do something unexpected (read or write outside the data folder, run code) is in scope.
- **Updates.** Only builds signed for distribution check for updates. They fetch one feed from `https://wangaxerold.github.io/Flodea/appcast.xml`, which is fixed inside the signed app, and install an update only if its EdDSA signature matches the public key built into the app, using [Sparkle](https://sparkle-project.org). A way around either check is in scope. Problems in Sparkle itself are best reported to the Sparkle project as well.

Out of scope: attacks that already need administrator rights or full control of your user account, and builds that you or someone else modified and signed.
