# Previews by kind of file: what was measured (2026-11-28)

Asked by the owner: many previews of documents and code look the same, a page of grey lines, so is a preview worth making for every kind?
Measured on an M4 Max (16 cores, 128 GB) in the owner's packed folders (`~/z-test-tmp`), in the Icons view, maximized, from a switch in an optimized build with `DEBUG` defined (`FT_EXP_PREVIEW_KINDS`, on the branch `claude/preview-kinds-exp`, never landed).
Medians of three runs by turns.
"Cold": Quick Look's cache emptied first (`qlmanage -r cache`).
The previews are those of the first screen and the page ahead, after going into the folder.

## Every kind against pictures only

"Pictures only" is pictures, movies, PDFs and presentations.

| Folder, size | Cold: previews in | Previews asked | Quick Look's CPU | Warm: previews in | The app's memory |
|---|---|---|---|---|---|
| 1000, 32 pt | 2.23 → 1.18 s | 350 → 133 | 6.1 → 2.4 s | 0.32 → 0.30 s | 211 → 206 MB |
| 1000, 64 pt | 1.56 → 0.51 s | 188 → 57 | 3.4 → 1.0 s | 0.26 → 0.23 s | 213 → 204 MB |
| 10000, 32 pt | 2.31 → 0.41 s | 255 → 45 | 3.8 → 0.4 s | 0.33 → 0.31 s | 213 → 208 MB |
| 10000, 64 pt | 0.72 → 0.32 s | 87 → 14 | 1.4 → 0.2 s | 0.25 → 0.23 s | 213 → 209 MB |

- The gain is Quick Look's: its CPU, and the time its queue takes.
  The app's own CPU and memory barely move on going in; the memory would show after a whole folder is scrolled, as the pictures not made aren't kept.
- A kind turned off is never asked of Quick Look: its files show their kind's icon, drawn once for each extension.

## What Quick Look gives each kind (every kind on, cold)

| Kind | Answers | With a picture |
|---|---|---|
| Pictures, PDFs, Presentations, Spreadsheets, Music, the code macOS knows | 1,330 | 100% |
| Documents and text (`txt`, `json`, `md`, `docx`, `pages`, `rtf`, `html`, `log`, `csv`…) | 503 | 85% |
| Movies | 66 | 82% |
| Code macOS doesn't know (`rs`, `go`, `kt`, `cs`, `scss`, `graphql`, `vim`…) and files without an extension | 597 | 4% |
| Archives, disk images | 57 | 0% |

The folders are generated, and some files are stand-ins (their `css` and `yml` got no picture where real ones would).

## The folders by kind

By Group By Kind's grouping, about a quarter of each folder is "Other", most of it code macOS has no type for, and `.ts` (TypeScript there) is taken for a video stream; hence the app's own lists of code and text extensions.

| Folder | Pictures | Code (macOS) | Documents and text | Other | Movies | PDFs | Music | The rest |
|---|---|---|---|---|---|---|---|---|
| 1000-files | 223 | 169 | 152 | 236 | 48 | 41 | 41 | 90 |
| 10000-files | 2,306 | 1,719 | 1,525 | 2,454 | 356 | 450 | 374 | 816 |

## Chosen

A switch for each kind in Settings → Previews, every kind on at first as in Finder (`docs/decisions/views.md`).
