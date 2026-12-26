# Cube3D

Real-time wireframe 3D for the NES, written in 6502 assembly.

![Cube3D rotating through its five shapes](docs/demo.gif)

Five shapes rotate on three axes in a 112×104 canvas, with music, on an MMC3 cartridge with CHR-RAM.

## Shapes

| Shape | Vertices | Edges | Pictures per second (NTSC) |
|---|---|---|---|
| Cube | 8 | 12 | 30 |
| Pyramid | 5 | 8 | 30 |
| Octahedron | 6 | 12 | 30 |
| Icosahedron | 12 | 30 | 20 |
| Torus | 32 | 64 | 15 |

| ![Cube](docs/cube.png) | ![Pyramid](docs/pyramid.png) | ![Octahedron](docs/octahedron.png) |
|---|---|---|
| ![Icosahedron](docs/icosahedron.png) | ![Torus](docs/torus.png) | |

## Controls

| Button | Action |
|---|---|
| A | Next shape |
| B | Toggle auto-spin |
| Up / Down | Rotate around the X axis |
| Left / Right | Rotate around the Y axis |

## Building

You need:

- Python 3
- [cc65](https://cc65.github.io/) (`ca65` and `ld65` on your `PATH`)
- [py65](https://github.com/mnaberez/py65), only for the timing scripts: `pip install py65`

```sh
python3 build.py
```

This generates `tables.inc` and `upload.inc`, then assembles and links `Cube3D.nes`. Run the ROM in an NES emulator that supports MMC3 (mapper 4), set to NTSC.

### Timing

The screen update relies on cycle-exact timing.

```sh
python3 timing.py   # after a build: cycles from IRQ entry to rendering back on
python3 tune.py     # recalculates delay.inc to hit the target, then rebuilds
```

Run `tune.py` after changing anything in the interrupt handler or the upload routines. It overwrites `delay.inc`.

## How it works

**3D math.** Each picture, the program rotates three basis vectors to form a rotation matrix, transforms the vertices with it and applies perspective. Multiplication uses quarter-square lookup tables. For centrally symmetric shapes (all but the pyramid), each pair of opposite vertices shares most of the work.

**Drawing.** Lines are drawn into one of two 1-bit buffers in PRG-RAM, stored column by column.

**Double buffering.** The two buffers are uploaded to the two bit planes of the same CHR-RAM tiles. Changing the palette selects which plane is visible, so one picture stays on screen while the next is uploaded.

**Upload.** An MMC3 scanline interrupt turns rendering off below the canvas and copies the new picture with unrolled code. Rendering resumes above the canvas, which extends the time available for VRAM writes well beyond vblank. A tuned delay loop makes rendering restart on the same scanline every time.

## Cartridge layout

| Resource | Use |
|---|---|
| Mapper | 4 (MMC3, TGROM-style) |
| PRG-ROM | 64 KB: music data, upload routines, code and tables |
| CHR | 8 KB RAM |
| PRG-RAM | 8 KB: line buffers at `$6000` and `$6800` |

## Files

| File | Purpose |
|---|---|
| `main.s` | Program source |
| `build.py` | Generates tables, shapes, font and upload code, then builds |
| `nes.cfg` | Linker configuration |
| `delay.inc` | Delay loop constants |
| `timing.py` | Measures the upload interrupt's cycle count |
| `tune.py` | Recalculates the delay constants |
| `music.bin` | Music driver and data |
