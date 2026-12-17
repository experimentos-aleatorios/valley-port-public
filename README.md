# Dot Valley Native Linux Port

Native x86-64 Linux (**Free Pascal + SDL2**) port of the 1993 MS-DOS game **Dot Valley**, ported directly from the [valley-decomp-public](https://github.com/experimentos-aleatorios/valley-decomp-public) matching Turbo Pascal 6.0 decompilation.

Runs natively on Linux with SDL2 video, EGA/VGA palette and text-mode emulation, PIT-accurate PC-speaker audio synthesis, keyboard input, persistent high scores (`hival.dat`), integer scaling, and optional fullscreen widescreen overscan — with no DOS or emulator required at runtime.

> **Note:** Original game executables and data files (`VALLEY.EXE`, `TITELD.CVS`) are **not** included. Supply your own copy of the 1993 DOS game data to extract the linked asset banks and play.

## Repository Layout

- `pas/` — Ported Free Pascal game units (`VALLEY.PAS`, `DRV.PAS`, `HLP.PAS`, `U1.PAS`–`U6.PAS`, `vp_dgroup_pins.inc`) and the SDL2 HAL (`sdl2.pas`, `hal_sdl.pas`, `smoke.pas`).
- `build/prepare_assets.py` — Extracts the game's embedded asset banks (`U1.BIN`–`U6.BIN`, `ERRB`) from your original `VALLEY.EXE` into 64 KB-aligned ELF link objects, copies `TITELD.CVS`, and prepares the 8×16 CP437 VGA font (`data/BIOSFONT.BIN`) for text-mode screens.
- `Makefile` — Top-level build, smoke-test, and clean targets.

## Prerequisites (Linux x86-64)

- Free Pascal Compiler 3.2.2+ (`fp-compiler` / `fpc`)
- GNU `binutils` (`objcopy`)
- SDL2 runtime library (`libsdl2-2.0-0` / `libsdl2-dev`)
- `python3` and `make`
- A directory containing your original `VALLEY.EXE` and `TITELD.CVS`

## Building

```sh
# Extract asset banks from your game directory and build ./valley
ORIG_DIR=/path/to/dot-valley make

# Optional: specify a custom Free Pascal compiler path
FPC=/path/to/fpc ORIG_DIR=/path/to/dot-valley make

# Run headless HAL smoke test
make smoke

# Clean build artifacts and extracted assets
make clean
```

## Running

```sh
# Launch windowed (default)
./valley

# Launch at 2x or 3x integer scale
./valley --2x
./valley --scale=3

# Fullscreen with aspect-preserving scaling or strict integer scaling
./valley --fullscreen
./valley --fullscreen --integer

# Fullscreen widescreen overscan (expanded scrolling playfield)
./valley --overscan

# Load TITELD.CVS / BIOSFONT.BIN from a custom data directory
./valley --data-dir=/path/to/data
```

Press **`Alt+Enter`** at any time to toggle fullscreen.
