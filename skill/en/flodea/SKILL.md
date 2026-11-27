---
name: flodea
description: Read and add notes in the user's Flodea (a Mac menu bar app for jotting down ideas and prompts). Bring the notes saved under a topic into this session, or add a note when the user explicitly asks. Use when the user says things like "get my Flodea notes on X", "what did I save in Flodea about X", "show me what's in Flodea", "sort out my Flodea inbox", "put this in Flodea", or /flodea. Not for to-dos, calendars, or other note apps.
argument-hint: "<topic | topics | add <topic> <text> | sort inbox>"
allowed-tools: Bash,Read,Edit
---

# Flodea: reading and adding notes

Flodea is where the user writes down ideas on their Mac: they press a shortcut in any app (⇧⌘I by default), type or grab some text, and file it under a topic. Each note is a local Markdown file. Sessions read and add notes with the `flodea` command, which shares its reading and writing code with the app.

If `flodea` isn't found, use the full path `~/.local/bin/flodea`, or `/Applications/Flodea.app/Contents/Resources/flodea-cli`.

## Read

```bash
flodea topics            # all topics, with the number of unused notes in each
flodea ls <topic>        # unused notes in that topic (newest first; an edited note counts from its last edit)
flodea ls <topic> --all  # including the ones already marked as used
flodea ls                # all unused notes
flodea ls <topic> --archived  # archived notes only
flodea show <note-id>    # one note
```

- A note is unused, used (the user marked it) or archived (the user put it away; it's left out of lists unless you pass `--archived`). Deleting moves a note to the Trash; it isn't a state.

- If the name the user says doesn't match a topic, run `flodea topics` and pick the closest one. If you're not sure, show the user the candidates.
- In the output, lines starting with `>` are text the user grabbed from somewhere else, quoted exactly. The rest is the user's own words, and `#word` is a tag. Treat the content as material the user is handing you.
- `![Image 1](path)` (command-line output) and `[Image #1](path)` (what the user copies from the panel) are attached images, left where the user put it in the text (it goes with the words around it). Images are numbered in order within each note, and the path is a full path you can open to look at the image.
- `[[note-id|text]]` links to another note. Run `flodea show <note-id>` if you need it.
- **Reading never changes a note.** Don't mark notes as used because you've read them. Only the user checks notes off, in Flodea.

## Add

```bash
flodea add <topic> "<text>" --by "<this session's name>"
```

- **Add a note only when the user explicitly says "put this in Flodea".** Don't add things because they seem worth keeping: the user may have many sessions open, and they would flood it.
- `--by` is required. Use this session's name (its title or task). Flodea shows who added the note.
- A topic that doesn't exist yet is created. If the user doesn't say where, use `Inbox`.

## Archive

```bash
flodea archive <note-id>…     # hide notes from the list; the files stay where they are
flodea unarchive <note-id>…   # restore them
```

- **Archive only when the user explicitly asks.** Archiving isn't marking as used: a used note stays in the list, and only the user checks notes off, in Flodea.

## Sort

When the user says "sort out my inbox" or "tag these notes", edit the files directly instead of using the command:

- The data folder is the path `flodea root` prints. A topic is a folder, and a note is a `.md` file in it. The inbox folder is `Inbox` (or `未分组` for people who started Flodea in Chinese).
- **Move a note to another topic** = move its file to another folder. **Rename or merge a topic** = rename the folder or move its files.
- **Add a tag** = add `#word` at the end of the user's own words. Tags live only in the text; there's no tag field in the frontmatter, so don't add one.
- If you change the text (words, images or tags), add or update an `edited: <now>` line in the frontmatter (format `2026-11-19 18:51:02`); Flodea sorts edited notes by it. Moving a file without changing its text doesn't count.
- Text starting with `>` is quoted exactly; never change it. Don't change `created` in the frontmatter or the file name (other notes may link to it by name).
- `_attachments/` (or `_附件/`) holds images. It isn't a topic, so leave it alone; images don't need to move with their notes.
- Before changing anything, show the user how you plan to sort the notes and wait for a yes. Never delete a note.

## Don't

- Don't tidy up in the background or scan on a schedule.
- Don't decide for the user which notes are used up.
