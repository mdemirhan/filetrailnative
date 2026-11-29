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

# 24-megapixel photos: Quick Look, ImageIO and a disk cache of the app's own (2026-11-29)

Measured again on the same Mac (M4 Max, 16 cores, 128 GB, macOS 27.2.1, the internal SSD) after the owner asked
whether a disk cache is worth it if ImageIO is faster, perhaps only for the small previews and not for the viewer.

## What was measured, and what wasn't

- **Files**: 24 MP photos (6000 × 4000), drawn with gradients, shapes and noise so they compress like photos, four of
  each written and then cloned (`clonefile`, so each has its own inode): JPEGs of 8.4 MB at 0.9 with a 160-pixel EXIF
  thumbnail; HEICs of 6.9 MB at 0.8 with a 432-pixel thumbnail of their own; DNGs of 56 MB written as a camera writes
  one (a 256-pixel thumbnail, a 16-bit RGGB sensor image and a full-size 7.6 MB JPEG preview), which Quick Look,
  ImageIO and Core Image's RAW filter all read. Folders of 2,000 of one kind; the viewer's case on 40.
- **The way the app asks**: a standalone program (not kept) asked Quick Look as `QuickLookThumbnailRenderer` does and
  ImageIO as the app does (`RawPreviewRenderer.decoded` for a RAW, `decodedImage` otherwise: from the image itself,
  at the size, upright, standard range), four at once, at 640 pixels a side, each picture's average colour then taken
  as the app takes it. "Screen" is the first 60 in, "all" the 2,000. Medians of three, behind the test lock.
- **Cold**: no `purge` (it needs root), so every first visit was of new clones, which the file cache has never held,
  and Quick Look's cache was emptied (`qlmanage -r cache`) before each of its first visits. Quick Look's agent stays
  running between the program's launches (it can't be restarted without killing it), so "relaunch" is the app's
  relaunch, not a restart of the Mac, and Quick Look may answer some of it from its agent's memory.
- **A disk cache of the app's own**: each picture ImageIO made was written to a folder as a JPEG or a HEIC at 0.8, and
  on the relaunch read back (`CGImageSourceCreateImageAtIndex`, decoded at once) from a clone of that folder, so from
  the disk and not the file cache.
- **Cut short** (the owner, 2026-11-29: the question needed far less than the three hours planned): 256 and 1024 pixels,
  `kCGImageSourceSubsampleFactor` on a set (on one file it changed nothing: ImageIO already decodes a JPEG or a HEIC at
  a fraction of its size when asked for a thumbnail), Quick Look's cache at 5,000 files, and the viewer's case were
  run once or not at all. Nothing on a card, nothing of a camera's own RAWs (none on this Mac).

## 2,000 pictures at 640 pixels: first visit / return in the same run / relaunch (screen; whole folder)

| | JPEG | HEIC | RAW (DNG) |
|---|---|---|---|
| Quick Look, first visit | 1.57 s; 52.2 s | 1.17 s; 37.7 s | 2.78 s; 91.0 s |
| Quick Look, return | 0.04 s; 33.5 s | 0.05 s; 31.3 s | 0.04 s; 58.0 s |
| Quick Look, relaunch | 1.30 s; 42.9 s | 1.21 s; 39.8 s | 2.26 s; 75.1 s |
| ImageIO, first visit | 0.82 s; 27.3 s | 1.09 s; 33.9 s | 0.67 s; 18.7 s |
| ImageIO, return (files in the file cache) | 0.65 s; 21.6 s | 1.14 s; 38.3 s | 0.56 s; 18.5 s |
| ImageIO, relaunch (files in the file cache) | 0.65 s; 21.7 s | 1.20 s; 38.4 s | 0.64 s; 18.5 s |
| ImageIO + JPEG cache, first visit (writing it) | 0.83 s; 27.4 s | 1.16 s; 34.2 s | 0.67 s; 19.2 s |
| JPEG cache read back, relaunch, cold | **0.045 s; 1.07 s** | **0.036 s; 1.03 s** | **0.042 s; 0.99 s** |
| ImageIO + HEIC cache, first visit (writing it) | 1.26 s; 41.6 s | 1.48 s; 47.8 s | 1.09 s; 32.8 s |
| HEIC cache read back, relaunch, cold | 0.145 s; 3.1 s | 0.146 s; 3.0 s | 0.137 s; 3.4 s |

The first picture took 50–60 ms from Quick Look and 55–120 ms from ImageIO (its first call starts the decoder), and
3 ms from either cache. ImageIO's RAW, from the sensor's data (`…FromImageAlways`), took what it took from the
JPEG preview (18.7 s): with a full-size preview in the file, ImageIO reads that either way.

- **Quick Look's cache held none of the 2,000 across a relaunch** (no picture of any kind in under 15 ms; the middle
  one 80–150 ms, as on a first visit), and on a return in the same run gave back the first screen at once and little
  of the rest. **Of 200 such JPEGs it held all 200**: the relaunch's screen in 35 ms, the folder in 0.21 s, against
  1.74 s and 5.4 s cold (one run). Between those two the limit wasn't looked for.
- **ImageIO is faster than Quick Look on a first visit at 24 MP**: twice as fast for JPEGs (it was a quarter faster at
  12 MP), four times for RAWs; about the same for HEICs, whose decoding is the cost both ways. It costs the same on
  every later visit, a little less once the file cache holds the files.
- **The cache of the app's own as JPEG**: writing added 1.1 ms a picture (under 1% of a first visit) and read back
  15 to 30 times sooner than either source made one (0.5 ms a picture, four at once), sooner too than Quick Look's own
  cache on the 200 (35 ms a screen; 0.08–0.16 s at 12 MP in the earlier run). **As HEIC** it was half the size but
  cost 23–29 ms a picture to write (half again on a first visit) and three times as long to read: not worth it.
- **Disk**: at 640 pixels, 40 kB a picture as JPEG at 0.8 (**40 MB per 1,000**; 78–82 MB for 2,000), 21–24 kB as HEIC.
  At 256 pixels about a sixth of that would be expected, at 1024 about two and a half times (not measured).

## CPU and memory, 2,000 pictures at 640

| | CPU, the app's process | CPU, Quick Look's agent and its image extension | Peak memory |
|---|---|---|---|
| Quick Look | 1.5 s | 96 s JPEG, 64 s HEIC, 86 s RAW | the app 12 MB; Quick Look's processes rose from about 280 MB to 820 MB |
| ImageIO | 93 s JPEG, 51 s HEIC, 16 s RAW | none | the app 29 MB JPEG, 39 MB HEIC, 105 MB RAW |
| JPEG cache read back | 1.5–1.7 s | none | the app 10 MB |

The work moves into the app's process with ImageIO, at about the CPU Quick Look spends (less for HEIC, a fifth for
RAWs), and without the half a gigabyte Quick Look's processes take while they make pictures four at once.

## The viewer's case: 40 pictures at 2560 pixels, one at a time, cold (one run)

| A picture each | JPEG | HEIC | RAW (DNG) |
|---|---|---|---|
| ImageIO (a RAW's own JPEG) | 67 ms | 63 ms | 82 ms |
| Core Image's RAW filter at that size | | | 172 ms (peak 920 MB) |
| Quick Look at 2560 (it gave all 40, 4.4 MP each) | 129 ms | 54 ms | 114 ms |
| Writing a JPEG cache at 0.8 adds | 15 ms | 7 ms | 16 ms |
| That cache read back, cold | 15 ms | 15 ms | 18 ms |
| Its size | 534 kB | 457 kB | 536 kB |

## What is recommended

**The Previews view: ImageIO for every picture it reads, with a disk cache of the app's own, as JPEG.**

- ImageIO answers the first visit sooner than Quick Look for JPEGs and RAWs and as soon for HEICs, but it never answers
  a return sooner than it did the first time: 0.65–1.2 s a screen and 18–38 s a folder of 2,000, every time. Quick
  Look's cache answers a return at once only for a folder of a few hundred, and held none of 2,000. A cache of the
  app's own answered every return, of any size, in 40 ms a screen and about a second a folder, after a relaunch, for
  1.1 ms a picture on the first visit. So "ImageIO is faster, so no disk cache" does not hold: ImageIO's speed is
  the first visit's, and the cache is what makes the second one fast.
- **Without a cache of the app's own**, the best split is the one built plus JPEGs: ImageIO for RAWs and JPEGs (twice
  and four times as fast on a first visit, a loss only on a return to a folder of a few hundred), Quick Look for HEICs
  (a tie on a first visit, ten to thirty times as fast on such a return). That costs nothing in code but a line in
  `RawPreviewRenderer.readable`.
- **The cache**: in `~/Library/Caches/<the app's id>/Previews` (nothing written into the folders, so it works for disks
  and shares that can't be written; the system may empty it when space is short), one JPEG at 0.8 a file and size
  step, named by the file's volume and file ID and holding its version (modification time and size), so a file
  changed is a miss and its old picture ages out. Read before ImageIO is asked; written after, off the queue that
  makes the screen's pictures. **A limit of 1 GB** (about 25,000 pictures at 640, 40 MB per 1,000; at 256 pixels
  several times as many), **least recently read first**, trimmed to 80% in the background at launch and when a write
  takes it past the limit. Files in iCloud only, and every file that isn't a picture, stay with Quick Look as now.
  In code: about 300 to 400 lines and their tests (the store, its key, the trim, the reads and writes around the
  renderer, a Settings line to empty it), and a decision to record. The memory cache stays as it is.
- **Quick Look's own cache** is left alone: it still serves every kind that isn't a picture, and the app can neither
  size nor empty it but by emptying everyone's.

**The viewer: ImageIO as now, memory only, no disk cache.** At the screen's size a picture is decoded in 60–80 ms
(a RAW's own JPEG too), which the next picture read ahead hides; a cache would save about 50 ms a picture for half a
megabyte each (500 MB per 1,000 pictures seen), twelve times the Previews view's. Quick Look is no better there (54 to
129 ms). Only a RAW's own rendering (170 ms, 900 MB at its peak) is slow, and it already comes after the camera's JPEG
is on screen.

## The owner's camera RAWs, 2026-11-29

A quick sample of the RAWs on this Mac, read only: two files from each camera and era (14 in all), each read once,
behind the test lock, in an optimized build. ImageIO at 640 and 2560 px (the embedded picture where it is large
enough), Quick Look's thumbnail at 640 px, and a Core Image RAW render at 2560 px.

| Camera | MP | MB | Embedded pictures | ImageIO 640 | ImageIO 2560 | Quick Look 640 | RAW at 2560 |
|---|---|---|---|---|---|---|---|
| Sony a9 (ARW, 2019) | 24 | 25 | 1616×1080, 160×120 | 15–57 ms | 13 ms | 25–89 ms | 166–196 ms |
| Sony a1 (ARW, 2025–26) | 50 | 66–75 | 1616×1080, 160×120 | 15–19 ms | 10–15 ms | 23–29 ms | 477–612 ms |
| Nikon D810 (NEF, 2015) | 36 | 42–44 | full size, 1620×1080, 640×424 | 27–30 ms | 146–154 ms | 43–101 ms | 135–137 ms |
| Nikon D850 (NEF, 2018) | 45 | 54–55 | full size, 1620×1080, 640×424 | 29–30 ms | 77 ms | 45–99 ms | 172–177 ms |
| iPhone 16 Pro Max (ProRAW DNG, 2025) | 12 | 13–16 | full size | 18–19 ms | 76 ms | 35–37 ms | 226–229 ms |
| Converted DNGs (RX100, D800, 2013) | 20–36 | 7–10 | 1024×683, 256×171 | 10–11 ms | 8 ms | 20–23 ms | 123–148 ms |

- **Sony's RAWs keep only a 1616 × 1080 JPEG**, whatever the sensor: plenty for every Previews size (the largest asks
  1024 px), but soft in the viewer on a large screen until the RAW is rendered, which takes about half a second for
  the a1's 50 MP. So rendering the next file's RAW ahead, in Standard as in More, matters most for these files.
  ImageIO's 2560 px answer for them (13 ms) is the 1616 px JPEG, not larger.
- **Nikon's and the iPhone's keep a full-size JPEG**: the viewer's first picture is already sharp, and its 2560 px
  version takes 77–154 ms to decode, which reading ahead hides.
- **Converted DNGs with 1024 px previews** are rendered from their sensor data at the largest Previews sizes (120–150 ms
  each); the disk cache saves that on every return.
- Quick Look took 23–101 ms where ImageIO took 10–30 ms for a 640 px preview, as the synthetic sets found.
- The render's memory reached about 0.5 GB for one 50 MP file; renders run one at a time.

## What was built, measured in the app, 2026-11-29

Every picture by ImageIO with the disk cache (`docs/decisions/views.md`, "Previews"), measured by `scripts/stalls.sh
--views previews --runs 1 --cold` on 2,000 clones of eight 24 MP JPEGs (11 MB each, each clone its own inode) at
64 pt in Rows (256 pixels), one run each, behind the test lock. "Relaunch" is the scenario's first entry, a new process
after the launch into the folder; "return" is going back into it in the same run. The launch itself never told of all
its previews in before it quit, before or after.

| | Previews in, relaunch | Return | Scroll, frames late | Flick, frames late |
|---|---|---|---|---|
| Before: RAWs by ImageIO, the rest by Quick Look | 3.92 s | 51 ms | 8% | 3% |
| ImageIO, no disk cache (it couldn't be written) | 2.57 s | 57 ms | 2% | 2% |
| ImageIO, the cache filled by the launch before it | 2.52 s | 48 ms | 2% | 2% |
| ImageIO, the cache filled by an earlier run | **0.24 s** | 53 ms | 2% | 2% |
| The same, before the pictures were made in the screen's colour space | 0.26 s | 53 ms | 18% | 15% |

- The launch of 6 s fills the cache with only part of what the first entry asks (it hadn't all of its own in either),
  so its relaunch reads most pictures from ImageIO again; once a visit has run its course, a relaunch is 16 times as
  soon as Quick Look's.
- Pictures left in their own colour space and byte order were converted by Core Animation on the main thread as they
  were drawn: with the cache answering at once, 18% of a slow scroll's frames were late. Drawn in the screen's space
  where they are made, 2%.
- The two-at-once decode gate halves ImageIO's speed on a first visit: 600 of these JPEGs decoded in a program of
  their own, clones never read, took 18.2 s two at once and 9.6 s four at once at 256 pixels (the first 60 in 1.85 s
  against 0.97 s), and 15.7 s against 7.9 s at 768. The record's first numbers above were four at once.
- The cache: 937 entries, 60 MB at 256 pixels, about 65 kB a picture for these noisy test pictures (a photo compresses better).
