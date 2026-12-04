# Culling photos: what the stars and the sidecars cost (2026-12-04)

The plan in `docs/plans/photo-culling.md` reads each picture's XMP, its own and its sidecars', for the stars, the Rating filter and the turn a sidecar gives a RAW, and draws the stars on the pictures.
Measured with `scripts/stalls.sh --views previews` (the Previews view at 64 pt in Rows, maximized, medians of three runs) on an M4 Max (16 cores, 128 GB), `main` at 89690a31 against the branch, each run in a checkout of its own, nothing else built or run meanwhile.
Two folders of 5,000 copies of a 24 MP Sony ARW: one with an XMP sidecar beside each (Lightroom's, with a rating), one without.

## What was found

The first pair of runs (main first, then the branch) and a second in the other order agreed: in the folder with sidecars the branch was 10 to 20% slower going back into the folder, Forward, filtering and flicking; the folder without sidecars was within noise.
A sample of the main thread through the same scenario in both builds put most of the difference on one line: the stars' badge measured its text (`NSString.size(withAttributes:)`) at every layout of every item, about 390 of 23,000 samples.
Its eleven texts (one to five stars, "★1" to "★5", ✕) are now measured once, and the format badge's too.

## After the fix (the branch first, then main)

| Folder with sidecars | Branch | Main | Branch against main |
|---|---|---|---|
| First entry: busy | 203 ms | 186 ms | +9% |
| First entry: previews in | 1,252 ms | 1,244 ms | +1% |
| Flick down: median frame | 24.9 ms | 23.8 ms | +5% |
| Going back in: busy | 679 ms | 654 ms | +4% |
| Forward: busy | 690 ms | 653 ms | +6% |
| Filter key: busy, average | 628 ms | 579 ms | +8% |
| Filter cleared: busy | 655 ms | 637 ms | +3% |

- The folder without sidecars (first pair, before the fix, which touches only pictures with stars): every step within 6% either way, but for the launch's biggest block (222 → 291 ms), which the folder with sidecars doesn't show.
- What is left, 3 to 9%, is within what the script says a Mac's numbers move by between runs (10 to 20%); where it is real it is the facts of each picture stamped with its sidecars and the stars drawn on the pictures that have them.
- The XMP of a picture is read with its header, off the main thread: reading a real ARW's header took 2.08 ms with or without it, a JPEG's 0.1 ms.

## Not measured

- A folder on a network share, and a sidecar rewritten by Lightroom while the folder shows (the redraw of one picture is covered by `RatingFilterTests`, not timed).
- Searches over a library with sidecars: the walk's notes of each folder are a few names, kept by the thread listing it; the pane's pairing of the results is cached by folder between polls.
