# Flodea

English · [简体中文](README.zh-CN.md)

[![CI](https://github.com/WangAxerold/Flodea/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/WangAxerold/Flodea/actions/workflows/ci.yml)

Flodea is a small menu bar app for macOS for people who think out loud while they work, and who hand a lot of that thinking to AI. Press a shortcut in any app to write down an idea or grab the text you've selected, file it under a topic, and later copy it into a chat or let an AI session read it straight from disk. Every note is a plain Markdown file in a folder you choose. Nothing leaves your Mac.

The interface is in English and Chinese.

> [!NOTE]
> **Flodea is source only for now.** There is no signed download yet: you build it yourself in a few minutes (see [Install](#install)). A notarized download with automatic updates will follow.

<img src="docs/img/en/panel-filter.png" width="400" alt="The Flodea panel in dark mode: a list of notes, newest first, with the Filter card open over it, showing status, date, type, topic and tag choices">

## What it does

- **Write down an idea from anywhere.** Press ⇧⌘I in any app. A small capture bar appears next to the pointer: type, press Return, and it's saved. Press Esc and an unfinished note waits as a draft. What you type is kept on disk as you go, so it survives a crash or restart.
- **Grab what you're reading.** Select text first, then press the shortcut: the selection becomes an excerpt, exactly as written, with bold, italic, links and lists kept as Markdown. Add a line of your own or just press Esc. Flodea records where it came from: the app, the window title, and the page URL in Chromium-based browsers.
- **Write while you read.** Pin the capture bar (or open it with ⇧⌘9) and it stays on screen while you click around, scroll and select. It closes when you save.
- **Topics and tags.** Every note belongs to one topic, which is simply a folder. Press Tab in the capture bar to pick another topic or make one. `#word` anywhere in the text is a tag.
- **A proper editor.** Markdown that styles itself as you type, lists that continue on Return, ⌘B / ⌘I / ⇧⌘X / ⌘E / ⌃⌘H for bold, italic, strikethrough, code and highlight, rich-text paste turned into Markdown, images placed right where you put them in the text, and `@` to link to another note.
- **One panel to look through everything.** ⇧⌘0 shows or hides it; pin it to keep it open. Notes are newest first. **Group** and **Filter** buttons open cards over the list (the list never jumps), to group by topic, date or tag, and to narrow by status, date, type, topic and tag. Save a filter as a one-click view. ⌘↓ and ⌘↑ jump to the last and first note. Hover the keyboard button to see every shortcut.
- **Hand notes to an AI.** ⌘C copies the selected notes, ⌥⌘C copies them as a numbered list, with images written as full file paths in place. To get text *and* several images into a chat app, press ⌥↩, click where they should go, and press ⌥↩ again: Flodea pastes them piece by piece, in order.
- **Let an AI session read them itself.** The `flodea` command and the bundled Claude Code skill let a session list and read your notes, and add one when you ask it to.
- **Check off, archive, never lose.** Space marks a note as used and moves it to the end of its group (⌘Z puts it back). ⌘E archives a note out of sight; the file stays where it is. Deleting moves the file to the Trash.

## Install

Flodea needs **macOS 26 or later**.

### Why there's no download yet

To open without a warning on someone else's Mac, an app has to be signed with an Apple **Developer ID** certificate and notarized by Apple. The maintainer's Developer ID isn't issued yet, and an unsigned download would only teach people to click through Gatekeeper warnings. When the first notarized build is ready, it will be attached to a release on the [Releases page](https://github.com/WangAxerold/Flodea/releases), and that build will keep itself up to date.

### Build from source

You need:

- **Xcode 27** (Flodea is built and tested with Xcode 27.2), the full app rather than just the Command Line Tools: packaging compiles the app icon with Xcode's `actool`. Check that `xcode-select -p` points into Xcode.
- Optional: an **Apple Development** signing certificate. Xcode creates one when you add your Apple ID in **Xcode → Settings → Accounts**; a free account works. Without one, the build is signed ad hoc and works just the same, but macOS treats every rebuild as a new app, so you'll need to allow Accessibility again after each one. To pick a certificate yourself, set `SIGN_IDENTITY` to its name.

No other keys, accounts or certificates are needed. The build downloads one dependency, [Sparkle](https://sparkle-project.org), from GitHub.

Then:

```sh
git clone https://github.com/WangAxerold/Flodea.git
cd Flodea
scripts/build.sh --test
```

`build.sh --test` runs the unit tests, builds Flodea, signs it, installs it as **Flodea Dev** in `~/Applications`, links the command line to `~/.local/bin/flodea-dev`, and starts it. It never touches anything else.

A build from source is the development copy of Flodea, and differs from a downloaded one in a few ways:

| | Build from source (Flodea Dev) | Download (once available) |
|---|---|---|
| Shortcuts | ⌃⇧⌘I · ⌃⇧⌘9 · ⌃⇧⌘0 (change them in Settings) | ⇧⌘I · ⇧⌘9 · ⇧⌘0 |
| Data folder | `~/Library/Application Support/Flodea Dev/data` (change it in Settings) | `~/Documents/Flodea` |
| Welcome guide, permission prompt | Not shown: grant Accessibility yourself (see below) | Shown on first launch |
| Updates | None: pull and run `build.sh` again | Automatic, signed |
| Menu bar icon | A hammer | A light bulb |

Both copies can run side by side and never share data. The rest of this page uses the download's default shortcuts.

To update a build from source, `git pull` and run `scripts/build.sh --test` again. To remove it, quit it from the menu bar, then delete `~/Applications/Flodea Dev.app`, `~/.local/bin/flodea-dev` and `~/.config/flodea-dev`. Your notes stay where they are.

## Permissions

Flodea asks for one permission: **Accessibility** (System Settings → Privacy & Security → Accessibility). A downloaded copy asks in its welcome guide; for a build from source, add **Flodea Dev** to that list yourself. The menu bar menu reminds you until it's allowed.

What it's used for, and nothing else:

- When you press the capture shortcut, Flodea asks the front app, read-only, whether anything is selected, then sends a single ⌘C and puts your clipboard back the way it was. It reads the front window's title for the note's source.
- While pasting into another app (⌥↩), it sends ⌘V once per piece, and checks before each piece that the same window is still in front and no dialog has appeared. It stops as soon as you touch the keyboard or mouse.

Without the permission Flodea still works; it just can't grab selections or paste into other apps. The global shortcuts don't need it.

## Shortcuts

| Shortcut | Where | What it does |
|---|---|---|
| ⇧⌘I | Any app | New note (grabs the selection if there is one) |
| ⇧⌘9 | Any app | New pinned note: the bar stays until you save |
| ⇧⌘0 | Any app | Show or hide the panel |
| Return · Esc | Capture bar | Save · Close and keep a draft |
| Tab | Capture bar | Pick a topic |
| ↑ ↓ · ⌘↑ ⌘↓ | Panel | Move · Jump to the first or last note |
| Space · ⌘E · ⌘⌫ | Panel | Mark as used · Archive · Move to Trash |
| ⌘C · ⌥⌘C · ⌥↩ | Panel | Copy · Copy as a numbered list · Paste into another app |
| ⌘Z | Panel | Undo the last check-off or archive |

Change the three global shortcuts in **Settings → Shortcuts**. The panel's keyboard button shows the full list:

<img src="docs/img/en/keys.png" width="400" alt="The panel with its shortcuts card open: short descriptions on the left and keys drawn as keycaps on the right, in groups for moving, the panel, acting on notes, and anywhere. This build from source shows the development shortcuts with ⌃.">

## Settings

Open **Settings…** from the menu bar icon. It has four tabs: **General** (move used notes to the end, language, open at login, data folder), **Shortcuts**, **AI Sessions** (install the command line and the Claude Code skill) and **About** (version, updates, the welcome guide again).

<img src="docs/img/en/settings.png" width="480" alt="The Settings window on its General tab: Move used notes to the end, Language (System, 中文, English), Open at login, and the data folder with Show in Finder and Change buttons">

## Your data

Notes are plain files that you can open in Finder, any text editor, or Obsidian:

```
Flodea/
├── Inbox/                          ← notes without a topic
├── Some project/                   ← one topic = one folder
│   └── 20261113-153012-481.md      ← one note = one Markdown file, named by when it was created
└── _attachments/                   ← images; folders starting with _ are not topics
    └── 20261113-153012-481-1.png
```

```markdown
---
created: 2026-11-13 15:30:12
done:
edited: 2026-11-14 09:05:40
app: Safari
title: Window title
url: https://example.com/
---
> The excerpt, exactly as it was selected.

My own words. #tag  See [[20261112-090000-123|the start of another note…]]

![](../_attachments/20261113-153012-481-1.png)
```

- The folder is the topic, `#word` is a tag, and `done` holds when you marked it as used (empty means not yet). `edited` and `archived` appear only once they have a value, and so do `app`, `title`, `url` and `by` (which AI session added the note). Nothing is stored twice; there's no index file.
- `[[name|text]]` links to another note, the way Obsidian writes links.
- To move a note, move its file; to rename a topic, rename its folder. The panel picks up changes made outside the app.
- Changing the data folder in Settings only points Flodea somewhere else. It never moves or deletes notes.
- `Inbox` and `_attachments` are named in the language you're using when Flodea first creates them (`未分组` and `_附件` in Chinese). Flodea recognizes either name and never renames them.

## Privacy

Your notes stay on your Mac. Flodea has no account, no analytics and no telemetry.

**A copy built from source never goes online while it runs.** A downloaded copy, once there is one, goes online for one thing only: checking for updates, once a day (you can turn this off in **Settings → About**) and when you choose **Check for Updates…**. It downloads a short list of versions from `wangaxerold.github.io`. Like any web request, that shows the server your IP address; the request carries the app's name and version (`Flodea/<version> Sparkle/<version>`) and the preferred languages macOS adds to every request. Nothing else is sent: no notes, no details about your Mac. When there's a new version, Flodea asks you first, downloads it from GitHub, and checks the developer's signature before installing it. Updates are handled by the open-source [Sparkle](https://sparkle-project.org) framework.

Grabbing a selection reads only what you selected, only when you press the shortcut. Some editors (VS Code, Cursor) copy the whole current line when nothing is selected; Flodea recognizes that and leaves the excerpt empty, and when it can't tell, it leaves the excerpt empty rather than guess. One case still slips through: editors built on CodeMirror 6, such as Obsidian, copy the current line in a way that looks exactly like a selection.

The log at `~/Library/Logs/Flodea.log` (`Flodea Dev.log` for a build from source) records the version, the data folder path, whether the shortcuts registered and whether Accessibility is allowed, the outcome of update checks, and, for each grab, the clipboard types and how many characters and lines arrived. It never records the text itself. The log is written in Chinese.

Text you've typed in the capture bar but not saved yet is kept in `~/Library/Application Support/Flodea/Drafts` (`Flodea Dev/Drafts` for a build from source), outside your notes folder and readable only by your user account. It's deleted when you save it or discard it.

## Command line and Claude Code skill

Install both from **Settings → AI Sessions**. The command is linked into `~/.local/bin` (no admin password; if that folder isn't on your `PATH`, Settings shows the `export` line to add). The skill is copied to `~/.claude/skills/flodea/`, in the language you're using; an existing skill there is left alone.

```sh
flodea topics                      # all topics, with the number of unused notes in each
flodea ls [topic] [--all]          # notes, newest first (unused only unless --all; archived ones left out)
flodea ls [topic] --archived       # archived notes only
flodea show <note-id>              # one note
flodea archive <note-id>…          # archive notes (the files stay where they are)
flodea unarchive <note-id>…        # restore them
flodea add <topic> <text> [--by <session-name>]
flodea root                        # print the data folder
```

For a build from source the command is `flodea-dev`. Reading never changes a note. The skill tells Claude Code to add notes only when you ask, and to sign them with `--by` so you can see which session wrote them.

## Status and roadmap

Flodea is its author's everyday note tool. It has a few hundred unit tests, run by CI on every change, and releases are also checked with an end-to-end run that types, clicks and pastes for real.

Known limitations:

- No signed download yet (see [Install](#install)).
- In editors built on CodeMirror 6 (Obsidian, for example), pressing the shortcut with nothing selected grabs the current line.
- The log is written in Chinese only.

Next:

1. A Developer ID-signed, notarized download on the Releases page.
2. Automatic updates for that download (already built and rehearsed locally; switched on with the first signed release).
3. The download page in `docs/`, published with GitHub Pages.

The full history is in the [changelog](CHANGELOG.md).

## Contributing

Bug reports and pull requests are welcome. [CONTRIBUTING.md](CONTRIBUTING.md) explains how to build, test and preview changes, and the rules the code follows. Please follow the [code of conduct](CODE_OF_CONDUCT.md), and report security problems privately as described in [SECURITY.md](SECURITY.md).

## Credits

The form of Flodea is inspired by [Copper](https://shadcn.com/copper) by shadcn. The code is written independently.

Updates use [Sparkle](https://sparkle-project.org) (MIT); see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## License

[MIT](LICENSE) © 2026 WangAxerold
