# Native Linux (x86-64) Free Pascal + SDL2 build for Dot Valley.
#
# Usage:
#   ORIG_DIR=/path/to/dot-valley make
#   make smoke
#   make clean

FPC      ?= fpc
FPC_MODE ?= -Mtp
FPCFLAGS := $(FPC_MODE) -O2 -Fupas -FUunits
BIN      := valley
MAIN     := pas/VALLEY.PAS

PAS_SRC  := $(wildcard pas/*.pas) $(wildcard pas/*.PAS) $(wildcard pas/*.inc)
BANK_OBJ := pas/U1OBJ.OBJ pas/U2OBJ.OBJ pas/U3OBJ.OBJ pas/U4OBJ.OBJ pas/U5OBJ.OBJ pas/U6OBJ.OBJ pas/ERRB.OBJ

.PHONY: all assets smoke clean help

all: $(BIN)

assets:
	@if [ -z "$(ORIG_DIR)" ]; then \
		echo "error: set ORIG_DIR=/path/to/dot-valley (containing VALLEY.EXE and TITELD.CVS)" >&2; \
		exit 2; \
	fi
	python3 build/prepare_assets.py "$(ORIG_DIR)"

$(BANK_OBJ) &:
	@$(MAKE) assets ORIG_DIR="$(ORIG_DIR)"

$(BIN): $(MAIN) $(PAS_SRC) $(BANK_OBJ)
	@mkdir -p units
	$(FPC) $(FPCFLAGS) $(MAIN) -o$(CURDIR)/$(BIN)

smoke: $(PAS_SRC)
	@mkdir -p units
	$(FPC) $(FPCFLAGS) pas/smoke.pas -o$(CURDIR)/units/valley_smoke
	SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy $(CURDIR)/units/valley_smoke 30

clean:
	rm -rf $(BIN) units $(BANK_OBJ) data link*.res pas/*.ppu pas/*.o *.ppu *.o

help:
	@echo "Usage:"
	@echo "  ORIG_DIR=/path/to/dot-valley make       # extract assets & build ./valley"
	@echo "  ORIG_DIR=/path/to/dot-valley make assets # extract data/ and pas/*.OBJ only"
	@echo "  make smoke                               # headless SDL2/EGA HAL self-test"
	@echo "  make clean                               # remove build artifacts and extracted data"
