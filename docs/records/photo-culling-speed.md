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

## The folder without sidecars, after it all (main from before the plan against main after)

`main` at a5ae3425 (the plan written, nothing of it built) three runs, then `main` at 4e2f3d21 two, Previews 64 pt in Rows and Icons 32 pt, the folder of 5,000 ARWs with no sidecar.

| Folder without sidecars | Before (3 runs) | After, each run |
|---|---|---|
| Previews: launch, busy | 778–853 ms | 869, 769 ms |
| Previews: first entry, busy | 205–212 ms | 230, 213 ms |
| Previews: flick down, median frame | 24.3–31.2 ms | 23.9, 23.6 ms |
| Previews: going back in, busy | 101–129 ms | 101, 90 ms |
| Previews: filter key, busy, average | 96–102 ms | 105, 103 ms |
| Icons: first entry, busy | 181–187 ms | 184, 186 ms |
| Icons: flick down, median frame | 19.3–24.4 ms | 19.0, 18.6 ms |
| Icons: filter cleared, busy | 83–101 ms | 111, 110 ms |

- Every step is within what one build's own runs differ by (the launch's biggest block went from 211 to 370 ms between two runs of the same build), but for the Icons view's filter cleared, about 10 ms more in both runs.
- Looking for it found the Icons view's pictures of RAWs looking for four sidecar names on disk beside each RAW, twice a picture, off the main thread: nothing to the main thread here, a trip each on a network share. The folder's listing now says which pictures have an XMP sidecar, and the others aren't looked beside (`ListedXMPSidecars`), so a folder without sidecars asks the disk for nothing more than before the plan.

## Not measured

- A folder on a network share, and a sidecar rewritten by Lightroom while the folder shows (the redraw of one picture is covered by `RatingFilterTests`, not timed).
- Searches over a library with sidecars: the walk's notes of each folder are a few names, kept by the thread listing it; the pane's pairing of the results is cached by folder between polls.
