# The app's caches: how many previews at once, how much kept, and what was built (2026-11-28)

Measured on an M4 Max (16 cores, 128 GB), in the owner's packed folders (`~/z-test-tmp`) in the Icons view, maximized,
from switches in an optimized build with `DEBUG` defined (`FT_EXP_ICON_LOADS`, `FT_EXP_ICON_ENTRIES`,
`FT_EXP_ICON_MB`; on the branch `claude/ql-loads`, never landed). Medians of three runs by turns unless said.
What was chosen and built is at the end, with the built policy measured against the one before.
"Cold": Quick Look's cache emptied first (`qlmanage -r cache`). Memory is the app's peak resident size.

## How many previews are asked of Quick Look at once (12 before, 16 now)

All previews of the screen and the page ahead in, after going into the folder at 32 pt:

| Folder | At once | Cold | Warm | Main thread busy | Memory |
|---|---|---|---|---|---|
| 1000 | 12 / 16 / 24 / 32 | 2.80 / 2.26 / 2.17 / 1.83 s | 0.37 / 0.34 / 0.39 / 0.39 s | 243–250 ms | 209–211 MB |
| 10000 | 12 / 16 / 24 / 32 | 2.73 / 2.67 / 2.48 / 2.38 s | 0.36 s each | 230–243 ms | 210–211 MB |

Scrolling 8,000 points half a second after going in, while the previews come: frames the same at every count (median
1.2–1.4 ms, 38–40% late), the slowest frame 1–2 ms longer at 32 than at 12.

Measured again with the CPU of Quick Look's own processes sampled (`com.apple.quicklook.ThumbnailsAgent` and the
`*ThumbnailExtension` processes that make each kind of preview), cold, medians of three:

| Folder, icon size | At once | Previews in | Quick Look's CPU, in all | Its peak, in cores | The app's CPU |
|---|---|---|---|---|---|
| 1000, 32 pt | 12 / 16 / 24 / 32 | 2.38 / 2.07 / 1.84 / 1.96 s | 6.3 / 5.6 / 5.7 / 5.9 s | 3.0–3.4 | 1.2 s |
| 10000, 32 pt | 12 / 16 / 24 / 32 | 2.45 / 2.40 / 2.36 / 2.28 s | 3.6–3.9 s | 1.5–1.7 | 3.4 s |
| 1000, 64 pt | 12 / 16 / 24 / 32 | 1.33 / 1.60 / 1.60 / 1.56 s | 3.2–3.3 s | 2.5–2.9 | 0.9 s |
| 10000, 64 pt | 12 / 16 / 24 / 32 | 0.72 / 0.70 / 0.68 / 0.67 s | 1.4 s | 0.9–1.2 | 2.6 s |

Quick Look limits itself: whatever is asked at once, its processes peak at about three cores and do the same work in
all; asking more keeps its queue full, no more. The gain is at 32 pt only (a fifth at most in `1000-files`, under a
tenth in `10000-files`, and 10 to 20% between runs); at 64 pt there is none, and 12 was the quickest. The owner
chose 16: up to a fifth sooner at 32 pt, no more CPU, and 12's lead at 64 pt within the spread of the runs.

## How many are kept (2,000 entries and 96 MB before)

A pass down the folder a step at a time, each step's previews let come, then back to the top: the previews asked of
Quick Look again there (each shows the icon first, then its preview). "Memory only" has no limit on the number.

| Folder, icon size | Policy | Kept (with a picture) | Their bytes | Asked again at the top | Back in | Memory |
|---|---|---|---|---|---|---|
| 10000, 32 pt | before | 2,000 (1,344) | 20 MB | 879 | 1.0 s | 392 MB |
| 10000, 32 pt | memory only, 96 MB / 256 MB / 1 GB | 9,732 (6,775) | 96 MB | 0 | — | 572–576 MB |
| 5000, 64 pt | before | 2,000 (1,384) | 79 MB | 238 | 0.27 s | 495 MB |
| 5000, 64 pt | memory only, 96 MB | 2,463 (1,673) | 96 MB | 238 | 0.30 s | 519 MB |
| 5000, 64 pt | memory only, 256 MB / 1 GB | 4,818 (3,378) | 190 MB | 0 | — | 714 MB |
| 5000, 128 pt | before, or memory only 96 MB | 643–654 (435–437) | 96 MB | 162 | 0.53–0.58 s | 560–564 MB |
| 5000, 128 pt | memory only, 256 MB | 1,655 (1,124) | 256 MB | 114 | 0.59 s | 884 MB |
| 5000, 128 pt | memory only, 1 GB | 3,932 (2,766) | 614 MB | 0 | — | 1,591 MB |

- About a third of the entries hold no picture (files Quick Look has no preview for), and counted toward the 2,000.
- The memory the app takes grows by about twice the previews' bytes as counted.

## What was chosen (the owner, 2026-11-28)

| Cache | Before | Now |
|---|---|---|
| Icons view previews | 2,000 entries, 96 MB | a sixty-fourth of the memory, 128–512 MB, pictures' bytes only |
| Answers of no preview | counted in the 2,000 | kept apart, 50,000 at most, the oldest out |
| Previews view previews | 500 entries, a sixteenth up to 1 GB | a thirty-second, 128 MB–1 GB, pictures only; still all let go 10 s after the last Previews pane |
| Icons drawn for the views | 48 MB | a five-hundred-and-twelfth, 48–128 MB |
| macOS's icons | 2,048 | 2,048, now relieved under pressure |
| Names fitted, their lines and widths | 60,000 each, emptied when full | 60,000 each, the oldest out |
| Compact List name widths | twice the folder or 10,000, emptied when full | the same, the oldest out |
| Open With's answers | 1,024 and 1,024, emptied when full | the same, the oldest out; not told of pressure (small, and off the main thread) |
| Previews asked of Quick Look at once | 12 | 16 |

When macOS says memory is short, one listener (`MemoryPressure`) tells every cache, and each lets go of its oldest
half; when very short, the caches of pictures let go of every picture and the others of half. No setting and no
time-outs: a share of the Mac follows the Mac, and memory is given back when macOS wants it. The Previews view's share
was halved on purpose; the drawn icons' floor was raised to the 48 MB every Mac had, so none keeps fewer.

## The built policy against the one before

The same stepped pass, by turns, in the built code (with a mark of what the store holds, never landed) against the
experiment build at its defaults, which are main's. Three runs of each at 32 pt, two at 64 pt; every run of a kind gave
the same counts. 128 pt and the cold and warm previews were not run again: the owner judged these enough, and how many
at once was measured above.

| Folder, icon size | Policy | Kept (with a picture) | Their bytes | Asked again at the top | Back in | Memory |
|---|---|---|---|---|---|---|
| 10000, 32 pt | before | 2,000 (1,344–1,350) | 19.7 MB | 463 / 879 / 463 | 0.23 / 0.93 / 0.23 s | 388 MB |
| 10000, 32 pt | now | 9,732 (6,775), the whole folder | 95.6 MB | 0 | — | 578 MB |
| 5000, 64 pt | before | 2,000 (1,384) | 79.1 MB | 238 | 0.26 s | 483–496 MB |
| 5000, 64 pt | now | 4,818 (3,378), the whole folder | 189.5 MB | 0 | — | 715 MB |

- How many the policy before asks again at the top moves with where the pass stands when it jumps back; the earlier
  runs above gave 879, these 463 twice and 879 once.
- On a 16 GB Mac the Icons view's budget is 256 MB: still the whole of `5000-files` at 64 pt. On an 8 GB Mac, 128 MB,
  about two thirds of it, more than the 79 MB before.
- One run at 32 pt ran beside a build; its counts and memory are those of the others.

## Memory pressure, simulated

`memory_pressure -S` needs root, so a switch in the measuring build (`FT_EXP_PRESSURE_AT`) told the app's listener a
warning and, ten seconds later, a critical one, after `5000-files` had been seen in the Icons view, the Compact List
and the Previews view (the Compact List's row from a second run, in `1000-files`, that ended in it: a Compact List is
told only while it is open):

| Cache | Warning | Critical |
|---|---|---|
| macOS's icons | 406 → 203 | 203 → 0 |
| Icons view previews | 2,015 → 1,003 entries, 19.5 → 9.8 MB | 1,003 → 170 (the answers of no preview, halved), 0 MB |
| Names fitted | 7,243 → 3,621 | 3,621 → 1,810 |
| Icons drawn | 778 → 104, 13.9 → 6.9 MB | 104 → 0 |
| Compact List name widths | 408 → 204 | 204 → 102 |

The Previews view's store held nothing to give back: run by a scenario, the view asks Quick Look for nothing, in main's
build as in this one. Its store is the Icons view's type, whose giving back the tests check.

