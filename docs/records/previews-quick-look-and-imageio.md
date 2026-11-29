# Quick Look against ImageIO for the Previews view's pictures (2026-11-29)

Measured on an M4 Max (16 cores, 128 GB, macOS 27.2.1), on the startup disk (its internal SSD), as
`docs/plans/previews-and-viewer.md` ("Speed") asks before the Previews view's pictures change hands. What was built is
at the end.

## What was measured, and what wasn't

- **No card**: none was at hand, so nothing was measured on one. A card reads at a tenth of the SSD's speed or less,
  which favors whatever reads fewer bytes: a RAW's own JPEG, which both ways read here, over its sensor's data.
- **No camera's RAWs**: none were on this Mac. In their place, 2,000 DNGs written as a camera writes one
  (29 MB each: a 4032 × 3024 JPEG preview in the first directory, a 4000 × 3000 16-bit Bayer image under it), which
  Quick Look and ImageIO both take for a RAW. A CR3, a NEF or an ARW holds such a JPEG too, often smaller; it should be
  run again on a card of a camera's files.
- **JPEGs and HEICs**: 2,000 photos of a phone's size (4032 × 3024; the JPEGs 5.4 MB, the HEICs 4.4 MB), half of each.
- The files are clones of a few (`cp -c`): each has its own inode, so neither Quick Look nor the file cache takes one
  for another.
- Each picture is asked for at 640 pixels a side, what Rows asks at its default 160 pt on a Retina screen (twice the
  size), and four at once, as the Previews view's queue asks; sixteen at once changed nothing of Quick Look's times and
  little of ImageIO's.
- Timed in a test process of its own for each case (a throwaway test, not kept), the way the app asks: Quick Look by
  `QuickLookThumbnailRenderer`, ImageIO by `CGImageSourceCreateThumbnailAtIndex` at the size, upright, kept at 8 bits.
  "First" is the first picture in, "screen" the first 60 (a screen at 160 pt), "all" the 2,000. Medians of three runs,
  their spread in brackets where it was more than a few percent.
- **First visit**: Quick Look's cache emptied (`qlmanage -r cache`). **Return in the run**: the same again in the same
  process, as after the app's memory cache let the folder go. **Relaunch**: a new process, Quick Look's cache as the
  first visit left it. ImageIO keeps nothing, so its three differ by the file cache and the process's start only.

## 2,000 RAWs

| | First visit: first / screen / all | Return in the run | Relaunch |
|---|---|---|---|
| Quick Look | 173 ms / 1.08 s / 31.9 s | 59 ms / 0.14 s / 25.7 s | 130 ms / 1.04 s / 31.7 s |
| ImageIO, from the sensor's data | 219 ms / 0.83 s / 21.4 s | 30 ms / 0.64 s / 21.0 s | 221 ms / 0.76 s / 18.4 s (16 at once) |
| ImageIO, from the RAW's own JPEG | 152 ms / 0.51 s / 12.7 s | 21 ms / 0.38 s / 12.6 s | 159 ms / 0.48 s / 12.6 s (16 at once) |

## 2,000 JPEGs and HEICs

| | First visit: first / screen / all | Return in the run | Relaunch |
|---|---|---|---|
| Quick Look | 91 ms / 1.02 s / 32.1 s | 1 ms / 0.07 s / 25.6 s | 90 ms / 1.00 s / 32.0 s |
| ImageIO | 76 ms / 0.75 s / 22.6 s | 31 ms / 0.69 s / 22.6 s | 78 ms / 0.75 s / 21.1 s (16 at once) |

## Quick Look's cache, by how much it is asked to hold

Of 2,000 pictures at 640 pixels, Quick Look's cache gave a return in the same run only the last few hundred (the first
screen at once, the folder in 25 s against 32 s), and after a relaunch nothing: the first screen took as long as on a
first visit. Of 200 (new clones, so never seen), cold, then two relaunches, at each size:

| Size asked | RAWs: cold screen / all | relaunch | JPEGs and HEICs: cold | relaunch |
|---|---|---|---|---|
| 128 | 1.09 s / 3.4 s | 0.14 s / 0.18 s | 1.08 s / 3.5 s | 0.06 s / 0.09 s |
| 256 | 0.91 s / 2.8 s | 0.15 s / 0.19 s | 0.93 s / 3.0 s | 0.06 s / 0.10 s |
| 512 | 1.04 s / 3.2 s | 0.15 s / 0.27 s | 0.97 s / 3.2 s | 0.07 s / 0.19 s |
| 640 | 1.06 s / 3.3 s | 0.16 s / 0.35 s | 0.98 s / 3.2 s | 0.08 s / 0.26 s |
| 1024 | 1.50 s / 4.7 s | 0.21 s / 1.3 s, then 1.08 s / 1.9 s | 1.09 s / 3.6 s | 0.13 s / 1.1 s, then 0.77 s / 1.6 s |

ImageIO on the same 200, the same at every visit: RAWs from their own JPEGs 0.50 s / 1.4 s at 256 and 640, 0.6 s /
1.7 s at 1024; JPEGs and HEICs 0.72–0.76 s / 2.2–2.4 s at 256 and 640, 0.60 s / 1.8 s at 1024.

So Quick Look's cache on disk holds a folder of a few hundred at these sizes, and gives it back five to ten times
sooner than either way makes it; a folder of 2,000, or one seen after much else, it no longer holds. At 1024 it held
part of 200 and lost it on the second relaunch.

## The main thread (`scripts/stalls.sh --cold`, which now measures the Previews view)

The Previews view at 64 pt in Rows, maximized, cold, medians of three; the Icons view at 32 pt on the same folder for
comparison. The main thread's numbers moved within their spread when the RAWs changed hands: the pictures are made off
it either way.

| | Previews, RAWs, Quick Look | Previews, RAWs, ImageIO (built) | Previews, JPEGs and HEICs | Icons 32 pt, JPEGs and HEICs |
|---|---|---|---|---|
| Launch into the folder: busy / biggest block | 839 / 284 ms | 834 / 216 ms | 916 / 284 ms | 780 / 304 ms |
| Going in: busy / biggest block | 234 / 85 ms | 231 / 110 ms | 268 / 125 ms | 176 / 93 ms |
| The screen's previews in | 5.7 s | 3.1 s | 6.6 s | 6.3 s |
| Scroll: median frame, late | 1.1 ms, 10% | 1.1 ms, 10% | 1.3 ms, 36% | 1.3 ms, 26% |
| Flick: median frame, late | 18.6–19.1 ms, 79% | 17.1–17.3 ms, 79% | 22.4–23.0 ms, 79–82% | 20.1–20.9 ms, 76% |
| Back / Forward: biggest block | 33 / 119 ms | 38 / 119 ms | 33 / 133 ms | 34 / 77 ms |

A flick at 64 pt makes as many places a frame as the Icons view's at 32 pt does, and costs about what it costs there.

## What was chosen (2026-11-29)

- **A camera's RAW is read by ImageIO** in the Previews view (`RawPreviewRenderer`): from the JPEG it holds when that
  has nine tenths of the pixels across asked for, and from its sensor's data otherwise. ImageIO brought a screen in
  about twice as soon on a first visit and the folder 2.5 times as soon; Quick Look was quicker (0.16 s against 0.5 s)
  only on a return to a folder its cache still held. In the app the screen's previews came in 3.1 s instead of 5.7 s.
- **JPEGs, HEICs and every other file stay with Quick Look**: ImageIO gained a quarter on a first visit and lost about ten
  times over on a return Quick Look's cache held.
- Not mixed for one file: Quick Look can't be asked whether it holds a picture without being asked to make it, and a
  picture ImageIO made never goes into Quick Look's cache, so asking it first would cost a first visit without paying on
  the return. No disk cache of the app's own (the plan's last resort): Quick Look's already answers the returns where
  one would help.
- A RAW in iCloud only goes to Quick Look, which has the system's preview of it without downloading it.
- The Icons view, the Info panel and the filmstrip were not measured here and stay with Quick Look.
