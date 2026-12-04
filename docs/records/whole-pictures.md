# Pictures made whole at their own pixels

What was measured on 2026-12-04 to decide when the viewer makes a picture whole at its own pixels rather than the part shown, and with what memory: the decision is in [decisions/views.md](../decisions/views.md) ("Pictures are made off the main thread at the screen's size"), the rules in `PictureWholeRules`.

Measured on an M4 Max with 128 GB, the files already in memory (no disk reads in the times), each way of making a picture in a process of its own, three runs, the middle time and the highest peak memory footprint less the process's own 7 MB.
The picture at the screen's size is for the built-in display, 3456 by 2234 pixels; the area at 100% is a pane of 3000 by 2000 pixels with a quarter more on each side, 4500 by 3000.

## RAWs

| File | Screen's size (as before, fitted) | Area at 100% (as before) | Whole | Whole, then the screen's size made from it | Kept | Peak: screen's size → whole and screen's size |
|---|---|---|---|---|---|---|
| 12 MP Nikon D700 DNG | 0.17 s | 0.17 s | 0.18 s | 0.19 s | 48 MB | 0.6 → 1.0 GB |
| 12 MP iPhone 16 Pro Max ProRAW | 0.30 s | 0.30 s | 0.32 s | 0.33 s | 48 MB | 0.7 → 1.3 GB |
| 20 MP Sony RX100 DNG | 0.20 s | 0.20 s | 0.21 s | 0.23 s | 79 MB | 0.7 → 1.0 GB |
| 21 MP Canon 5D Mark II DNG | 0.21 s | 0.20 s | 0.22 s | 0.24 s | 84 MB | 0.7 → 1.0 GB |
| 24 MP Nikon Z 6 NEF | 0.23 s | 0.23 s | 0.25 s | 0.28 s | 97 MB | 1.2 → 1.6 GB |
| 24 MP Sony A9 ARW | 0.24 s | 0.22 s | 0.27 s | 0.29 s | 96 MB | 0.6 → 1.4 GB |
| 36 MP Nikon D800 DNG | 0.23 s | 0.20 s | 0.26 s | 0.29 s | 144 MB | 1.1 → 1.2 GB |
| 36 MP Nikon D810 NEF | 0.21 s | 0.21 s | 0.25 s | 0.28 s | 144 MB | 0.8 → 1.1 GB |
| 45 MP Nikon D850 NEF | 0.25 s | 0.26 s | 0.41 s | 0.45 s | 181 MB | 1.1 → 3.4 GB |
| 50 MP Sony A1 ARW | 0.47 s | 0.35 s | 0.64 s | 0.68 s | 199 MB | 1.0 → 2.6 GB |

Most of a RAW's rendering is reading and demosaicing its data, whatever size comes out: whole, it took 0.02 to 0.07 s more than at the screen's size up to 36 MP, 0.2 s at 45 and 50 MP.
An area at 100% took as long as the picture at the screen's size up to 36 MP; at 50 MP it took 0.35 s against 0.64 s whole, so an area goes first only for a large RAW zoomed in.
At 30% of a 50 MP picture the area (79% by 79% of it at 0.71 of its pixels) took 0.51 s, the whole at 0.71 of its pixels 0.57 s and the whole 0.65 s.
What decides is the memory a large RAW takes while it renders whole: 2.1 to 3.4 GB at 45 to 50 MP, so on a Mac of less than 16 GB such a RAW has areas made.

## JPEGs, HEICs and a TIFF

| File | Screen's size (ImageIO) | Whole, Core Image reading the file | Whole by ImageIO, drawn into Display P3 | Whole, ImageIO's decoding handed to Core Image | Kept |
|---|---|---|---|---|---|
| 12 MP Pixel 3 JPEG | 0.07 s | 0.03 s | 0.09 s | 0.02 s | 48 MB |
| 16 MP Sony NEX-5N JPEG | 0.08 s | 0.03 s | 0.10 s | 0.03 s | 64 MB |
| 30 MP Canon 5D Mark IV JPEG (turned) | 0.08 s | 0.06 s | 0.30 s | 0.05 s | 120 MB |
| 36 MP Nikon D800 JPEG | 0.08 s | 0.07 s | 0.19 s | 0.06 s | 144 MB |
| 50 MP Sony A1 JPEG exported by Capture One | 0.11 s | **2.51 s** | 0.29 s | **0.29 s** | 199 MB |
| 12 MP iPhone 17 Pro Max HEIC | 0.08 s | 0.07 s | 0.15 s | 0.07 s | 48 MB |
| 24 MP iPhone 17 Pro Max HEIC | 0.09 s | 0.08 s | 0.15 s | 0.07 s | 97 MB |
| 41 MP iPhone 17 Pro Max panorama HEIC | 0.11 s | 0.08 s | 0.18 s | 0.27 s | 162 MB |
| 36 MP Nikon D800E TIFF | 0.27 s | 0.19 s | 0.25 s | 0.18 s | 144 MB |

The slow JPEGs are those saved without chroma subsampling (4:4:4, as an export at the highest quality is): saved so, Core Image read 5400 by 8100 in 0.15 s and 5600 by 8400 in 1.3 s, 7000 by 10500 in 2.3 s; JPEGs subsampled as cameras save them read fast at 81 MP too.
Handed ImageIO's decoding instead, the same took 0.6 and 0.95 s, the 50 MP export 0.29 s, and every other JPEG as fast as before, so a JPEG is now read that way; HEICs and TIFFs are still read by Core Image itself, as fast or faster for them (the panorama 0.08 s against 0.27 s).
An area of 4500 by 3000 of a JPEG of 144 MP took 0.10 s and 0.5 GB so, against 0.36 s and 0.35 GB.

## Drawing a whole

Drawn by Core Animation off screen as the viewer draws a picture (its smaller copies made for zooming out), a pane of 3000 by 2000 pixels panned for 120 frames:

| What is drawn | First frame | Each frame panning |
|---|---|---|
| An area of 3750 by 2700 at 100% | 0.2 to 13 ms | 0.2 ms |
| A 50 MP whole at 100% | 0.3 to 2 ms | 0.2 ms |
| A 50 MP whole at 60% | 4 to 28 ms (its smaller copies made) | 0.6 to 0.8 ms |
| A 50 MP whole at 35% | 8 to 10 ms | 1.1 ms |

A whole drawn smaller needs no other rendering. It is handed to the screen only once the view is still and then stays drawn, fitted too, so the first-frame cost above (its smaller copies made) falls on a frame where nothing moves, and the next zoom shows it at once.
