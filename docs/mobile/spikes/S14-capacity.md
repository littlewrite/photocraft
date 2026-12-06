# S14 — 20-layer 6000×4000 project capacity

Status: DONE for capacity; streaming a very large file into the import is still
open (S1-17).

## Question

The 705 MB PSD proved the PSD channel, but it was a single flat poster split
into 15 layers. Does a canvas-sized, 20-layer project stay usable on the mobile
runtime, and how much memory does a project whose tiles are all populated cost?

## Fixture

`/tmp/capacity-20l-6000x4000.pcraft` (not committed): 20 raster layers, each
6000×4000 with full-canvas visible content, banded gradients with per-layer
alpha, 2,280,361 bytes. It is generated, not a photo, because the point is the
canvas size and layer count; the tiles are real RGBA pixels, so decompressed
pixel memory is 20 × 24 MP × 4 B ≈ 1.9 GB.

The generator builds a `photocraft_doc::Document` and saves it with
`PcraftWriter::save_path`; it needs about 2.1 GB on the host and 2.1 s.

## Result

| Host | Open | First present | Later present | Memory |
|---|---|---|---|---|
| iPad simulator | 276 ms | 935 ms | 7 ms | ~245 MB steady, ~300 MB sampled peak |
| iPhone SE simulator | not timed | renders | | ~463 MB steady, 552 MB sampled peak |
| Android emulator (x86_64, software GPU) | 239 ms | 4,640 ms | not measured | 386 MB PSS, 223 MB native heap |

Both hosts render the layered gradients and report `6000×4000` in the top bar
(iPad OCR: `PhotoCraft 6000×4000 撤销 重做`). The first present is the
composite; it does not keep every decompressed tile resident, which is why a
1.9 GB document settles in a few hundred MB.

The Android first-present number is emulator CPU rasterization, not a phone
result; the Xiaomi pad run is still the reference for Adreno.

The same fixture also completed the edit-and-save loop on the Android
emulator: a brightness adjustment took 189 ms, saving wrote 2,279,271 bytes in
664 ms, and reopening the saved file took 197 ms with the content rendering
normally. The save is the same in-memory ZIP as the iPad loop below, so its
timing is not a phone reference either, but the descriptor path works end to
end on Android.

## Enterprise loop: PSD → `.pcraft` → reopen (iPad)

The 705 MB PSD was imported, saved through `pc_engine_save_pcraft_path`, and
reopened:

| Step | Result |
|---|---|
| Import 705 MB PSD (approved) | 2,104 ms |
| Save `.pcraft` | 291,723,432 bytes (278 MiB) in 7,726 ms |
| Reopen the saved bundle | 2,770 ms, 15 layers, poster renders |
| Peak RSS through the loop | ~2.46 GB |

The save builds the ZIP archive in memory before writing it, so the peak holds
the document's surfaces plus the archive. Streaming the ZIP to the descriptor
belongs with the same S1-17 work as streaming reads.

## mmap A/B for the 705 MB PSD (rejected)

Reading the PSD into a heap buffer before parsing was compared with mapping it
read-only (memmap2) on the iPad simulator:

| Path | Import | Peak RSS | Steady |
|---|---|---|---|
| `std::fs::read` | 1,733 ms | 1.70 GB | 582 MB |
| read-only mmap | 1,417 ms | 2.79 GB | 582 MB |

mmap is 18 % faster but its touched file pages stay resident next to the
parser's surfaces, so the peak grows by 1.1 GB. Mobile memory is the binding
constraint, so the import keeps `fs::read` (P-091). A real streaming reader
belongs to S1-17.

## What is still open

- Streaming a very large PSD (S1-17) so the source bytes are never resident as
  a whole.
- A phone-class run of the 20-layer fixture (the simulator memory numbers are
  host numbers).
- Streaming the save archive instead of building it in memory (S1-17).
