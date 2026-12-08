# Changelog

All notable changes to Flodea are listed here. 中文说明附在每条英文后面。

## 1.11.0 · 2026-12-08

### Added

- **Text you haven't saved survives a crash or restart.** Whatever you type in the capture bar is now kept on disk as you go, about half a second after you stop typing, and right away when you close the bar or quit Flodea. If Flodea crashes, is force quit, or your Mac logs out or restarts before you press ⌘↩, your words (and any images, in the same places) are still there the next time you open the capture bar. A new idea comes back as the usual "Unfinished draft". If you were adding a thought to a clip you'd just captured, or editing an existing note, the next capture bar picks up that note again with a line saying so and a Discard button; the note itself isn't changed until you save. If that note was deleted in the meantime, your text becomes a draft for a new note instead. Drafts are kept in Flodea's own folder in Application Support, never in your notes folder, and only your user account can read them. They're cleared when you save, when you clear the draft, or when you press Esc while editing a note.
  输入条里没记下的字，程序崩溃或重启后还在。输入条里打的内容现在边打边存到硬盘：停手约半秒存一次，收起输入条、退出 Flodea 时立刻存。还没按 ⌘↩ 时 Flodea 崩溃、被强制结束，或 Mac 注销、重启，下次打开输入条字都在，图也在原来的位置。记新想法的，照旧是「上次没写完的」；抓了摘录后补的话、或改已有条目时没记下的改动，下次打开输入条会接着那一条，最上面一行说明并能「放弃」，记下之前那一条本身不会被改；那一条要是已经删了，字就退成新想法的草稿。草稿放在 Flodea 自己在「应用支持」里的文件夹，不进数据目录，只有你的账户能读。记下、清空草稿、改已有条目时按 Esc，草稿就清掉。

## 1.10.1 · 2026-12-06

### Fixed

- **Clicking in the capture bar after using another app puts the cursor where you click.** If you left the bar open with text in it, worked in another app, and then clicked back into the text, the first click was ignored and the cursor stayed where you had last been typing. Now that first click moves the cursor right away, on any line, including the empty line at the end. This also applies when you're editing a note you opened from the panel.
  点过别的 App 再点回输入条，光标落在点的地方。原来输入条里有字、留着没关，去别的 App 用了一下再点回字里，第一下点击不算数，光标停在上次打字的地方。现在第一下就把光标放到点的位置，哪一行都一样，包括最后那一行空行；从浮窗打开修改已有的条目时也一样。

## 1.10.0 · 2026-12-04

### Added

- **Strikethrough.** Select some text and press ⇧⌘X, or click the new button next to Italic in the formatting row, to cross it out; do it again to remove it. With nothing selected, it starts a crossed-out stretch at the cursor. The text looks crossed out as you type and on the card in the panel, and it's saved as standard Markdown (`~~like this~~`).
  删除线：选中文字按 ⇧⌘X，或点排版那一行里斜体旁边的新按钮，就划掉；再来一次去掉。没选中时在光标处插入一对标记。打字时和浮窗的卡片上都显示成划掉的样子，存成标准 Markdown（`~~这样~~`）。

## 1.9.2 · 2026-11-27

### Changed

- **The capture bar looks evenly spaced top and bottom.** The space under the bottom row is 4 points smaller, so the gap below the buttons now matches the gap above your text.
  输入条下边的留白收了 4 点，上下看起来一样宽。

## 1.9.1 · 2026-11-20

### Changed

- **Settings now fits on your screen, in four tabs.** Settings used to be one long column, taller than many screens, so its top and bottom could end up off screen. It's now split into four tabs along the top: General (move used notes to the end, language, open at login, data folder), Shortcuts, AI Sessions (the command and the Claude Code skill), and About (updates, version, welcome guide). The window stays the same height when you switch tabs. It always opens fully on the screen your pointer is on, and if a screen is too small for it, the content scrolls inside the window instead. Every setting works the same as before.
  设置窗口放得进屏幕了，改成四页分页。原来设置是一整条竖排，比很多屏幕都高，顶上和底下会跑到屏幕外面。现在顶上一排分成四页：通用（用过的排到最后 · 界面语言 · 开机启动 · 数据目录）· 快捷键 · AI 会话（命令行和 Claude Code 的 skill）· 关于（更新 · 版本 · 引导）。换页时窗口高度不变。打开时总是整个摆在鼠标所在的那块屏幕上；屏幕放不下时在窗口里面滚。每一项设置的用法都和原来一样。

### Fixed

- **You can drag the Settings window and the welcome guide.** Neither window has a title bar, and there was nowhere to grab them. Now you can drag either one by any empty area: the top strip, the space around and between the sections. Buttons, switches and tabs still just click. The welcome guide also always opens fully on screen.
  设置窗口和首次引导能拖了。这两个窗口没有标题栏，原来哪儿都抓不住。现在按住任何空处都能拖：顶上那一条、各块之间和四周的留白；按钮、开关、分页照常是点击。首次引导打开时也总是整个在屏幕里。
- **Switches that are off are easier to see.** In dark mode, a switch that was off almost disappeared into the background. It now has a thin outline.
  关着的开关看得清了。深色下关着的开关几乎和底色融在一起，现在描了一道细边。

## 1.9.0 · 2026-11-20

### Added

- **Jump to the top or bottom of the panel.** Press ⌘↓ to go to the last note and ⌘↑ to go back to the first; the selection moves with you, so Space or ⌘E works on the note you land on. ⇧⌘↓ and ⇧⌘↑ select everything from where you are to that end. Going to the bottom opens Used at the end of the list if it's folded, since that's usually why you go there; when notes are grouped, only the last group's Used opens. Home and End (fn← and fn→ on a laptop) scroll without moving the selection. While you're typing in the search field, ⌘↑ and ⌘↓ move the cursor as usual. With the mouse: when you scroll, a small pill appears on the edge you're heading toward ("Bottom" when scrolling down, "Top" when scrolling up) and fades about a second after you stop. Click it to scroll there. It doesn't appear at the end you're already at, or when everything fits on screen, and the notes under it fade back so it doesn't sit on top of their text.
  浮窗里一下到开头、一下到末尾：按 ⌘↓ 到最后一条，⌘↑ 回到第一条，选中跟着过去，接着按空格或 ⌘E 处理的就是落下的那条；⇧⌘↓ / ⇧⌘↑ 从当前这条连选到那一头。到末尾时列表最后的「已用」收着就顺手展开（到末尾多半是为了看用过的）；分了组时只展开最后一组的。Home / End（笔记本上是 fn← / fn→）只滚、不动选中。在搜索框里打字时，⌘↑ ⌘↓ 照常是光标到头到尾。用鼠标：滚动时往哪滚，哪一头的边上就浮出一个小胶囊（往下滚是「到末尾」，往上滚是「回到开头」），停下一会儿自己淡掉，点它就滚过去；已经在那一头、或者一屏放得下时不出现，胶囊下面的字会淡下去，不和它叠在一起。

### Changed

- **A shorter, tidier shortcuts card.** Hover the keyboard button in the panel or the capture bar: each shortcut is now described in a few words, on the left, with the keys on the right as small keycaps, like the shortcuts in a menu. The groups (moving around, the panel, acting on notes, anywhere) are split into two columns, so the card is about half as tall as before, with a thin line between groups. If the panel is too narrow for two columns (in English, below about 414 points wide), the card falls back to one column. The panel's card includes the new ⌘↑ ⌘↓. VoiceOver reads each line as the description followed by its keys. Paste into Front App is now just "Paste into app ⌥↩"; the tip that appears after the first ⌥↩ tells you where to press it again.
  快捷键卡片更短、更整齐：在浮窗或输入条里悬停键盘按钮，每个快捷键的说明都收到几个字，写在左边，键用小键帽靠右摆，像菜单里的快捷键；几组（选和移动 · 浮窗 · 对条目 · 任意 App 里）分成左右两栏，卡片差不多矮了一半，组和组之间隔一道细线。浮窗窄到放不下两栏时（英文在约 414 点宽以下）退成一栏。浮窗那张加了新的 ⌘↑ ⌘↓。读屏每一行念说明再念键。「贴到前台」只写「贴到前台 ⌥↩」，第一次按 ⌥↩ 后屏幕下方的提示会说到哪里再按一次。

### Fixed

- **The shortcuts card under the capture bar opens when you hover the keyboard button.** Flodea's windows don't get pointer-movement events while you use another app, so hover only registered when the pointer happened to enter the window right on the button; most of the time the card never appeared. The keyboard button in the capture bar and in the panel now has its own hover area.
  悬停输入条的键盘按钮会弹出快捷键卡片了。在别的 App 里用 Flodea 时，它的窗口收不到「鼠标移动」，悬停只有鼠标正好从窗口外一步落在按钮上才算数，多数时候卡片根本不出来。现在输入条和浮窗的键盘按钮都有自己的悬停区域。
- **Pinyin no longer comes out as plain letters after switching to Sogou with the capture bar open.** If you switched to Sogou Pinyin while the capture bar was open, sometimes the input method only half took over: whatever you typed next went in as letters (for example "nihao" instead of 你好), both when picking a topic with Tab and in the note itself, until you switched input methods again or reopened the bar. This was the known issue in 1.8.0. The capture bar now asks the input method to start over whenever you switch, so it takes over properly.
  输入条开着时切到搜狗，打拼音不再变成字母。以前输入条开着时切到搜狗拼音，有时输入法只接上一半，接下来打的字直接成了字母（打「nihao」出来的是 nihao 而不是「你好」），按 Tab 选事时和正文里都会这样，要再换一次输入法或重开输入条才好。这是 1.8.0 的已知问题。现在每次换输入法，输入条都请输入法重新接一次，就接得上了。

## 1.8.0 · 2026-11-19

### Added

- **Archive.** A note can now be unused, used or archived. Archive the notes you don't want to see anymore: ⌘E in the panel, Archive in the right-click menu or the "…" button, or the bar for several notes. They're hidden from the list, search and counts. The file stays where it is, with one extra line (`archived:`) in its header, and its images don't move. Choose **Status › Archived** in the filter card to see them, and click Restore on a card (or press ⌘E again) to put one back. The message after archiving tells you where to find it. Deleting still moves a note to the Trash. The command line has `flodea archive` and `flodea unarchive`, and `flodea ls --archived` lists archived notes; plain `flodea ls` leaves them out.
  归档：条目现在有三种状态：没用过 · 用过 · 已归档。不想再看见的就归档：浮窗里按 ⌘E，或右键菜单、「…」、多选操作条里的「归档」。平时的列表、搜索、计数都不含它。文件留在原处，文件头多一行 `archived:`，图片不动。在筛选卡片里选「状态 › 已归档」就能看到，卡片上点「放回」（或再按一次 ⌘E）放回去。归档后的回执会说去哪儿找。删除照旧是进废纸篓。命令行加了 `flodea archive`、`flodea unarchive`，`flodea ls --archived` 列已归档的，平时的 `flodea ls` 不列。
- **Move used notes to the end** (Settings › General, on by default). Mark a note as used and it moves straight to Used at the end of its group, with a short slide so you can see where it went, instead of staying put until the panel closes. The keyboard moves on to the next note. Changed your mind? Mark it again under Used, or press ⌘Z: ⌘Z undoes your last mark or archive. Turn the setting off to leave used notes in place, struck through.
  用过的排到最后（设置 › 通用，默认开）：勾掉一条，它立刻收到这一组最后的「已用」里，带一个短过渡看得出去了哪儿，不再等浮窗收起才挪。键盘顺到下一条。手滑了：在「已用」里再勾一次，或按 ⌘Z（撤回最近一次勾掉或归档）。关掉这一项，勾掉的留在原位、划线变淡。

### Changed

- **The panel shows one list, newest first, by default.** No groups unless you choose them. A note you edit (its text, images or tags) counts from when you last edited it: it moves up, and its card says "Edited 11-19 18:51". Marking as used, moving to another topic and archiving don't count as edits. Group by date uses the same time. If you've used Flodea before, the panel switches to the new default once; after that, whatever you choose is kept. Saved views keep their own grouping.
  浮窗默认是一条列表、新的在前，不分组，要分组再选。改过内容（字、图、标签）的条目按最后一次修改的时间排：会往上走，卡片上写「改于 11-19 18:51」。勾掉、换事、归档不算改。按日期分组用的也是这个时间。用过旧版的升级后切到新默认一次，之后你选什么就记什么；固定入口里存的分组不动。
- **Group and Filter are two buttons, and each opens a card over the list.** The Group button sits to the left of Filter. Click it and a small card floats over the list: grouping (none, by topic, by date, by tag) and sort order (newest or oldest first) on top of each other, so you can change both in a row. The Filter card has status, date, type, topics, tags and your saved views, with Clear at the top and Save as View at the bottom. The list never moves when a card opens or closes. Only one card is open at a time: click the button again, click outside, press Esc or switch to another app to close it. With a card open, the arrow keys move through it and Return or Space picks. When a card is closed, a small dot on the Group button means the grouping or sort isn't the default, and a number on the Filter button counts the active filters. Clear now clears filters only and keeps your grouping and sort.
  分组和筛选是两个按钮，点开是浮在列表上的卡片。分组在筛选左边。分组卡片里上面是分组（不分组 · 按事 · 按日期 · 按标签），下面是排序（新的在前 · 旧的在前），可以连着改两样；筛选卡片里有状态、时间、类型、事、标签和固定入口，顶上是「清除」，最下面是「存为固定入口…」。卡片点开点关，列表一点都不动。同一时间只开一张：再点一次按钮、点卡片外面、按 Esc 或切到别的 App 就收起。卡片开着时方向键在里面走，回车或空格选。收起后，分组不是默认时分组按钮右上角有一个小点，筛选按钮上的数字是生效的条件个数。「清除」只清筛选条件，分组和排序留着。
- **Pinning the capture bar no longer adds a line at the top.** The bar keeps the same height pinned or not; the pin button lights up to show it's pinned, and VoiceOver reads it as "Pinned".
  钉住输入条时最上面不再多一行字，钉住前后输入条一样高；钉住只看图钉按钮亮起来，读屏说「已钉住」。

## 1.7.4 · 2026-11-19

### Fixed

- **Shortcut messages now only say what Flodea can actually tell.** macOS lets two apps register the same global shortcut without any error, and both respond when you press it. So Flodea can't tell when another app already uses a shortcut, and it no longer says "Another app is using…". When it can tell, it says so plainly: Flodea already uses that shortcut, it's a macOS shortcut that's on in System Settings (checked before saving, read-only), or setting it up failed (with the error code). This applies to the shortcuts in Settings, the warning in the menu bar menu and the welcome guide, and to ⌥↩ when you get notes ready for Paste into Front App. If another app also uses ⌥↩, Flodea still gets ready, and pressing ⌥↩ triggers both. Settings no longer saves a shortcut that's on in System Settings. Earlier notes for 1.7.1 and 1.7.2 said Flodea would tell you when another app uses ⌥↩; it couldn't.
  快捷键的提示只说查得到的：macOS 允许两个程序注册同一个全局快捷键而不报错，按下时两边都会响应，所以 Flodea 查不出「别的程序占着」，不再说「被别的程序占用了」。查得到的照实说：Flodea 自己已经在用这个组合 · 它是系统设置里开着的快捷键（存之前只读地查）· 注册出错（带错误码）。设置里的快捷键、菜单栏菜单和首次引导里的提醒、贴到前台备好时的 ⌥↩ 都是这样。别的程序也占着 ⌥↩ 时照样备好，按一下两边都会响应。设置里不再存系统设置里开着的组合。1.7.1、1.7.2 的说明里说 ⌥↩ 被别的程序占着时会提示，其实做不到。

## 1.7.3 · 2026-11-19

### Fixed

- **Paste into Front App no longer says it worked when it didn't.** Before, Flodea only checked that you were still in the same app. If that app put up a dialog partway through (TextEdit asks whether to convert an RTF document to RTFD as soon as an image goes in), the rest of the note was lost, yet the message still said "Pasted into TextEdit · 3 images". Now Flodea checks after each part that the app's window is still the one you started in and that no dialog has come up on it, and it waits for the app to actually take each part. If not, it stops and says where and why, for example "Stopped at part 2 of 6: a dialog came up", and your clipboard is put back as before. "Pasted" and the image count now only count what the app actually took. In apps that don't let Flodea read their windows, it still pastes and relies on the second check.
  「贴到前台」不再把没贴成的报成贴好了：原来只核对前台还是不是那个应用。那个应用中途弹出对话框的话（文本编辑的 RTF 文稿一贴进图就问要不要转换成 RTFD），后面的内容都丢了，回执却照样说「已贴到 文本编辑 · 3 张图」。现在每贴完一段都看一眼：前台的窗口还是开始时那个、上面没有弹出对话框，而且这一段确实被那个应用读走了；不对就停下并说停在哪、为什么，比如「贴到第 2 段（共 6 段）时停了：前台弹出了对话框」，剪贴板照旧放回。「已贴到」和张数只算真被读走的。不让 Flodea 读窗口的应用照样能贴，靠「有没有被读走」这一条把关。

## 1.7.2 · 2026-11-19

### Fixed

- **Messages that aren't a success no longer show a green check.** Only "done" messages (such as Pasted into Claude or Copied) get the green check. Cancelled or expired Paste into Front App shows a back arrow, "ready" shows a clipboard, "pasting…" shows dots, and things that didn't work (nothing selected, no Accessibility permission, ⌥↩ taken by another app) show an exclamation mark, all in the quiet ink color.
  不是「做成了」的回执不再带绿勾：只有做成了的（「已贴到 Claude」「已复制」）是绿勾。贴到前台取消或作废是往回的箭头，「已备好」是剪贴板，「正在贴到…」是三个点，没做成的（没选中、没有辅助功能权限、⌥↩ 被别的程序占着）是感叹号，都是安静的墨色。

## 1.7.1 · 2026-11-19

### Changed

- **Paste into Front App now takes two steps, so you decide where it goes.** Choosing it in the panel (⌥↩, the right-click menu, the "…" button, or the bar for several notes) now just gets the notes ready. A small tip appears near the bottom of the screen: "3 notes ready · press ⌥↩ where you want it". Go to the app, click where the text should go, and press ⌥↩ to paste. It pastes once, then ⌥↩ goes back to what it normally does in every app (often a new line). ⌥↩ is only taken over while something is ready: cancel with the × on the tip, choose other notes to replace them, or leave it for 10 minutes and it stops being ready. In Flodea's own capture bar ⌥↩ still adds a new line. If you edit a note after getting it ready, the latest version is pasted; notes moved to the Trash are skipped. If another app is already using ⌥↩, Flodea tells you. You can drag the tip out of the way. An unpinned panel hides when you get notes ready.
  「贴到前台」改成两步，贴到哪由你定：在浮窗里选它（⌥↩、右键菜单、「…」、多选操作条）现在只是「备好」，屏幕下方出一个小提示「已备好 3 条 · 到要贴的地方按 ⌥↩」。到那个应用里把光标放好，按 ⌥↩ 才贴。贴一次就结束，⌥↩ 回到各个应用原来的用途（很多地方是换行）。只有备好期间 Flodea 才占用 ⌥↩：点提示上的叉取消、备另一批就换成新的、10 分钟没用自动作废。在 Flodea 自己的输入条里 ⌥↩ 照旧是换行。备好之后改过的条目贴最新的，进了废纸篓的跳过。⌥↩ 被别的程序占着时会说一句。提示能拖开。浮窗没钉住时，备好就收起。

## 1.7.0 · 2026-11-19

### Added

- **Paste into the app you were using, text and images in order.** Select one or more notes in the panel and press ⌥↩ (or choose Paste into Front App from the right-click menu, the "…" button, or the bar that appears when several notes are selected). The panel hides, the keyboard goes back to the app you were in, and Flodea pastes the note piece by piece: text, image, text, image… Each image's place in the text is marked [Image 1], [Image 2] …, and the images follow in the same order, named Image 1.png and so on. This is for Claude, web chats and other apps where pictures become attachments and a single paste can't carry text and several images together. Notes without images work too. Several notes are separated by a blank line. A short message shows what's happening ("Pasting into Claude…", "Pasted into Claude · 3 images"). If you switch apps or type or click while it's pasting, it stops and says where. Your clipboard is put back the way it was afterwards, unless you copied something new in the meantime. Flodea needs Accessibility permission to press paste for you. A pinned panel comes back when it's done, without taking the keyboard. ⌘C works as before.
  贴到前台，文字和图片按顺序都到：在浮窗里选中一条或几条，按 ⌥↩（或者在右键菜单、「…」、选了几条时出现的操作条里点「贴到前台」）。浮窗收起，键盘回到你刚才在用的应用，Flodea 一段一段贴进去：文字、图、文字、图……字里图片的位置写成 [图 1]、[图 2]…，图按同样的顺序跟上，文件名是「图 1.png」这样。给 Claude、网页聊天这类图片会变成附件、一次粘贴带不了「文字 + 多张图」的地方用。没有图的条目也能用；几条之间隔一个空行。贴的时候有一句回执（「正在贴到 Claude…」「已贴到 Claude · 3 张图」）；贴的过程中你切了应用、打字或点鼠标，就停下并说停在哪。贴完剪贴板放回原来的样子（中途你自己复制了新东西的话就不动它）。要替你按粘贴，Flodea 需要辅助功能权限。钉住的浮窗贴完会摆回来，不拿键盘。⌘C 和原来一样。

## 1.6.1 · 2026-11-19

### Changed

- **Copied images paste as real images in Ghostex.** ⌘C, ⌥⌘C and the copy button for several notes now write each image where it sits in the text as `[Image #1](full path)`. Paste into a Ghostex chat and you get the thumbnails above the box with the Image #1, #2 … markers in place, just like pasting a screenshot. An AI tool in the terminal still gets the full path and can open the image. When a note has images, the copy also carries a rich-text version with the pictures in place, so apps like TextEdit and Notes show text and images together. Notes without images copy exactly as before. The `flodea` command line still prints `![Image 1](full path)`, and the bar and the panel still show the numbered Image chips.
  复制的图片贴进 Ghostex 就是真的图：⌘C、⌥⌘C 和多选时的复制，把每张图在原位写成 `[Image #1](完整路径)`。贴进 Ghostex 的聊天输入框，上方是缩略图、字里 Image #1、#2… 留在原位，和直接贴截图一样；终端里的 AI 工具拿到的照旧是完整路径，能打开图。条目里有图时，复制的内容里还带一份图按原位排好的富文本，文本编辑、备忘录这类应用直接显示成图文。没有图的条目复制出来和以前一模一样。`flodea` 命令行照旧输出 `![图 1](完整路径)`；输入条和浮窗里照旧显示「图 1」编号胶囊。

## 1.6.0 · 2026-11-19

### Added

- **Images stay where you put them in the text.** Paste, drag in, or pick images and they go in at the cursor (drop them where you want them; several at once go in order). Each one shows in the text as a small numbered chip, "Image 1", with a tiny preview, and the thumbnails below carry the same numbers. Point at a chip or a thumbnail and both light up. Numbers follow the order in the text. A chip behaves like a single character: Delete removes it in one go, ⌘Z brings it back, and it moves with the text when you cut, paste or drag. The × on a thumbnail does the same as deleting its chip. The bar stays the same height; if the thumbnails don't fit, they scroll sideways.
  图片插在文字里哪儿就留在哪儿：粘贴、拖进来、选文件，图都插在光标处（拖进来的插在松手的地方，一次多张按顺序连着插）。字里显示成带极小缩略图的编号胶囊「图 1」，下面一排缩略图标着同样的编号；鼠标停在胶囊或缩略图上，两处一起亮。编号跟着在文字里的先后走。胶囊像一个字：退格一次整个删掉，⌘Z 能拿回来，剪切、粘贴、拖着挪时跟着字走；缩略图上的叉和删掉胶囊是同一件事。输入条不因图变高，缩略图放不下就横着滚。
- **Copying keeps each image in its place.** ⌘C, ⌥⌘C (numbered list) and the `flodea` command line write each image where it sits in the text, as `![Image 1](full path)`, numbered from 1 in each note. An AI tool in the terminal sees which picture goes with which sentence and can open it. Paths with spaces are wrapped in `<>` so they stay one link.
  复制时图片留在原位：⌘C、⌥⌘C（编号列表）和 `flodea` 命令行都把图写在它在文字里的位置，写成 `![图 1](完整路径)`，每条从图 1 数起。终端里的 AI 工具看得出哪张图配哪句话，也能直接打开。路径里有空格时用 `<>` 包起来，免得断成两截。
- **Cards in the panel show the same numbered chips** in the text, with numbered thumbnails below. Point at a thumbnail and its chip lights up.
  浮窗卡片里同样是字里的编号胶囊加下面的编号缩略图；鼠标停在缩略图上，字里对应的胶囊亮起来。

### Fixed

- **Editing a note no longer moves its images to the end.** Images in the middle of a note (for example, ones added with the command line) used to end up at the bottom after you edited the note in the bar. They now stay put. Older notes, whose images were always at the end, keep them there.
  改一条不再把它的图挪到最后：图在中间的条目（比如命令行写的），以前在输入条里改一次，图就跑到最后。现在留在原处。老条目的图本来就在最后，照旧在最后。

## 1.5.2 · 2026-11-19

### Fixed

- **You can drag the panel again.** Hold the empty parts of the top bar (the margin around the search field and buttons), a group heading, or the empty panel, and drag. Clicking, ⇧-clicking and right-clicking notes, the "…" button, tags and links in notes, the search field and the top bar buttons all work as before. Dragging on a note doesn't move the panel. The panel still remembers where you put it.
  浮窗又拖得动了：按住顶栏的空处（搜索框和按钮四周的留白）、分组标题那一行、或没有条目时的空白处拖。单击、⇧ 点选、右键条目，「…」按钮，条目里能点的标签和引用，搜索框和顶栏的按钮都和原来一样；在条目上拖不会挪浮窗。浮窗照旧记得你把它放在哪。

## 1.5.1 · 2026-11-19

### Fixed

- **You can drag the capture bar out of the way.** In 1.5.0 the bar couldn't actually be moved. Now you can grab it anywhere that isn't a button or the text box (the space around the edges, the top line, the gaps in the bottom row) and drag it, pinned or not. Clicking buttons, selecting text and dropping images into the text box work as before. Once you've moved it, it stays put while it's open, even if you switch apps and come back, show the formatting row, or write more lines. The next time you open it, it appears where you left it, until you quit Flodea. Editing a note from the panel still opens the bar next to the panel.
  输入条拖得动了：1.5.0 里其实挪不动。现在除了按钮和输入框，哪里都能抓着拖（四周的留白、最上面一行、最下面一行中间的空白），钉没钉住都行；点按钮、在输入框里选字、往输入框里拖图都和原来一样。拖过之后，这次打开期间位置不变（切走再回来、展开排版行、多写几行都不跳）；下次打开出现在你拖到的地方，直到退出 Flodea。从浮窗改一条时，输入条照旧贴在浮窗旁边。

## 1.5.0 · 2026-11-19

### Added

- **Pin the capture bar to write while you read.** Click the pin on the bar and it stays on screen: click other windows, switch apps, scroll and select text, and it won't close or lose what you've typed. Click the bar to keep writing. It closes when you save, or with Esc or the close button as before, and the next time you open it with ⇧⌘I it isn't pinned. You can drag it out of the way by its background. A line at the top and the filled pin show that it's pinned.
  把输入条钉住，一边读一边记：点输入条上的图钉，它就一直留在屏幕上；去点别的窗口、切到别的 App、滚动、选字，它都不收起，打的字也不丢，点回输入条接着写。记下后收起（Esc 和关闭按钮照旧也能关），下次用 ⇧⌘I 打开时不钉住。挡住要读的内容时可以拖着它的背景挪开。钉住时最上面有一行「已钉住」，图钉变成实心。
- **A shortcut that opens the bar already pinned: ⇧⌘9.** It works like ⇧⌘I (it grabs the selection too), then the bar stays pinned. If a pinned bar is already open, either shortcut brings the keyboard back to it without saving or starting a new note; ⇧⌘9 on an open bar pins it where it is. You can change it in Settings like the other two. It's also in the menu bar menu.
  直接以钉住的状态打开输入条的快捷键 ⇧⌘9：和 ⇧⌘I 一样（有选中的文字照样抓），打开后是钉住的。钉住的输入条已经开着时，按这两个快捷键中的任一个都只是把键盘拿回来，不存、不另开一条；输入条开着没钉住时按 ⇧⌘9，就地钉住它。在设置里和另外两个一样可以改，菜单栏菜单里也有这一项。

### Changed

- **Formatting buttons open on a row of their own.** Click Aa and bold, italic, code, highlight and the two kinds of list appear on a new row below the bar's bottom row; click Aa again to hide it. The bottom row stays exactly the same either way, so the topic name no longer gets squeezed to "…".
  排版按钮另起一行：点 Aa，加粗、斜体、代码、高亮和两种列表在最下面一行的下方展开一行，再点收起。最下面那一行展开收起都一模一样，事的名字不再被挤成「…」。
- **A calmer bottom row.** The icons on the left (#, @, image, Aa) and on the formatting row are a little smaller and a little further apart, and the pin is the same size as the keyboard button next to it. They're just as easy to click.
  最下面一行更安静：左边四个（# @ 图片 Aa）和排版行的图标小了一点、间距拉开一点，图钉和旁边的键盘按钮一样大；点起来和原来一样好点。
- **The shortcut list no longer overlaps the bar.** Hover the keyboard button and the list now hangs just below the bar with a small gap, lined up with its right edge, in the same glass as the bar. If there isn't room below, it switches to two columns.
  快捷键表不再压在输入条上：悬停键盘按钮，表挂在输入条正下方、隔一道小缝，右边和输入条对齐，和输入条是同一种玻璃底；下面放不下就排成两栏。

## 1.4.4 · 2026-11-18

### Fixed

- **Selecting several notes with ⇧↓ or ⇧↑ in the panel no longer switches Sogou Pinyin to English.** The panel doesn't take over from the app you're in, so the input method saw Shift go down and up but not the arrow key, took it as a press of Shift on its own, and switched to English. These keys now go through the input method first. The panel's keys all work as before.
  在浮窗里用 ⇧↓、⇧↑ 连选，搜狗不再被切成英文：浮窗不会把你正在用的 App 换下去，输入法看得到 Shift 按下又松开，却看不到中间的方向键，当成单按了一下 Shift，切成了英文。现在这些键先经过输入法。浮窗的按键用法都没变。

## 1.4.3 · 2026-11-18

### Fixed

- **Choosing a topic no longer switches Sogou Pinyin to English.** While choosing a topic, ⇧Tab and Shift with an arrow key were handled before your input method saw them. The input method only saw Shift go down and up, took it as a press of Shift on its own, and switched to English. These keys now go through the input method first. Choosing a topic works the same as before: ← → Tab ⇧Tab ↑ ↓, Return and Esc, and typing to filter.
  选事时搜狗不再被切成英文：以前选事时按 ⇧Tab、带 Shift 的方向键，在输入法看到之前就被接走了，输入法只看到 Shift 按下又松开，当成单按了一下 Shift，切成了英文。现在这些键先经过输入法。选事的用法不变：← → Tab ⇧Tab ↑ ↓、回车、Esc，打字筛选。
- **A whole line you select in VS Code or Cursor is captured again.** If you selected an entire line including its line break, Flodea sometimes left the excerpt empty, because the copy looked just like copying a line with nothing selected. VS Code and Cursor mark which of the two it is, and Flodea now follows that mark both ways.
  在 VS Code、Cursor 里选中一整行连换行，又能抓到了：以前它和「没选中时复制的整行」长得一样，摘录会留空。VS Code 和 Cursor 在复制时标明了选没选中，现在 Flodea 两个方向都照这个标记办。
- **Excerpts from VS Code and Cursor no longer get a meaningless link.** These editors report their own internal page as the source address, so excerpts from them showed a `vscode-file://` link. Flodea now records only web addresses and file addresses (`http`, `https`, `file`).
  从 VS Code、Cursor 抓的摘录不再带一个没意义的链接：这两个编辑器报上来的来源地址是它自己的界面文件（`vscode-file://…`）。现在只记网页和本地文件的地址（`http`、`https`、`file`）。

## 1.4.2 · 2026-11-18

### Fixed

- **Typing part of the current topic's name no longer creates a new topic.** When choosing a topic, if what you typed matched only the topic you were already using (say you were in "Weekly report" and typed "Week"), Return created a new topic named "Week". Now Return stays on the matching topic. **New** is still in the list if you want it, and it's picked by default only when nothing you have matches.
  打的字只筛到正在用的那件事时，回车不再新建：比如正在用「周报」、打「周」回车，以前会新建一件「周」，现在留在「周报」上。「新建」照样在列表里可以选；只有一件已有的事都没筛到时，回车才默认新建。

## 1.4.1 · 2026-11-18

### Fixed

- **The cursor stays where you type.** Typing in the middle of a note, for example in front of a `#tag`, used to send the cursor to the end of the text after the first character, so the next letters or the next word from a Chinese input method landed after the tag. The cursor now stays right after what you typed. This also covers deleting and pasting in the middle, and typing between tags, inside a tag or in front of a linked note. Tags, links and styles look and work the same as before.
  光标留在你打字的地方：以前在内容中间打字（比如 `#标签` 前面），打完第一个字光标就跳到全文末尾，接着打的字母或输入法上屏的下一个词落到了标签后面。现在光标留在刚打的字后面；在中间删字、粘贴，在两个标签之间、标签中间、引用前面打字也一样。标签、引用和样式的识别规则和样子都没变。

## 1.4.0 · 2026-11-16

### Added

- **Updates.** Flodea can now update itself. Choose **Check for Updates…** in the menu bar menu, or let it check once a day on its own. When there's a new version, Flodea shows what changed and asks before downloading. It checks the developer's signature before installing and won't install a file that doesn't match. Updates use the open-source [Sparkle](https://sparkle-project.org) framework.
  自动更新：菜单栏菜单里有「检查更新…」，也会每天自己看一次。有新版本时先给你看改了什么、问过你再下载；安装前核对开发者的签名，对不上就不装。更新用的是开源的 Sparkle。
- **Settings → Updates.** Turn automatic checks on or off (on by default), and choose whether to get beta versions (off by default). Betas bring new features early and may be rough. Turning betas off keeps you on your current version until the next release.
  「设置 → 更新」：自动检查更新（默认开）、接收测试版（默认关）。测试版先拿到新功能，可能不稳定；关掉后留在现在这一版，等下一个正式版。
- If the update server can't be reached, **Check for Updates…** tells you so in a sentence, and Flodea keeps working as usual. Automatic checks that fail stay quiet.
  连不上更新服务器时，手动检查会用一句话说清楚，Flodea 照常能用；自动检查失败不打扰你。

### Privacy

- Flodea now goes online, for update checks only. Each check downloads a short list of versions from `wangaxerold.github.io` and sends the app's name and version, nothing about your notes or your Mac. See **Privacy** in the README.
  Flodea 现在会联网，只为检查更新：每次下载一份版本清单，带上程序的名字和版本，不带你的条目和这台 Mac 的信息。详见 README 的「隐私」。

## 1.3.1 · 2026-11-16

### Fixed

- **No more stray excerpts from editors.** In VS Code, Cursor and similar editors, pressing ⌘C with nothing selected copies the whole current line, and Flodea used to save that line as an excerpt. Flodea now asks the frontmost app whether anything is selected before it copies (read-only, through Accessibility), and recognizes the marker VS Code and its forks put on a line copied with nothing selected. When it still can't tell, it leaves the excerpt empty rather than guess: a single full line, newline included, copied as plain text from an app that doesn't report its selection is no longer saved as an excerpt. If that was a line you really selected, copy it yourself and paste it into the capture bar. Editors built on CodeMirror 6, such as Obsidian, can still slip through.
  不再把编辑器里光标所在的整行当成摘录：VS Code、Cursor 这类编辑器没选中时按 ⌘C 会复制整行，以前会被当成摘录。现在复制前先经辅助功能问前台 App 选没选中（只读），并认出 VS Code 一系给「没选中时复制的整行」打的标记；还拿不准时宁可留空：前台 App 不报选区、又正好是纯文字的一整行连换行，不再当摘录。真选中的一行被漏掉时，自己复制再粘进输入条。Obsidian 这类基于 CodeMirror 6 的编辑器还可能漏网。

## 1.3.0 · 2026-11-15

### Added

- **English interface.** Every menu, button, hint, receipt, error message, shortcut card and accessibility label now comes in English and Chinese. Flodea follows your system language by default. To pick one yourself, go to **Settings → General → Language** and choose System, 中文 or English. The switch takes effect right away; no restart needed.
  英文界面：菜单、按钮、提示、回执、出错说明、快捷键卡片、无障碍标签都有中英两份。默认跟随系统语言；在「设置 → 通用 → 界面语言」里可以选跟随系统、中文或 English，选完立刻生效，不用重开。
- **English command line.** `flodea` prints its help and messages in the same language as the app. `flodea topics` is the English name for `flodea things` (both work).
  命令行跟着 App 的语言说话；`flodea topics` 是 `flodea things` 的英文叫法，两个都能用。
- **English Claude Code skill.** Settings installs the skill in the language you're using at the time. An existing skill is still never replaced.
  Claude Code 的 skill 有了英文版，设置里按当时的界面语言装；已有的照旧不覆盖。

### Changed

- **Folder names follow your language when they're first created.** A new English data folder gets `Inbox` for notes without a topic and `_attachments` for images. Folders that already exist keep their names: if you've been using Flodea in Chinese, `未分组` and `_附件` keep working in English, and no second folder is created. Switching languages never renames or moves anything; the Inbox is shown in your current language either way, and the command line accepts `Inbox` and `未分组` alike.
  特殊目录按第一次建它时的语言起名：英文新用户是 `Inbox` 和 `_attachments`。已有的照旧用：中文用户换成英文后，`未分组` 和 `_附件` 照常工作，不会另建一份；换语言不改名、不搬文件。界面上未分组一律按当前语言显示，命令行两个名字都认。
- A link to a note that has no text (only images) now reads "A note" in English instead of "一条记录".
  引用一条只有图片的条目时，英文界面里显示的字是「A note」。

## 1.2.0 · 2026-11-15

### Added

- **An app icon.** Flodea used to show a blank icon in Finder and Launchpad. The new one is a single ink stroke that flows up to a pine-green cursor, on paper, in the same colors as the app. It comes in the system's layered format, so macOS adds its glass effects and you get the dark, clear and tinted variants as well.
  应用图标：之前在访达和启动台里是空白。新图标是纸色底上一道墨线停在松绿的光标前，和界面同一套颜色；用系统的分层格式，深色、透明、着色外观都有。
- The icon also appears next to the version in **Settings → About**, and next to the name on the first page of the first-run guide.
  设置的「关于」里版本号旁边、首次引导第一页的名字旁边，也放了这个图标。

### Changed

- Building from source now needs the full Xcode app, not just the Command Line Tools: packaging compiles the icon with Xcode's `actool` and stops with an error if it can't.
  从源码构建需要完整的 Xcode（只装命令行工具不够）：打包时用 Xcode 的 `actool` 编译图标，编不出来会报错停下。
- The development copy, Flodea Dev, has the same icon on a dark green background, so you can tell the two apart at a glance.
  开发版 Flodea Dev 用同一个图标、深松绿底，一眼分得出哪份是开发版。

## 1.1.1 · 2026-11-15

No changes to the app itself. This release only matters if you build from source.
App 本身没有变化，只和从源码构建有关。

### Changed

- `scripts/build.sh` now installs a separate development copy, **Flodea Dev**, to `~/Applications/`, with its own data folder, log, preferences, `flodea-dev` command and default shortcuts (⌃⇧⌘I / ⌃⇧⌘0). It no longer touches `/Applications/Flodea.app`.
  `scripts/build.sh` 改装开发版 Flodea Dev（`~/Applications/`），数据目录、日志、偏好、命令行 `flodea-dev`、默认快捷键（⌃⇧⌘I / ⌃⇧⌘0）都是它自己的，不再动 `/Applications/Flodea.app`。
- To build and install the regular Flodea, run `scripts/release.sh` and then the new `scripts/install-release.sh`.
  要从源码装正式版，先跑 `scripts/release.sh`，再跑新增的 `scripts/install-release.sh`。

## 1.1.0 · 2026-11-15

### Added

- **Choose where your data lives.** New installs keep data in `~/Documents/Flodea`. You can pick another folder during the first-run guide or later in Settings. Changing the folder only points Flodea somewhere else. Your entries are never moved or deleted.
  选择数据目录：新装默认 `~/Documents/Flodea`，可在首次引导或设置里换；换目录只换指向，不搬也不删条目。
- **Settings window** (menu bar icon → Settings…):
  设置窗口（菜单栏图标 →「设置…」）：
  - Data folder: see where it is, show it in Finder, change it.
    数据目录：查看路径、在访达中显示、更改。
  - Both global shortcuts can be changed. If a combination can't be used (no ⌘/⌥/⌃, ⌘ alone, the same as the other one, or taken by another app), Flodea says why. Reset to defaults is available.
    两个全局快捷键可改；不能用的组合会写明原因；可恢复默认。
  - Launch at login.
    开机启动。
  - One-click install of the `flodea` command line (to `~/.local/bin`, no admin password) and the bundled Claude Code skill (to `~/.claude/skills/flodea/`, never overwrites an existing one).
    一键安装命令行和随附的 Claude Code skill（已有的不覆盖）。
  - About: version number, and a way to see the guide again.
    关于：版本号、再看一遍引导。
- **First-run guide** in three steps: what Flodea is and where data goes, the Accessibility permission (what it's for and that Flodea works without it), and writing your first entry. It shows up once and can be skipped. People upgrading from 1.0.0 don't see it.
  首次引导，三步：这是什么与数据放哪 → 辅助功能（用途，不授权也能用）→ 记下第一条。只出现一次，可跳过；从 1.0.0 升级的不弹。

### Changed

- The menu, the panel's shortcut card and the guide always show the shortcuts you've actually set. If a shortcut couldn't be registered at launch, the menu tells you and links to Settings.
  菜单、浮窗的快捷键卡片和引导都显示你当前设的快捷键；启动时没注册上的，菜单里有提醒并可点去设置。
- Flodea no longer creates the data folder until you've chosen it (or first use it), so new users don't see a folder-access prompt before the guide.
  选好目录之前不再建数据目录，新用户不会在引导前先看到访问文件夹的系统提示。
- New users are asked for Accessibility permission in step two of the guide instead of at launch.
  新用户的辅助功能授权改在引导第二步询问，不在启动时弹。

## 1.0.0 · 2026-11-15

First release.
首个版本。

- **Capture from any app** with a global shortcut (⇧⌘I): write an idea, grab the selected text as an excerpt (formatting kept as Markdown, source app, window title and browser URL recorded), or both in one entry. Unfinished entries are kept as drafts.
  任意 App 里按 ⇧⌘I 记想法、抓选中的文字，或两者合成一条；保留格式并记下来源；没写完的留作草稿。
- **Things and tags:** every entry belongs to one thing (a folder), and `#word` in the text adds a tag.
  事与标签：每条归到一件事（一个文件夹），正文里的 `#词` 是标签。
- **Editor:** live Markdown styling, lists, bold, italic, code and highlight shortcuts, rich-text paste converted to Markdown, images, and `@` links to other entries.
  编辑器：边打边显示 Markdown 样式、列表、排版快捷键、粘贴转 Markdown、图片、`@` 引用另一条。
- **Floating panel** (⇧⌘0): show, hide or pin it. Search, filter by thing, tag, type, status and date, group and sort, and save filters as views. Edit entries, check them off, and delete them to the Trash.
  浮窗（⇧⌘0）：叫出、收起、钉住；搜索、筛选、分组、排序、固定入口；修改、勾掉、删到废纸篓。
- **Hand to AI:** copy entries (⌘C) or copy them as a numbered list (⌥⌘C), with image paths written out in full.
  交给 AI：复制或复制成编号列表，图片给完整路径。
- **`flodea` command line** and a **Claude Code skill**, so AI sessions can read entries and add one when asked.
  命令行 `flodea` 与 Claude Code skill：会话可读取条目，按要求放一条进来。
- **Local plain files:** one Markdown file per entry, readable in Finder or Obsidian. No network, no account.
  本地普通文件：一条一个 Markdown 文件；不联网、无账号。
