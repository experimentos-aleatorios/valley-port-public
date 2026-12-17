unit hal_sdl;
{ The port's HAL: the ONLY unit that touches SDL or the machine.

  Everything the original did with 16-bit inline asm (EGA port I/O, the PIT,
  the keyboard ISR, the speaker) lands here; the game logic calls these
  routines instead. The EGA model is the original's: 4 planes x 8000 bytes,
  1 bit per pixel per plane, offset = y*40 + (x>>3), bit = 7-(x and 7).
  HLP.PAS's `VBank: array[0..32767] of Byte absolute $A000:$0000` is retired
  (P3.5): the routines that wrote through it now use `HalWinPtr`, which maps a
  window offset into the plane the Sequencer Map Mask selected. }
{$mode objfpc}{$H+}
interface

const
  HAL_VW = 320;
  HAL_VH = 200;
  HAL_PLANE_BYTES = 8000; { 320*200/8 = one page of one plane }
  HAL_PAGE_BYTES = $2000; { the target's display pages are 0x2000 apart in the window }
  { ---- THE EXTENDED-VIEW MOD (--overscan) OWNS THE PAGE STRIDE ---------------- see
    docs/EXTVIEW.md.  The original's page is 8,000 B = exactly 200 rows of 40 B, and its two
    display pages sit 0x2000 apart inside one plane, so a taller grid writes into the back
    buffer (MEASURED: broken colours, flicker, ESC glitch).  The mod therefore uses a bigger
    stride — see HAL_EXT_PAGE_BYTES below, which F3 grew to the whole map — and keeps TWO
    display pages inside ONE plane.
    QUEUE M6 (the COLUMN extension): a row is `HalMapCols*2` bytes (2 B per 16-px tile), and
    `HalMapCols` is capped by the SAME two-sided arithmetic that sized this stride: one page
    must hold the whole composed screen (rows*16 + 40 rows at that row width) and both pages
    must fit in the mod's own plane window.
    QUEUE F3: the cap is the MAP'S OWN 32 columns (512 px + the HUD band = 552 rows of a
    64-B row = 35,328 B per page), which does NOT fit twice in the original's 65,536-B
    window — so the mod's plane window is its own span (2 x page = 70,656 B) and its page
    stride grew with it.  Measured, not chosen: at 33 columns a row would be 66 B and
    552 x 66 = 36,432 > the page; below 32 columns the MAP itself is what is cut off. }
  HAL_EXT_PAGE_BYTES = $8A00;  { the mod's page stride: 35,328 B = 552 rows x 64 B — the
                                 TALLEST composed screen the mod can ask for (32 tile rows
                                 + the 40-row HUD band, at 32 columns = 64 B per row) }
  HAL_EXT_MAX_COLS = 32;       { QUEUE F3: THE MAP'S OWN WIDTH.  At 1x the screen is bigger
                                 than the 32x32 map, so the limit is the ADDRESSING's — and
                                 the addressing now holds the whole map }
  HAL_EXT_PLANE_SPAN = $11400; { 70,656 = 2 x HAL_EXT_PAGE_BYTES: the mod's plane window, its
                                 two display pages.  The ORIGINAL's own window constant
                                 (HAL_PLANE_SPAN = $10000) is untouched — the tail past it is
                                 addressable only while the mod is armed, so the plain path's
                                 complete-frame dump keeps its 306,259-B shape and md5 }
  HAL_SCR_PLANE_BYTES = $1F40; { THE SCREEN BUFFER's own plane stride.  The game's screen buffer
                                 is 4 planes of EXACTLY 200 rows (`TPlane200` = 200 x 40 B), so the
                                 original's stride is $1F40 and rows >= 200 do not exist for it —
                                 which is why a taller grid needs a bigger buffer, not a bigger
                                 index (QUEUE M2, MEASURED: a `HalWinPtr`-only hook cannot redirect
                                 a game-side write into the heap arena).  With the mod the screen
                                 buffer IS `HalModScreen` and its stride is HAL_EXT_PAGE_BYTES; both
                                 reach the game through `HalScrPlaneBytes`. }
  HAL_MOD_SCR_SEG = $7001;     { the mod screen buffer's far segment (the heap arena is $7000) }
  HAL_MOD_SCR_BYTES = 4 * HAL_EXT_PAGE_BYTES;  { 141,312 B = 4 x 883 rows (F3) }
  HAL_HUD_ROWS = 40;           { the HUD band: the original's own rows 160..199 }
  { QUEUE F4: THE HUD BAND'S OWN RECORD.  `FontBase0`/`FontBase1` (U1.PAS:103-104) are the
    game's OWN published far pair (offset at DGROUP $1504, segment at $1506) and they point at
    the U6 record `P24_DrawStatusGlyph` blits as the HUD panel (MEASURED: the U6 payload's
    40x40 record at 0x75D0, i.e. segment offset 0x7600 — `FontBase0` is 0x7600 on both sides).
    The mod's band is (re)latched by the HAL, so the HAL needs the record's address: it reads
    the game's own pair rather than hard-coding an offset, and resolves it through the same
    bank registry the game's own `HalFarPtr(FontBase1, FontBase0)` uses. }
  HAL_DG_FONTBASE0 = $1504;    { U1.PAS:103 -- the record's OFFSET word }
  HAL_DG_FONTBASE1 = $1506;    { U1.PAS:104 -- its SEGMENT word }
  { The CPU's view of video memory, i.e. the target's `A000:0000` window.  It is
    ONE address space per plane: the window offset IS the plane byte offset, and
    which plane a CPU write lands in is decided by the sequencer Map Mask
    (`out 3C4/3C5` index 2) — that is why the target's code writes the mask
    before every copy.  Largest extent the game addresses through it: one plane
    of the 640x480x16 title = 0x9600 (38,400) B, written by HLP's TITELD RLE
    decode and by HLP.H018F's image loader; the 320x200 game screen's two
    display pages (window offsets 0x0000 and 0x2000, 8000 B each) both live
    inside that extent. }
  HAL_PLANE_SPAN = $10000;

  { PORT P4.6(b): the DISPLAY is not the same thing as the window.  The A000
    window is ONE address space, but what the CRT SHOWS depends on the mode the
    game set — and the game uses three of them, with three different geometries:

      $12  640x480x16   the TITELD title art (H0871: H0054_SetMode($12) then the
                        RLE decode).  Plane layout: 80 bytes per row, 480 rows,
                        38,400 B per plane = HAL_PLANE_SPAN.
      $0D  320x200x16   the game screen (DRV's X021A_SetMode($0D) in
                        Drv200E_Init).  40 bytes per row, 200 rows, two display
                        pages 0x2000 apart (the target's INT 10h AH=05h).
      $03  TEXT         the ERRB screen P07_CheckVideo paints into $B800.  NO
                        planes at all: the CRTC walks a character generator whose
                        bit patterns live in the video BIOS ROM (the machine, not
                        the game — tools/oracle/build_font.sh dumps it to
                        data/BIOSFONT.BIN).  80x25 cells of 8x16 pixels = 640x400.

    Before P4.6(b) the HAL presented a single 320x200 reading whatever the mode
    was, so the 640x480 title came out as a scrambled 320x200 crop (measured: 98 %
    of pixels differing from the original's own screen).  The geometry table below
    is the fix; the compose/present path uses it, and the WINDOW is sized to the
    largest integer scale of the mode's own pixels that fits the desktop. }
  HAL_DW_MAX = 640;              { the widest mode's pixel width }
  HAL_DH_MAX = 480;              { the tallest mode's pixel height }
  HAL_TXT_COLS = 80;             { the text modes' cell grid }
  HAL_TXT_ROWS = 25;
  HAL_TXT_CELL = 8;              { 8x16 character generator }
  HAL_TXT_CH = 16;
  HAL_FONT_BYTES = 256 * HAL_TXT_CH;

type
  { the pointer the CPU sees at A000:winOfs — see HalWinPtr }
  PHalByte = ^Byte;

var
  { the plane model, laid out like EGA video memory: plane b, byte offset o.
    The offset is the WINDOW offset (the target's A000:xxxx), so both 320x200
    display pages are addressable: page 0 = 0x0000..0x1F3F, page 1 =
    0x2000..0x3F3F (see HAL_PAGE_BYTES), and the 640x480 title mode uses
    0x0000..0x95FF.
    QUEUE F3: the array is sized to the MOD's window (HAL_EXT_PLANE_SPAN, its two
    display pages).  The plain path's own extent is still HAL_PLANE_SPAN = $10000 —
    that is the bound `HalWinSpan` enforces whenever the mod is not armed and the
    length the complete-frame dump writes — so the bytes past $FFFF exist only for
    the mod's second page and nothing in the plain path can reach them. }
  HalPlanes: array[0..3, 0..HAL_EXT_PLANE_SPAN - 1] of Byte;
  HalPalette: array[0..15, 0..2] of Byte;
  { PORT P4.6c: THE SECOND CHANNEL.  `HalPalette` follows the ORACLE's own 3C7/3C9
    readback; `HalScrPal` is the palette the oracle's RENDERER actually paints with.
    DOSBox-X's two disagree on EGA/text-mode defaults, MEASURED on both sides of the
    clock:
      * after a mode set the readback holds the EGA-style repeat table
        (`trace_f1bios_400.bin` / the p30 editor run: `dac_changes=2
        first_change_frame=0x0B`, `dac_last` = entries 8..15 = 0..7), while
      * the WINDOW paints the STANDARD VGA 16-colour palette — measured for mode $03
        (p26/p27: the ERRB screen, 0 of 256,000) and for mode $0D (p27: the level
        editor, 0 of 64,000; the p30 regression shows a repeat-table DAC rendering
        92,575 of 256,000 and 11,752 of 64,000 pixels wrong there).
    The game's own DAC write (INT 10h AX=1010/1012) moves BOTH channels — which is why
    the TITELD title (mode $12, the file's own table loaded) renders and reads back
    identically.  The presenter uses `HalScrPal`; every DAC-state comparison uses
    `HalPalette` (queued P4.6c). }
  HalScrPal: array[0..15, 0..2] of Byte;
  { the sequencer Map Mask (target: `mov al,2 / out 3C4 / out 3C5`).  A CPU
    write into the A000 window lands in EVERY plane this mask selects. }
  HalMapMask: Byte;
  { the display page selected through INT 10h AH=05h (DspPage / S0250_SetPage):
    HalVideoPresent and the pixel model compose from this page. }
  HalDisplayPage: Byte;
  { the video mode register: `INT 10h AH=00h` sets it, `AH=0Fh` reads it back
    (HLP's H0054_SetMode / H002D_GetMode).  The game's own front end does
    GetMode -> SetMode($12) -> GetMode and only continues when the read-back
    equals $12, so this has to be real state.  Which mode the PORT presents
    as (the 640x480x16 title art vs the 320x200 EGA game screen) is a display
    question, not a decode question: both use the same A000 window, whose
    extent HAL_PLANE_SPAN covers. }
  HalVideoModeReg: Word;
  { the Attribute Controller palette registers (target: `INT 10h AX=1002` with
    ES:DX = HLP's IdxTabA/IdxTabB).  They map a plane-composed pixel value to
    a DAC colour number; both of the game's tables are the identity 0..15
    (HLP.PAS:50-53), and HalVideoPresent applies the mapping, so a future
    non-identity table is not silently ignored. }
  HalPalIdx: array[0..16] of Byte;
  { the landing buffer for a window access that is NOT exactly one masked plane
    — see HalWinPtr.  Before P3.5 this was `HalVBank` and it was HLP's `VBank`
    alias target (HLP's own `VBank` declaration is retired now: every routine
    that wrote through it is ported), so a write that lands here means the mask
    was wrong, and HalWinFallbacks counts it.  The vector test asserts the
    counter stays 0, which turns a silent mis-map into a failure. }
  HalWinFallback: array[0..HAL_PLANE_SPAN - 1] of Byte;
  { the Graphics Controller's registers (target: `mov al,idx / out 3CE` then
    `mov al,val / out 3CF`).  The port's plane copies are WRITE MODE 0 — CPU data
    straight into the masked planes — which is exactly what HalPlanes models, so
    the registers are kept as real state instead of a silent no-op: a future
    write-mode-dependent routine has something to query. }
  HalGc: array[0..8] of Byte;
  { PA1: the target's Dos/MaxAvail — see HalMaxAvail }
  HalHeapAvail: LongInt;
  { how often a window access could not be resolved to ONE masked plane (a
    multi/zero-plane mask, or an offset outside the window).  The target's
    copies always select exactly one plane, so the ported paths must leave this
    at 0 — the vector test asserts it, which turns a silent mis-map into a
    failure instead of a write into the staging buffer. }
  HalWinFallbacks: LongInt;

  { ---------------- the target's 16-bit FAR ADDRESSES (P3.1) ----------------
    The game's data pointers are DOS far pointers — a 16-bit segment:offset
    pair, stored in DGROUP as two words (`V_AD2A`/`V_AD2C` of `V_ADPtr`,
    SprTab's entries, the screen pointer's `.S`/`.O` view, `FontLong` ...).  The
    game's own arithmetic reads and writes those WORDS, so the port keeps them
    exactly as the target has them (they are DGROUP state and the parity trace
    sees them) and resolves a pair to a real pointer only where a real pointer
    is needed: `seg` NAMES a loaded data bank, `ofs` is the byte inside it.

    Why a registry and not a flat cast: a 64-bit address does not fit in the
    two words the game stores, and a `Pointer absolute <2 words>` overlay reads
    6 bytes of its neighbour (that is what P3.1 replaced in S0609_Drain's
    `DstP`).  The banks are the game's own segments — U1..U6 (BINOBJ payloads)
    and the program's DGROUP — registered by whoever loads them (P6/P7); the
    vector test registers test banks and drives the ported routines through the
    same primitive.

    An unresolvable pair does NOT silently write somewhere: it lands in
    HalFarFallback and increments `HalFarUnresolved`, which the vector test
    asserts stays 0 — the same loud-failure rule as HalWinFallbacks. }
const
  HAL_FAR_SLOTS = 16;

var
  HalFarSeg: array[0..HAL_FAR_SLOTS - 1] of Word;
  HalFarBase: array[0..HAL_FAR_SLOTS - 1] of PByte;
  HalFarLen: array[0..HAL_FAR_SLOTS - 1] of LongInt;
  HalFarLive: array[0..HAL_FAR_SLOTS - 1] of Boolean;
  HalFarFallback: array[0..HAL_PLANE_SPAN * 4 - 1] of Byte;
  HalFarUnresolved: LongInt;

procedure HalFarClear;                                   { forget every bank }
procedure HalFarRegister(seg: Word; base: PByte; len: LongInt);
function  HalFarPtr(seg, ofs: Word): PByte;              { seg:ofs -> a pointer }

{ ---- PORT P6.5: the GAME'S OWN HEAP, as far pairs --------------------------
  The target's allocators are DOS `GetMem`s that write a 4-B seg:ofs pair into
  the caller's own DGROUP slot and then read and write THROUGH it:

    * `P81_AllocBuild` (VALLEY.PAS): 244 x GetMem(HeapTab[W1,W2], $28) -- HeapTab
      is the target's 61x4 view of ByteTab's bytes (U1.PAS);
    * `X022F_HeapAlloc` (DRV.PAS, called with `@0xAA02` = the ADDRESS of the
      ScreenPtr pair): GetMem(^, $7D00) = the 32000-B screen buffer the game's
      own blitters receive as a far pair (`S0000_BlitW(DstSeg, DstOfs, ...)` with
      `ScreenWS.S/ScreenWS.O`, the `push [AA04]/[AA02]` sites).

  P4.3 had to heal the screen buffer and the two tables into 8-B HOST pointers
  because a Pointer is 8 bytes here and the target's slot is 4 -- which left
  those pairs unresolvable (every `HalFarPtr` on them counted a fallback) and
  the byte offsets un-comparable.  The port's own heap is therefore ONE arena
  with ONE registered segment: an allocation writes a real, resolvable pair into
  the game's own slot, so nothing but the pair ever has to fit in 4 bytes.

  MEASURED against the ORIGINAL (`trace_f1bios_400.bin` f26): the target's own
  GetMem sequence advances the offset by exactly the requested size per call
  (DS:0x1512 reads `00 00 6A 70 | 08 00 6C 70 | ...` for the $28 blocks), i.e. a
  bump over one block -- which is what this is.  The SEGMENT word differs from
  the oracle's by construction (it names the port's arena, not the DOS heap's
  address); the OFFSET sequence and every use of the pointer are compared. }
const
  HAL_BLK_SEG   = $7000;                 { the arena's own segment word }
  HAL_BLK_BYTES = $7D00                  { the 32000-B screen buffer (X022F) }
                + 244 * $28              { P81's 244 x $28 heap blocks }
                + $800                   { L0B6B's 2048-B font heap }
                + $0133;                 { X132C's hi-score table (P6.5: the
                                           target's own `GetMem($0133)` into the
                                           image pair at 0xAD34, so this block is
                                           part of the same heap too) }

var
  HalBlkArena: array[0..HAL_BLK_BYTES - 1] of Byte;
  HalBlkBump: LongInt;                   { the next free byte (DOS GetMem's own) }

procedure HalBlkInit;                    { empty the arena + register its segment }
procedure HalPairAlloc(var Pair; Size: Word);   { the target's GetMem(pair, Size) }

function  HalSeqMapMask(mask: Byte): Byte;      { returns the previous mask }
function  HalMapPlane: LongInt;                 { the single selected plane, or -1 }
function  HalWinPtr(winOfs: LongInt): PHalByte; { the A000:winOfs window pointer }
procedure HalVideoSetPage(p: Byte);
function  HalVideoGetPage: Byte;
function  HalVideoDetect: Byte;                 { INT 10h AX=1A00 -> AL }
function  HalVideoGetMode: Word;                { INT 10h AH=0Fh  -> AL }
procedure HalVideoSetMode(m: Byte);             { INT 10h AH=00h }
function  HalVideoTextMode: Boolean;            { is the A000 window unmapped? }

{ ---- PORT P4.6(b): the DISPLAY geometry + the text screen's glyphs -----------
  `HalModeGeom` is the mode -> (pixels, plane row stride, text?) table the display
  path composes with; `HalDisplayFrame` is the indexed frame the CRT shows (valid
  after HalVideoPresent); `HalFontLoad` reads the MACHINE's 8x16 font (the video
  BIOS ROM, dumped by tools/oracle/build_font.sh) — a text mode cannot be drawn
  without it, and the port may not invent glyphs, so a missing font is COUNTED
  (`HalFontMissing`) and leaves the text cells blank. }
type
  THalDispGeom = record
    W, H:     LongInt;    { displayed pixels }
    RowBytes: LongInt;    { plane bytes per displayed row (graphics modes) }
    Text:     Boolean;    { text mode: the $B800 buffer is the display }
  end;
var
  HalFont: array[0..HAL_FONT_BYTES - 1] of Byte;
  HalFontOk: Boolean;
  HalFontMissing: LongInt;      { text frames composed with no font (stays 0) }
  HalFontPath: string;          { PORT P4.8: what BIOSFONT.BIN resolved to }
  HalDisplayScale: LongInt;     { the integer scale the window was last sized to }
  HalDisplayMode: Byte;         { the mode the display was last composed for }
  { --overscan's SIGNAL.  The LEVEL's own play loop (P70_MainLoop) sets this TRUE as it draws
    each frame; the level's ANNOUNCEMENT (P76_LevelRunner, "LEVEL : nnnn") sets it FALSE.  The
    display overscans only when this is TRUE **and** the mode is the level's ($0D) — the pair
    covers all three of the user's complaints at once: the splash ($03) and menu ($12) fail the
    mode test, and the announcement fails this flag even though it shares the level's mode.
    STICKY on purpose (set by the routine that owns the screen, not derived per present): a
    game frame can present more than once, and a "did the stamp move since the last present"
    test then answers FALSE for the extra presents of the very frame it just recognised. }
  HalInLevel: Boolean;
  { TRUE while the opening copyright/title screen is up (`P82_CopyrightAndCheatFlags`).  That
    screen is the one exception to the scale flags: it is shown at 1:1 and centred whatever they
    say (user, 2026-10-16: "there is no need for any scaling modes to scale the initial splash
    screen.  it must be fixed at 1x for all modes"). }
  HalInSplash: Boolean;
  { QUEUE F2 (round f2), CORRECTED BY QUEUE G2 (round g1): THE 1x CLASS IS THE "BIG IMAGES", NOT
    "THE BANNERS".  Round f2 read the user's "the banners shouldn't [be scaled] like the boot splash
    and the clear screen" as covering every one of the level flow's announcement panels --
    `P63_LevelIntroCard` (the "LEVEL: <name>" card before every level), `P64_WellDonePanel` (the
    STAGE CLEAR, a whole 320x200 U2 image), `P65_TryAgainPanel` (a death: the U1 image),
    `P66_GameOverSummary` and `P76_LevelRunner`'s announcement.  The user played it and corrected the
    split, binding: "when i said the banners should not be scalled, i was refering to the big images.
    of course the stage's announcement must be scale as much as game over screen."  So the 1x class
    is the BIG IMAGES -- the screens whose picture is a whole-screen 320x200 ARTWORK copied
    contiguously into the screen buffer (`P64`/`P65`) -- plus the boot splash; and the STAGE
    ANNOUNCEMENT (`P63_LevelIntroCard`, and the editor's own announcement in `P76_LevelRunner`) and
    the GAME OVER panel (`P66_GameOverSummary`) take the FRONT END's own treatment instead: the
    ORIGINAL's addressing and the scale flags -- see `HalScaledClaim`.  Both claims are owned by the
    routine that owns the picture, exactly like `HalInLevel` (the level's play loop clears it,
    `P79_MenuDispatcher`/`P60_ShowFamousMiners`/`P77`/`P78` clear it for the front end), so no
    present has to guess which screen it is looking at from the mode: the menu, the big images and
    the level ALL run in mode $0D. }
  HalBanner: Boolean;
  { --overscan's VIEWPORT: how many 16-px TILE ROWS of the map the stage draws.  10 is the
    original's own window (the painters' `for y := 0 to 9`); overscan raises it as far as the
    screen and the chosen scale allow, up to the map's own 32 rows.  The painters read it, and
    the composed mode's height is `HalMapRows*16 + 40` (the map, then the 40-row HUD band). }
  HalMapRows: LongInt;
  { --overscan's HORIZONTAL viewport (QUEUE M6): the number of 16-px TILE COLUMNS the composed
    screen is wide.  20 is the original's own window (the painters' `for x := 0 to 19`, 320 px);
    overscan raises it as far as the screen and the scale allow, up to HAL_EXT_MAX_COLS — the
    map's own 32 columns (QUEUE F3; see that constant).  The composed screen's WIDTH is
    `HalMapCols*16` and a plane's ROW is `HalScrRowBytes` = `HalMapCols*2` bytes, so the row
    stride is a function of this viewport exactly as the page stride is a function of the mod. }
  HalMapCols: LongInt;
  { THE MOD'S OWN ADDRESSING (docs/EXTVIEW.md).  In the plain port these are the original's own
    values: HalPageBytes = $2000 (the game's page offsets in DRV.PAS read it instead of a
    literal), HalHudTarget = False (the HUD is drawn into the game's screen), HalHudTextRow =
    the HUD text's row inside the game's screen.  With --overscan a level switches them to the
    mod's own page stride, its own HUD region, and the HUD's row inside THAT region. }
  HalPageBytes: LongInt;
  HalHudTarget: Boolean;
  HalHudLayerOn: Boolean;
  HalHudTextRow: LongInt;
  { QUEUE G1 (round g1): THE HUD BAND'S OWN X OFFSET -- where the panel record's LEFT edge sits
    inside the composed screen's rows, in BYTES.  0 in the plain path (the original draws the panel
    at the screen's own left edge, byte column 0), and with the mod the CENTRED offset
    `(HalScrRowBytes - the record's own W) div 2`.  The HUD's TEXT follows it: the game's own four
    digit fields are columns OF THE PANEL (`P17_DrawHUD` draws them at the record's byte columns
    4/$13/$1B/$23), so `P16_DrawGlyphString` adds this offset to its x — otherwise the digits would
    be painted outside the panel the band blits, at the composed screen's left edge.
    MEASURED (QUEUE G1, the fix's own numbers): the record's W is 40 B = 320 px = 20 TILES, i.e. the
    ORIGINAL's own screen width, while the composed screen's row is `HalMapCols*2` = 64 B = 512 px =
    32 tiles at 1x.  The band was painted across the PLAY AREA's tile count instead of the panel's
    own width (`HalScrRowBytes` rows) and the panel was left-aligned at byte 0, so the band carried
    24 B = 192 px = 12 TILES of invented colour-9 plate on the right — the user's "the hud is drawing
    more tiles than necessary in its width (might be because both play and hud are being drawn the
    same amount of tiles) that means the hud is not centered and padded ... with blue solid tiles". }
  HalHudXOff: LongInt;
  { QUEUE G2 (round g1): WHICH ROUTINE OWNS THE SCREEN'S PICTURE.  Every claim names its owner, so
    the run's own log carries the class TABLE the mission asks for (screen -> the routine that owns
    it -> class -> the number) instead of a reader inferring it from the mode -- the menu, the big
    images and the level ALL run in mode $0D.  Printed by `HalNoteScreenClass`. }
  HalScreenOwner: string;

  { ---- THE SCREEN BUFFER, AND WHY THE MOD OWNS A SECOND ONE (QUEUE M2) ------
    The game paints into ITS OWN screen buffer (`X022F_HeapAlloc` -> `ScreenWS`, 32,000 B =
    4 planes x 200 rows) and `D026D_VgaInit` UPLOADS that buffer into a display page at the
    flip.  The display therefore LAGS the paint by one flip, which is a property of the
    original's own renderer and is what the A2 comparison measures against (MEASURED: a mod
    that blits straight into a page is one animation phase AHEAD and differs in exactly the
    18 cells whose sprite depends on `FBase = Tick and 3`).

    So the mod does NOT bypass the upload: it gives the buffer its own ADDRESSING —
      * a mod-owned 4 x HAL_EXT_PAGE_BYTES buffer (`HalModScreen`, segment HAL_MOD_SCR_SEG), and
      * a plane stride of `HalScrPlaneBytes` ($1F40 plain / the mod's page stride) used by every
        routine that walks the buffer (both blitters, the plane fill, the row fill, the glyph
        blit, the clip drain) and by the upload.
    `HalScreenAlloc` hands the game that pair where the target's `GetMem(^, $7D00)` went, and
    still RESERVES the same 32,000 B in the game's heap arena, so every later allocation in
    the plain and the mod runs keeps the same offset — the ONLY DGROUP byte that moves is
    `ScreenWS`'s own far pair (DS:0xAA02, the published `dgroup.alloc` mask class). }
  HalScrMod: Boolean;               { the screen buffer is the mod's own memory }
  { QUEUE F2 (round f2): HAS THE MOD'S OWN SCREEN-BUFFER ADDRESSING BEEN ARMED FOR THE SCREEN
    THAT IS BEING DRAWN?  `HalScrMod` above is a property of the RUN (the mod owns a buffer for
    the whole session: the game is handed that pair once, at `HalScreenAlloc`), but the ADDRESSING
    is a property of the SCREEN — and the user's report is what that distinction costs: "the colors
    of menu and the image of the stage clear are corrupted in the mode, they shouldn't even be in
    that mode".  The non-level screens copy a whole 320x200 screen into the buffer CONTIGUOUSLY
    (`P77_Unit25AD_Wrap`/`P64_WellDonePanel`/`P65_TryAgainPanel`/`P78_Unit15D7_Wrap` all do
    `Move(U*.U*_DataPtr^, ScreenPtr^, $7D00)`), which is the ORIGINAL's own 4 x 8,000 B plane
    layout; with the mod's own (larger) plane stride armed the three upper planes land inside plane 0's
    slab and the picture comes out with the wrong colours (MEASURED: 14,444 of 65,536 video bytes
    at every menu tick).  So the mod's buffer addressing is armed ONLY while the LEVEL owns the
    picture — the same predicate `HalUpdateMapRows` uses for the page stride and the viewport —
    and `HalScrPlaneBytes`/`HalScrRowBytes` (which every routine that walks the buffer reads, the
    upload included) then give the ORIGINAL's own layout again for every other screen.  The game's
    buffer pair is unchanged; only the strides follow the screen. }
  HalExtArmed: Boolean;
  HalScrSeg, HalScrOfs: Word;       { the game's screen-buffer far pair (what ScreenWS holds) }
  HalScrOverflow: LongInt;          { a buffer access outside its plane slab (stays 0) }
  { QUEUE F1 (round f1): the bytes `HalStageTailClear` has blanked.  It is the row-side twin of
    `HalStageClear`'s byte-column strip and MUST be non-zero whenever the camera is past the
    map's own bottom rows (the run's log answers "was the tail ever cleared?" with a number). }
  HalTailClear: LongInt;
  function  HalScrPlaneBytes: LongInt;                    { $1F40 plain / $8000 mod }
  function  HalScrRowBytes: LongInt;                      { 40 plain / HalMapCols*2 mod }
  function  HalScrRows: LongInt;                          { the composed screen's rows }
  function  HalScrFillBytes: LongInt;                     { ... in bytes per plane }
  function  HalScrPlanePtr(plane, ofs: LongInt): PByte;   { the buffer's plane slab + ofs }
  { ONE LINE PER RUN: `HalScrOverflow` (the count of buffer accesses that landed outside a
    plane's own slab — it MUST be 0, and with the wider row/page strides of the column
    extension it is the cheapest thing to assert) plus the geometry the run ENDED in, so a
    run's own log answers "did any access overflow?" with a number instead of an assumption
    (QUEUE M6).  Printed by both exits: the tick limit (`HalTraceFinish`) and the game's own
    program exit (the unit's finalization). }
  procedure HalScrReport;
  procedure HalScreenAlloc(var Pair; Size: Word);         { the target's GetMem for the screen }
  procedure HalScrCleared;                                { the buffer was cleared: refill band }

  { the mod's addressing/viewport decision (docs/EXTVIEW.md): called at the top of every present
    AND by the game when it enters or leaves a level, so nothing draws with a stale stride }
  procedure HalUpdateMapRows;
  { QUEUE F1 (round f1): THE TAIL OF THE MOD'S OWN MAP REGION.  The painters draw the window from
    screen row 0 downwards and `HalMapRowsFor` trims that window at the map's own end, so when the
    camera is pressed against the map's bottom rows the screen rows `HalMapRowsFor*16 ..
    HalMapRows*16-1` are painted by NOBODY and still hold the tiles of an EARLIER camera.  MEASURED
    at the bottom limit (Y0=22, HalMapRowsFor=10): screen rows 160..199 carried a byte-identical
    COPY of the last painted row — the map's last rows drawn twice, the defect the user reported
    ("when going down next to the downside limit of the stage the last rows get duplicated").
    This blanks exactly that tail — the ROW-side twin of the byte-column strip `HalStageClear`
    already blanks, which is why the columns never duplicated — and nothing else: the rows the
    painters cover and the HUD band (whose first row is `HalMapRows*16`) are outside it.
    Called by the game right after the frame's paint, so the count it trims by is the SAME
    `HalMapRowsFor` result that frame's painters used. }
  procedure HalStageTailClear;
  { HOW MANY TILE ROWS TO DRAW FROM A GIVEN VIEW ORIGIN.  The origin is the ORIGINAL's (so the
    picture is the original's, pixel for pixel — the mod ADDS rows below, it does not re-anchor
    the view), and this only trims the count so the map reads stay inside the 32x32 map: from
    row Y0 the map has 32-Y0 rows left.  Without the mod this is always HalMapRows = 10 (Y0 is
    clamped to 22), so the plain path is unchanged. }
  function HalMapRowsFor(Y0: LongInt): LongInt;
  { HOW MANY TILE COLUMNS THE PAINTERS DRAW FROM A GIVEN VIEW ORIGIN (QUEUE M6) — the exact
    horizontal twin of HalMapRowsFor: the origin is the ORIGINAL's (its clamp `X0 <= 12`), and
    this only trims the count so the map reads stay inside the 32x32 map (from column X0 the
    map has 32-X0 columns left), capped by the screen's own HalMapCols.  Without the mod
    HalMapCols = 20 and X0 <= 12, so this is always exactly 20 and the plain path is unchanged. }
  function HalMapColsFor(X0: LongInt): LongInt;
  { THE VIEW ORIGIN, AXIS BY AXIS (user, 2026-10-29).  The original anchors the view at
    `CheckpointY-10` / `CheckpointX-5` and clamps to 12/22, i.e. the miner reaches the centre of
    the ORIGINAL's 20x10 window and only then scrolls.  With the mod the window is the screen's
    own viewport (HalMapCols x HalMapRows): keep the miner at the centre of THAT window, clamped
    so the window stays inside the 32x32 map.  When the viewport covers the whole map on an axis
    (1x: 32x32; 2x: 32 columns) the clamp is 0..0 and that axis does not scroll at all.  The
    plain path keeps the original arithmetic byte for byte. }
  function HalCameraCol(anchor: LongInt): LongInt;
  function HalCameraRow(anchor: LongInt): LongInt;
  { the game says its frame's drawing is complete; the dumps (VP_PLANE_DUMP / VP_PRESENT_DUMP)
    are written here so they hold a COMPLETE frame rather than a present-time half-paint }
  procedure HalFrameCompleteDump;
  { QUEUE F2: A BANNER CLAIMS THE PICTURE.  Called by the level flow's own announcement panels
    (P63/P64/P65/P66) and by the level runner (P76): it clears HalInLevel (the playfield no longer
    owns the screen), sets HalBanner and re-runs HalUpdateMapRows, so the ORIGINAL's addressing and
    geometry are in place BEFORE the panel blits a single byte.  MEASURED reason it must be a call
    and not a bare `HalBanner := True`: P64/P65 run INSIDE the play loop (VALLEY.PAS P70), where
    HalInLevel is still True and the mod's strides are armed, so the panel's whole-screen
    `Move(U*.U*_DataPtr^, ScreenPtr^, $7D00)` landed across the armed plane slabs -- the user's
    "the image of the stage clear are corrupted in the mode" (measured: the CLEAR screen's class
    line named the composed 464x552 instead of the mode's own 320x200). }
  { QUEUE F2 (round f2) + QUEUE G2 (round g1): A SCREEN CLAIMS THE PICTURE, NAMING ITS OWNER (the
    owning routine, printed in the class line).  Two claims, one per class:

      HalBannerClaim  the BIG IMAGES (round g1's correction of f2's "banners"): the mode's own
                      pixels, 1:1, centred, whatever the scale flags say -- `P64_WellDonePanel`
                      (the U2 stage-clear artwork) and `P65_TryAgainPanel` (the U1 artwork).
      HalScaledClaim  the STAGE ANNOUNCEMENT and the GAME OVER panel: the ORIGINAL's addressing and
                      the FRONT END's own presentation, i.e. the scale flags apply -- exactly the
                      class the menu and the level have (`P63_LevelIntroCard`,
                      `P66_GameOverSummary`, `P76_LevelRunner`'s announcement).

    Both clear HalInLevel (the playfield no longer owns the screen) and re-run HalUpdateMapRows, so
    the ORIGINAL's addressing is in place BEFORE the panel blits a single byte.  MEASURED reason it
    must be a call and not a bare flag assignment: P64/P65/P63/P66 run INSIDE the play loop
    (VALLEY.PAS P70), where HalInLevel is still True and the mod's strides are armed, so a panel's
    whole-screen `Move(U*.U*_DataPtr^, ScreenPtr^, $7D00)` landed across the armed plane slabs --
    the user's "the image of the stage clear are corrupted in the mode" (measured: that CLEAR
    screen's class line named the composed 464x552 instead of the mode's own 320x200). }
  procedure HalBannerClaim(const owner: string);
  procedure HalScaledClaim(const owner: string);
  { QUEUE G2 (round g1): NAME THE OWNER WITHOUT CHANGING THE CLASS -- for the front-end screens
    that already draw in the front-end's own state (`P60_ShowFamousMiners` and the routines that
    clear `HalBanner` for themselves), so the class line names them too. }
  procedure HalOwnerClaim(const owner: string);
  { the game publishes its screen host pointer here so the HAL can report where the glyph path
    writes (HalPlaneDumpWrite) }
  procedure HalScreenPtrPublish(p: Pointer);

function  HalModeGeom(m: Byte): THalDispGeom;
function  HalDisplayFrame: PByte;
function  HalDisplayWidth: LongInt;
function  HalDisplayHeight: LongInt;
procedure HalFontLoad;

{ ---- PORT P4.8: WHERE THE PORT'S DATA FILES COME FROM -----------------------
  In DOS the game opened `TITELD.CVS` / `BIOSFONT.BIN` as bare file names and
  the process's own directory was the only place they could be, so a missing
  file was the same failure the user could reason about.  A native binary is
  started from ANYWHERE (a desktop entry, a wrapper script, any cwd) and the
  port used to read them relative to the cwd only — and a missing BIOSFONT.BIN
  degraded SILENTLY: text modes composed with blank glyphs and the banner's
  `font=FALSE` was the only trace of it (MEASURED: a windowed run in a dir
  holding just TITELD.CVS showed mode $03 with no glyphs at all, 883 fuzzy
  colours instead of the text screen's ~330).

  `HalDataFile` is the port's own resolution order, first hit wins:

    1. `--data-dir=DIR` (or VP_DATA_DIR)                 the caller's choice
    2. the CWD                                           the DOS rule, and what
                                                         the gates stage into
    3. the directory of the EXECUTABLE (/proc/self/exe)  "run it from anywhere"
    4. <exe dir>/data, <cwd>/data                        the repo's own layout

  A name that is found NOWHERE is COUNTED (`HalDataMissing`) and PRINTED
  (`vp_data: MISSING ...` on stderr) and the port then returns the bare name
  unchanged, so the game's own DOS failure path (Reset + the IOResult gate)
  still decides what happens — exactly as it did in DOS. }
const
  HAL_DATA_MAXDIRS = 8;               { distinct directories searched }
  HAL_DATA_MAXHITS = 8;               { names the resolver resolved (for reporting) }
var
  HalDataDirFlag: string;             { --data-dir=DIR / VP_DATA_DIR ('' = unset) }
  HalDataMissing: LongInt;            { files HalDataFile did NOT find }
  HalDataResolved: array[0..HAL_DATA_MAXHITS - 1] of string;  { 'NAME=PATH' }
  HalDataNResolved: LongInt;
procedure HalDataDirInit;
function  HalDataFile(const Name: string): string;
function  HalDataSearchPath: string;
procedure HalPaletteSetIdx(tab: PByte; n: LongInt);      { INT 10h AX=1002 }
procedure HalPaletteSetDac(idx, r, g, b: Byte);          { INT 10h AX=1010 }
procedure HalPaletteSetDacBlock(tab: PByte; n: LongInt); { INT 10h AX=1012 }
function  MaxAvail: LongInt;                    { the TPC System:0x2B8 call }
{ PORT p29: the TARGET's own Random (System 0x3980:0CC9); RandSeed is the pinned
  var above.  This declaration HIDES System.Random for every unit that uses
  hal_sdl (VALLEY.PAS is the only caller: P01_FillBag's Random(2) and P57's
  Random($14) tile variants), so the spec files keep their verbatim call sites. }
function  Random(Range: Word): Word;

procedure HalVideoGcWrite(idx, val: Byte);
function  HalVideoGcRead(idx: Byte): Byte;
procedure HalVideoGcInit;  { the target's D026D prologue: GC[1]=0 GC[0]=$0F GC[5]=0 }

function  HalVideoInit(const title: PChar; scale: LongInt): LongInt;
procedure HalVideoShutdown;
procedure HalVideoPresent;
procedure HalVideoWriteByte(plane, ofs: LongInt; val, mask: Byte);
function  HalVideoReadByte(plane, ofs: LongInt): Byte;
procedure HalVideoSetPixel(x, y: LongInt; color: Byte);
function  HalVideoGetPixel(x, y: LongInt): Byte;
procedure HalVideoClear(color: Byte);

function  HalInputInit: LongInt;
procedure HalInputPoll;
function  HalInputGet(var scan: Byte): Boolean;  { the next 8042 byte (see below) }
function  HalInputQuit: Boolean;

function  HalTimerInit: LongInt;
function  HalTimerTicks: LongWord; { BIOS-style 18.2 Hz counter }
procedure HalTimerWaitFrame;

function  HalAudioInit: LongInt;
procedure HalAudioBeep(freq_hz, ms: LongInt);
procedure HalAudioShutdown;

{ ------------- the keyboard: the 8042, the INT 9 hook, the BIOS buffer (P3.2) --
  The target has TWO keyboard paths and both are the MACHINE, not the game:

   * the game's own INT 9 handler (`KbdISR`, installed by Drv1962_KbdInstall at
     `SetIntVec(9,@KbdISR)`) reads the 8042 output buffer — `in al,$60`, one
     byte per key event: a MAKE code (< $80) or a BREAK code (code or $80) —
     and writes the game's own KeyHeld/KeyLatch bytes.  Model: HalKbdInstall,
     HalKbdRead (`in al,$60`), HalKbdAck, HalKbdPush (an 8042 output byte:
     SDL key events arrive here, and so do the parity harness's scripted ones).
   * while the game has NOT installed its handler (the title/menu front end,
     `KbdFlag = 0`), the BIOS's own INT 9 handler owns the keyboard and fills
     the BIOS buffer at 0040:001E, which the game reads with `mov ah,7 / int
     $21`.  Model: HalBiosPush (one buffer word = ascii + scancode; an EXTENDED
     key is the pair (0, scancode), which is what DOS hands out for e.g. F1) and
     HalBiosKeyRead (that `mov ah,7 / int $21`, blocking like the original).

  HalKbdService is where the hardware IRQ was: it delivers every pending 8042
  byte to the installed hook (the hook does its own `in al,$60`), or — with no
  hook installed — translates it with the MACHINE's set-1 scancode->ASCII table
  and puts it in the BIOS buffer, which is exactly the chain the original has.
  HalIdle is what a waiting routine calls: it services the keyboard, polls SDL
  and advances the clock (see the tick note below). }
type
  THalKbdHook = procedure;

const
  HAL_KBUF = 64;   { the 8042 output buffer, modelled as a queue }
  HAL_BBUF = 64;   { the BIOS keyboard buffer, 32 words }

var
  HalKbdHooked: Boolean;      { the port's mirror of `SetIntVec(9,@KbdISR)` }
  HalKbdAcks: LongInt;        { the ISR's `out $61` pair + `out $20` PIC EOI }
  HalKbdStalls: LongInt;      { a hook that never read the port (must stay 0) }
  HalKbdPushes: LongInt;      { P5.2: bytes ACCEPTED by HalKbdPush = what a hand
                                produced; the ring itself is HAL_KBUF bytes }
  HalBiosReads: LongInt;      { bytes handed out by HalBiosKeyRead }

procedure HalKbdInstall(h: THalKbdHook);          { the target's SetIntVec(9,...) }
procedure HalKbdRemove;                           { Drv19C0_KbdRemove }
function  HalKbdInstalled: Boolean;
procedure HalKbdPush(sc: Byte);                   { one 8042 output byte }
function  HalKbdRead(var sc: Byte): Boolean;      { `in al,$60` }
function  HalKbdPending: LongInt;
procedure HalKbdService;                          { deliver the pending bytes }
procedure HalKbdAck;                              { the ISR's $61/$20 tail }
procedure HalBiosPush(ascii, sc: Byte);           { one BIOS buffer word }
procedure HalBiosPushSc(sc: Byte);                { a scancode, translated }
function  HalBiosPending: LongInt;
function  HalBiosKeyRead: Byte;                   { `mov ah,7 / int $21` }
function  HalScToAscii(sc: Byte): Byte;           { the machine's set-1 ASCII }
function  HalSdlToSc(code: Word): Byte;           { SDL scancode -> set 1 }

{ ------------- the tick: INT 1C + the PIT + the PC speaker (P3.2/P3.3) --------
  The target's Drv1E24_TimerInstall hooks INT 1C (`SetIntVec($1C,@TimerISR)`)
  after saving the old vector, and TimerISR's first two instructions chain it
  (`pushf / call OldTVec`); Drv1E62_TimerRemove restores it and silences the
  speaker.  `Drv1EDF_WaitTicks` then waits on the INT 1C tick count, so the
  clock IS game-visible state and the port keeps it explicit:

   * HalTimerInstall/HalTimerRemove = the two vectors; HalTickService fires the
     hook once (one BIOS tick, 18.2065 Hz — the target never reprograms the PIT
     channel 0: TimerISR only ever writes $43/$42, i.e. channel 2, the speaker);
   * HalTickChain = the chained old vector's work (the target's `pushf / call
     OldTVec`): the port's BIOS has no resident tick handler to call, and
     nothing in the game reads what it does, so the model counts the call;
   * HalIdle advances the clock while a routine spins.  Two clock sources:
     the wall clock (interactive: 18.2065 ticks/s, the real rate) and, with
     HalTimerFreeRun(True), one tick per HalIdle — the deterministic mode the
     parity harness needs, where the tick cadence must depend on the GAME's own
     calls, not on how fast the host happens to run. }
type
  THalTickHook = procedure;

var
  HalTickHooked: Boolean;      { the port's mirror of `SetIntVec($1C,...)` }
  HalTickChainCalls: LongInt;  { the target's `pushf / call OldTVec` }
  HalTickFired: LongInt;       { BIOS ticks delivered to the hook }

procedure HalTimerInstall(h: THalTickHook);
procedure HalTimerRemove;
function  HalTimerInstalled: Boolean;
procedure HalTickChain;
procedure HalTickService;
function  HalTimerFreeRun(on: Boolean): Boolean;  { returns the previous mode }
function  HalTimerVirtual: Boolean;
procedure HalIdle;           { service input + the clock while a wait spins }

{ the PIT + the speaker: the target's TimerISR/Drv1E62 write channel 2 through
  `out $43` (mode byte $B6) then `out $42` twice (divisor lo, hi) and gate the
  speaker through port $61 bit 0/1 (`or 3` on, `and $FC` off).  The port keeps
  the same registers as real state, LOGS every write (the P3.3 gate compares the
  sequence) and turns the gate into an audible square wave at 1,193,182/divisor. }
const
  HAL_PITLOG = 4096;
  { P8.1: ONE BIOS tick's worth of the speaker's own sample stream:
      HAL_AUD_HZ * 65536 / HAL_PIT_HZ = 22,050 * 65,536 / 1,193,182 = 1211.1
    The BIOS tick IS the 8253's channel 0 wrapping at 65,536 counts, so a tick is
    exactly 65,536 / 1,193,182 s and ONE TICK is the audible model's quantum: it is
    the INT 1Ch body, which is where every gate/divisor write of the game happens. }
  HAL_AUD_TICK_SAMPLES = 1211;
var
  HalSpeakerPort: Byte;          { the modelled port $61 }
  HalSpeakerGateOn: Boolean;
  HalSpeakerFreq: LongInt;       { Hz the gate is currently sounding at }
  HalSpeakerGates: LongInt;      { P3.3: how many times the gate went ON
                                   (`or 3`) - the port's own rising-edge count,
                                   so a replay can prove the speaker really was
                                   exercised and not merely left silent }
  HalPitWrites_Total: LongInt;   { writes logged (kept: first HAL_PITLOG of them) }
  HalSpkSamples: LongInt;        { P8.1: samples the audible model has produced }
  HalSpkVoiced: LongInt;         { of those: produced while the gate was ON }

function  HalSpeakerPortRead: Byte;              { `in al,$61` }
procedure HalSpeakerPortWrite(v: Byte);          { `out $61,al` }
procedure HalPitWrite(port, val: Byte);          { `out $43/$42` }
function  HalPitWriteCount: LongInt;
function  HalPitLogPortAt(i: LongInt): Byte;
function  HalPitLogValAt(i: LongInt): Byte;
procedure HalPitLogClear;
procedure HalPitLogClearWrites;   { P8.1: clears the WRITE LOG only.  The divisor
                                    REGISTER is hardware: it survives a tick
                                    boundary, and a replay that resets it can
                                    never see a note that outlives its own
                                    reprogramming (the target only re-programs
                                    the chip when the divisor CHANGED). }
{ P8.1: the AUDIBLE model.  ONE generator - the live device path (HalAudioSync)
  and the gate (`tools/vectors/pit_test.pas`) both call it - so what a gate
  measures on the samples IS what a player hears.  Fills `n` samples from the
  current (gate, divisor) state, returns n. }
function  HalSpeakerFill(dst: PSmallInt; n: LongInt): LongInt;
procedure HalAudioSync;                          { the live device pump }

{ the composed 320x200 indexed frame, for headless parity dumps/hashes }
function  HalFrameBuffer: PByte;

{ ---- P4.1: the $B800 TEXT screen -- the ERRB error screen's target ---------
  P07_CheckVideo paints a 4,000 B image (ERRSCREENDATA, the `{$L ERRB.OBJ}`
  segment) into B800:0, the CGA/MDA TEXT buffer.  That is text memory, NOT the
  EGA planes the oracle's recorder dumps, so this side channel cannot appear in
  the trace at all; the HAL models the buffer so the write keeps a real target
  and a gate can compare its bytes with the linked ERRB image.  80 x 25 x 2. }
const
  HAL_TEXT_BYTES = 4000;
var
  HalTextScreen: array[0..HAL_TEXT_BYTES - 1] of Byte;
  HalTextWrites: LongInt;      { HalTextScreenWrite calls that copied bytes }
  HalTextOverruns: LongInt;    { a write longer than the screen (stays 0) }
procedure HalTextScreenWrite(src: Pointer; n: LongInt);

{ ---- P4.1: the env-gated port-side BOOT DUMP (see tools/boot_gate.py) ------
  `VP_BOOT_DUMP=<dir>` arms it and `VP_BOOT_DUMP_AT=<n>` picks WHICH BIOS key
  read dumps (default 1).  The boot path's key reads are its observable stages:

    1  HLP.H0859_KeyPause's first read — the title art is rendered (H07D5
       decoded TITELD into the planes) and the original is waiting for a key;
       this is the state the oracle's trace frame 0 shows.
    3  P07_CheckVideo's read — the ERRB screen image has been written to the
       $B800 text buffer and H0871 restored the video mode.

  `VP_BOOT_KEYS=3B,39` pushes those scancodes into the BIOS buffer at startup
  (the same injection the DOS harness used), which is what lets a headless run
  reach read 3. }
function  HalBootDumpDir: string;
procedure HalBootDump(const why: string);
procedure HalBootKeys;          { VP_BOOT_KEYS -> the BIOS buffer (scripted input) }
procedure HalSaveRawFile(const path: string; var b; n: LongInt);

{ ---- P4.3: the DGROUP IMAGE and the port's own TRACE WRITER -----------------
  The oracle's recorder (`tools/oracle/REC.PAS`) dumps the game's DGROUP
  0x0000..0xBFFF plus the four EGA planes (two 8192-B window pages each) once per
  BIOS INT 1Ch tick: `record_bytes = 114688`, and `tools/vp_trace.py` /
  `tools/first_divergence.py` read it.  For the compare tool to see the two
  timelines as the SAME addresses, the port has to name the same offsets for the
  same state — and in DOS those offsets were the compiler's own, fixed for the
  whole run, because every game global lived in DGROUP.

  So the port keeps them there too: `HalDgroup` IS the target's DGROUP image and
  the spec's globals are declared `absolute HalDgroup[<the target's own offset>]`
  (`tools/pin_dgroup.py` writes those declarations; every offset is one the
  decompilation recovered as an instruction operand and `docs/dgroup_map.py`
  already listed).  A pinned object therefore cannot drift, and `HalDgCheck`
  proves at STARTUP that each one landed where the target had it — a wrong pin is
  a counted failure, never a silent state corruption.

  Not modelled (measured, and named in the trace header): the objects whose host
  representation has no 4-byte DOS counterpart — `VecTab` (a native procedure
  table; the target's entries are U1-bank far thunks) and the four host pointers
  that stay in FPC storage.  Their target ranges are published as unmodelled
  ranges so a comparison can name them instead of drowning a real diff in them.
  `tools/pin_dgroup.py` writes `docs/DGROUP_MAP.tsv` (offset, len, object, class,
  source) — the authoritative list, generated from the same table it pins from. }
const
  HAL_DGROUP_BYTES = $C000;   { the recorder's record covers DS:0x0000..0xBFFF }

var
  HalDgroup: array[0..HAL_DGROUP_BYTES - 1] of Byte;
  { PORT p29: the TARGET's own System.RandSeed, in the target's OWN DGROUP slot.
    The port must NOT use FPC's Random: the ORIGINAL's boot fill
    `BagWords[i] := Random(2)` (P01_FillBag) and P57's tile variants are pure
    functions of this sequence, and FPC's generator diverged from the ORIGINAL's
    on 52 of the 101 words.  Type/width = the target's (4 B at DS:0x0A96, the
    RTL's own `A1 96 0A` / `A3 96 0A` operands); the function beside its body
    below carries the code citation, the measurement and the validation
    (101/101 BagWords + the seed the ORIGINAL left behind, 0xBF148B2D). }
  RandSeed: LongWord absolute HalDgroup[$0A96];
  HalDgChecks: LongInt;       { HalDgCheck calls }
  HalDgCheckFail: LongInt;    { pins that did NOT land on the target's offset }
  HalDgModelled: LongInt;     { bytes of the image covered by a pinned object }
  HalDgUnmodelled: LongInt;   { bytes published as unmodelled }

procedure HalDgCheck(ofs: LongInt; p: Pointer; len: LongInt);  { the pinning gate }
procedure HalDgPut(ofs: LongInt; src: Pointer; n: LongInt);    { load image bytes }
procedure HalDgPutStrPadded(ofs: LongInt; src: Pointer; count, slot: LongInt);
  { PORT P4.5: load a typed constant of String[n] in the TARGET's own layout.

    MEASURED (P4.3's own trace vs the ORIGINAL, `tools/first_divergence.py`):
    TP 6.0 laid `LevelNames: array[0..31] of String[10]` out as
    [length byte][the n characters][the unused tail ZERO-filled] -- the
    original's DS:0002 reads `05 52 45 53 45 54 00 00 00 00 00` for 'RESET'.
    FPC's own constant image pads the tail with SPACES instead (same length
    byte and same characters, so the string VALUE is identical), which was 111
    of the 291 bytes the port's first trace differed by.  The DOS loader
    copied the target's form into DGROUP; this is that loader step, from the
    port's own constant: slot = n+1 bytes, length byte, min(length, n)
    characters, then zeros. }

{ the trace: the SAME container as the oracle's (`#VPTRACE` header, 114,688-B
  records, a 64-B `VPEND` trailer), written from the port's own tick —
  `HalTickService`, i.e. the point where the original's INT 1Ch handler ran. }
const
  HAL_TRACE_HDR  = 2048;
  HAL_TRACE_REC  = 114688;
  HAL_TRACE_DG   = $C000;
  HAL_TRACE_PAGE = $2000;
  HAL_TRACE_KEYS = 1024;      { scripted input events (the oracle's KEYS.TXT form).
                                P5.0: 64 -> 1024.  A GAME-EVENT play script is ~2
                                events per walked cell plus a pulse train, so the
                                old 64-event budget cannot hold a scripted level
                                walk.  Keep this EQUAL to REC.PAS's MaxKeys. }
  HAL_TRACE_ECHOMAX = 24;     { the header echo's cap (REC.PAS EchoMax) }

var
  HalTraceArmed: Boolean;
  HalTraceWant: LongInt;      { ticks requested (0 = record until told to stop) }
  HalTraceWrote: LongInt;     { records written }
  HalTraceEvents: LongInt;    { scripted input events fired }
  HalTracePath: string;
  HalTraceKeyFile: string;

procedure HalTraceSetup;                       { parse --trace-out/--frames/--keys }
procedure HalTraceTick;                        { one record (called by HalTickService) }
procedure HalTraceFinish(const why: string);   { trailer + close (+ Halt at the limit) }

implementation

uses SysUtils, BaseUnix, sdl2;

{ PORT P4.2 (p25): leave the process WITHOUT running FPC's exit procedures — the
  C runtime's _exit(2).  See HalTraceFinish for why the trace path needs it
  (Halt -> SDL's teardown spins on this box once the game has opened the audio
  device).  The binary already links libc through SDL2, so `external 'c'` is free. }
procedure CExit(code: LongInt); cdecl; external 'c' name '_exit';

procedure HalExitNow(code: LongInt);
begin
  CExit(code);
end;

var
  i: LongInt;
  { QUEUE M5 (A5/A6): the tick suffix the placement banner carries when a trace is armed }
  HalTickField: string = '';
  Win: TSDLWindow = nil;
  Ren: TSDLRenderer = nil;
  Tex: TSDLTexture = nil;
  FB: array[0..HAL_VW * HAL_VH - 1] of Byte;
  { the pre-P4.6 parity view: FB above is the 320x200 EGA page view the HAL
    self-check hashes (`make smoke`, unchanged since P0.4) — the entry point is
    HalFrameBuffer.  The DISPLAY path has its own, mode-sized frame: }
  DispIdx: array[0..HAL_DW_MAX * HAL_DH_MAX - 1] of Byte;   { indexed, geometry-sized }
  DispRGBA: array[0..HAL_DW_MAX * HAL_DH_MAX - 1] of LongWord; { ARGB8888 upload }
  DispW: LongInt = 0;
  DispH: LongInt = 0;
  TexW: LongInt = 0;                       { the texture's current size }
  TexH: LongInt = 0;
  HalWinScale: LongInt = 3;
  HalScaleGiven: Boolean = False;      { --scale=/HAL_VSCALE was given explicitly }
  { the fullscreen feature (Alt+Enter + the 1x flag): HalFullscreen is the LIVE
    state, HalFullscreenWant what the flags asked for at startup, and
    HalSwallowEnter remembers that the Alt+Enter chord's own key-up must not be
    fed to the guest (the ISR would otherwise see a BREAK for a key it never saw
    pressed). }
  HalFullscreen: Boolean = False;
  HalFullscreenWant: Boolean = False;
  HalSwallowEnter: Boolean = False;
  { whole-pixel-only scaling (--integer): off by default, because a 640x480 mode on
    a 768-line panel affords only ONE whole multiple, which would show a small
    centred picture in fullscreen.  Default fullscreen FILLS the screen
    aspect-correctly and letterboxes, still with nearest-neighbour sampling, so
    edges stay crisp; --integer gives strict whole pixels instead. }
  HalIntegerScale: Boolean = False;
  { OVERSCAN (--overscan): use the FULL SCREEN as the drawing area instead of
    scaling the game's screen to fit it.  FULLSCREEN ONLY — in a window the window
    IS the content, so there is nothing beyond it to overscan (user, 2026-10-16).
    The stage is anchored at the screen's TOP-LEFT (the miner starts at the stage's
    top-left, so he starts at the screen's top-left) and the HUD strip goes to the
    screen's bottom, centred. }
  { the mode the LEVEL screen uses — kept only as documentation of what the level looks
    like; the actual gate is HalLevelStamp, because the announcement screen shares it }
  HAL_LEVEL_MODE: Byte = $0D;
  HalLevelSeen: LongInt = -1;          { unused: the sticky flag replaced the stamp }
  HalLastPlacement: LongInt = 0;       { 0 none, 1 plain, 2 overscan — to reprint the banner
                                         when the DECISION changes, not only on a mode change }
  HalOverscan: Boolean = False;
  HalOverscanNoted: Boolean = False;   { the "fullscreen only" notice, said once }
  HalOverscanStageCentred: Boolean = False; { the last overscan decision: stage centred or top-left }
  { VP_PRESENT_DUMP=<file>: write what the PRESENT path drew as a binary PPM (P6), read
    back from the renderer's own target.  MEASURED reason it exists: an `xwd` capture of a
    fullscreen window is NOT that window's picture — with a window manager the desktop's
    other windows stay above it, so the capture shows THEM, and two sessions were spent
    measuring the wrong thing.  SDL_RenderReadPixels asks SDL directly, so the dump is what
    the port composed, independent of any X capture.  Off unless the variable is set. }
  HalPresentDump: string;
  { VP_PLANE_DUMP=<file>: the four EGA planes' RAW bytes (HAL_PLANE_SPAN each in the plain path,
    the mod's own larger HAL_EXT_PLANE_SPAN with --overscan -- QUEUE F3), written at the
    same cadence as the frame dump.  Comparing these between two runs says WHICH plane and WHICH
    rows differ, which a composed-colour comparison cannot: the compose collapses four planes into
    one pixel value, so a plane swapped or offset by a page looks like "wrong colours" and nothing
    more.  This is the instrument for the extended-view mod's addressing work (docs/EXTVIEW.md). }
  HalPlaneDump: string;
  { the game's screen host pointer, published by DRV's ScreenPtrLoad so this unit can print WHERE
    the glyph path actually writes (see HalPlaneDumpWrite) }
  ScreenPtrVal: Pointer;
  HalAddrPrinted: Boolean = False;
  HalPresentDumpDone: Boolean = False;
  HalPresentFrames: LongInt = 0;
  HalPresentDumpEvery: LongInt = 30;
  { the first row of the HUD strip inside the game's own screen.  0 = the measured
    default for the level screen: 160, where the game's own HUD panel starts (the map is the
    160 rows above it, 20x10 tiles of 16 px).  `--hud-row=N` overrides it. }
  HalHudRow: LongInt = 0;
  HalHudRowGiven: Boolean = False;
  Headless: Boolean = False;

  { the two keyboard byte streams (see the interface note) + the two hooks }
  KbdHook: THalKbdHook = nil;
  TickHook: THalTickHook = nil;
  KbdQ: array[0..HAL_KBUF - 1] of Byte;   { 8042 output bytes }
  KbdH, KbdT, KBufN: LongInt;
  BioQ: array[0..HAL_BBUF - 1] of Byte;   { BIOS buffer bytes (ascii, scancode) }
  BioH, BioT, BioN: LongInt;
  FreeRun: Boolean = False;               { HalTimerFreeRun: tick per HalIdle }
  HalClockProbeMs: LongInt = 0;           { VP_CLOCK_PROBE=<ms> (P4.7) }
  HalClockProbeT0: LongWord = 0;
  HalClockProbeTicks0: LongInt = 0;
  QuitFlag: Boolean = False;

  { the PIT channel 2 + the port $61 register (see the interface note) }
  PitCh2Mode, PitCh2Bytes, PitCh2Lo, PitCh2Hi: Byte;
  PitCh2Div: LongInt = 0;
  PitLogPort: array[0..HAL_PITLOG - 1] of Byte;
  PitLogVal: array[0..HAL_PITLOG - 1] of Byte;

  Ticks: LongWord = 0;
  LastMs: LongWord = 0;
  TickAcc: Double = 0;
  FPS: Double = 70.0;

  AudioDev: TSDLAudioDeviceID = 0;
  AudioTried: Boolean = False;
  AudioOff: Boolean = False;
  AudioFreq: LongInt = 0;        { P8.1: what the DEVICE gave us (diagnostics) }
  AudioChannels: LongInt = 0;
  AudioSamples: LongInt = 0;

  { P8.1: the audible model's own state (see HalSpeakerFill).  The phase is carried
    in 8253 INPUT-CLOCK units and the level is the sample being emitted, so the
    generator is stateless except for these two - which is what makes it callable
    once per tick by the gate and once per few ms by the device pump. }
  HalSpkPhase: LongInt = 0;      { 0 .. threshold-1, HAL_PIT_HZ units }
  HalSpkLevel: LongInt = 1;      { +1 / -1 }
  HalAudMsRef: LongWord = 0;     { the pump's own wall-clock cursor }
  HalAudQueued: LongInt = 0;     { samples handed to the device (diagnostic) }
  HalAudForce: Boolean = False;  { P8.1: the self-test's own switch - the only way
                                   to pump inside a Headless/free-run process, so
                                   the DEVICE path can be measured at all }

const
  HAL_TICK_HZ = 18.2065;
  HAL_AUD_HZ = 22050;
  HAL_PIT_HZ = 1193182;   { the 8253's input clock: divisor = HAL_PIT_HZ / Hz }
  HAL_SPK_AMP = 6000;     { the square wave's amplitude, 16-bit signed }
  HAL_AUD_BURST = 4096;   { most samples in one Fill+QueueAudio call }
  HAL_AUD_MAXFILL = 11025;{ never queue more than 0.5 s ahead of a stalled game }

  { PORT P4.6c: A BIOS TEXT-MODE SET INSTALLS A DEFAULT DAC TABLE, and the
    ORIGINAL's own two available measurements of "what palette is that" DISAGREE
    IN WHAT THEY SHOW — so this unit now models BOTH, each under its own name,
    instead of conflating them:

      (a) THE DAC ITSELF — `BiosTextDac` below: what a read of the hardware
          (ports 3C7/3C9) returns, i.e. the state the recorder samples.
          MEASURED in a KEYED oracle run (a run that gets past the title's key
          pause), `../valley-port-work/p16/trace_f1bios_400.bin`:
            dac_frame0 = the TITELD loader's own table (frames 0..10, mode $12),
            dac_changes=2 first_change_frame=0000000B,
            dac_last  = `00 00 00 | 00 00 2A | 00 2A 00 | 00 2A 2A | 2A 00 00 |
                         2A 00 2A | 2A 15 00 | 2A 2A 2A` TWICE (6-bit values) —
          the EGA-style table whose entries 8..15 REPEAT 0..7.  Frame 11 is
          exactly H0871's `H0054_SetMode(Orig)` (the $03 restore after the key
          pause, HLP.PAS:1074), so this is what the target's DAC holds from then
          on.  A no-input run never reaches the restore (`dac_changes=0`,
          `../valley-port-work/p3/p3_6_trace_dac.bin`) and keeps the loader's
          table over all 400 ticks — that run is the ORIGINAL's own sampling of
          the instant the port's H0859 key pause is at.
      (b) WHAT THE TEXT SCREEN LOOKS LIKE — `VgaTextPal`: DOSBox-X renders a
          text mode from the STANDARD VGA text palette (indices 8..15 BRIGHT),
          MEASURED in p26 from the ORIGINAL's own WINDOW: the ERRB screen's $DB
          cells with attributes $09/$0F/$0E/$0A/$07/$0C come out
          (0x15,0x15,0x3F) / (0x3F,0x3F,0x3F) / (0x3F,0x3F,0x15) /
          (0x15,0x3F,0x15) / (0x2A,0x2A,0x2A) / (0x3F,0x15,0x15) in 6-bit DAC
          values (`make display` V2 gates it: 0 of 256,000 pixels).

    P4.6c FIXES THE CONFLATION: until this round `HalVideoSetMode` installed (b)
    into `HalPalette`, so the port's modelled DAC STATE was the screen's bright
    table — MEASURED: both `make title` V3 and `make dac` V3 read 32/48 B away
    from the table the original actually held.  Now (a) goes into `HalPalette`
    (the DAC, compared against the recorder's readback) and (b) is used by the
    PRESENTER for text modes only (`HalDispColour`).  Graphics modes get no
    table here: the game loads its own DAC right after those sets. }
  BiosTextDac: array[0..15, 0..2] of Byte = (
    (0,0,0), (0,0,42), (0,42,0), (0,42,42), (42,0,0), (42,0,42), (42,21,0), (42,42,42),
    (0,0,0), (0,0,42), (0,42,0), (0,42,42), (42,0,0), (42,0,42), (42,21,0), (42,42,42));
  VgaTextPal: array[0..15, 0..2] of Byte = (
    ( 0, 0, 0), ( 0, 0,42), ( 0,42, 0), ( 0,42,42), (42, 0, 0), (42, 0,42), (42,21, 0), (42,42,42),
    (21,21,21), (21,21,63), (21,63,21), (21,63,63), (63,21,21), (63,21,63), (63,63,21), (63,63,63));

  { the MACHINE's scancode set 1 -> ASCII translation (the BIOS's own table; the
    game carries its own copy at DS:0x9A8 for the latch path, which differs only
    in a few region-specific printable entries and marks every extended key
    $01).  A 0 means "extended key": DOS hands those out as the pair
    (0, scancode), which is what the game's LineReader turns into #0 + Chr(sc). }
  ScAscii: array[0..$58] of Byte = (
    $00,$1B,$31,$32,$33,$34,$35,$36,$37,$38,$39,$30,$2D,$3D,$08,$09,
    $71,$77,$65,$72,$74,$79,$75,$69,$6F,$70,$5B,$5D,$0D,$00,$61,$73,
    $64,$66,$67,$68,$6A,$6B,$6C,$3B,$27,$60,$00,$5C,$7A,$78,$63,$76,
    $62,$6E,$6D,$2C,$2E,$2F,$00,$2A,$00,$20,$00,
    $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,
    $00,$00,$00,$00,$00,$2D,$00,$00,$00,$2B,
    $00,$00,$00,$00,$00,$00,$00,$00,$00,$00);

  { SDL scancode -> set 1 (hal_sdl is the machine layer, so the translation
    belongs here; SDL's values are USB-HID derived, the game's are set 1). }
  SdlSc: array[0..255] of Byte = (
    $00,$00,$00,$00,$1E,$30,$2E,$20,$12,$21,$22,$23,$17,$24,$25,$26,
    $32,$31,$18,$19,$10,$13,$1F,$14,$16,$2F,$11,$2D,$15,$2C,$02,$03,
    $04,$05,$06,$07,$08,$09,$0A,$0B,$1C,$01,$0E,$0F,$39,$0C,$0D,$1A,
    $1B,$2B,$00,$27,$28,$29,$33,$34,$35,$3A,$3B,$3C,$3D,$3E,$3F,$40,
    $41,$42,$43,$44,$57,$58,$00,$46,$00,$52,$47,$49,$53,$4F,$51,$4D,
    $4B,$50,$48,$45,$35,$37,$4A,$4E,$1C,$4F,$50,$51,$4B,$4C,$4D,$47,
    $48,$49,$52,$53,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,
    $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,
    $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,
    $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,
    $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,
    $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,
    $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,
    $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,
    $1D,$2A,$38,$00,$1D,$36,$38,$00,$00,$00,$00,$00,$00,$00,$00,$00,
    $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00);


function EnvOn(const name: string): Boolean;
var v: string;
begin
  v := GetEnvironmentVariable(name);
  Result := (v <> '') and (v <> '0');
end;

{ `--Nx` (e.g. --1x, --2x, --4x): the scale shorthand the user expects.  MEASURED
  reason it exists: `--2x` used to fall through the parser UNNOTICED, and because an
  unparsed flag means "no explicit scale", fullscreen then did what it does with no
  flag at all — filled the screen — so the picture "stretched" and nothing said why.
  An unknown option is now reported (see the loop in HalVideoInit). }
function HalParseNx(const s: string; var n: LongInt): Boolean;
var t: string; i: LongInt; ok: Boolean;
begin
  Result := False;
  if (Length(s) < 4) or (s[1] <> '-') or (s[2] <> '-') or (s[Length(s)] <> 'x') then Exit;
  t := Copy(s, 3, Length(s) - 3);
  ok := t <> '';
  for i := 1 to Length(t) do
    if (t[i] < '0') or (t[i] > '9') then ok := False;
  if not ok then Exit;
  n := StrToIntDef(t, 0);
  Result := n >= 1;
end;

function HalVideoInit(const title: PChar; scale: LongInt): LongInt;
var s: string; i, nn: LongInt;
begin
  { PORT P4.6(b3) — THE TRAP THIS RENAMING CLOSES (measured in p26, fixed in p27):
    this var used to be called `Scale`, and FPC is CASE-INSENSITIVE, so inside THIS
    function every `Scale` was the PARAMETER `scale` (TP6/FPC both resolve the
    innermost declaration): `if scale > 0 then Scale := scale` was a self-assignment
    and `Scale := StrToIntDef(s, Scale)` wrote the parameter, so the unit's own
    default NEVER changed — HAL_VSCALE was silently ignored and the window was always
    sized Scale=3 (p26's instrumented bisect: `HAL_VSCALE=[1] Scale_in=3`,
    `enter HalFarClear Scale=3` from a callee, `end of HalVideoInit Scale=1` from the
    caller — "the identifier does not read the same storage inside every procedure").
    The variable is now `HalWinScale`, which no parameter can shadow by accident. }
  if scale > 0 then HalWinScale := scale;
  s := GetEnvironmentVariable('HAL_VSCALE');
  if s <> '' then
  begin
    HalWinScale := StrToIntDef(s, HalWinScale);
    HalScaleGiven := True;
  end;
  HalFullscreenWant := EnvOn('HAL_VFULLSCREEN');
  HalPresentDump := GetEnvironmentVariable('VP_PRESENT_DUMP');
  { VP_PRESENT_DUMP_EVERY=N: every Nth present is written (30 by default).  N=1 makes the dump
    deterministic — the file then holds the FINAL presented frame, so two runs that end at the
    same tick can be compared without guessing which present each file caught. }
  HalPresentDumpEvery := StrToIntDef(GetEnvironmentVariable('VP_PRESENT_DUMP_EVERY'), 30);
  if HalPresentDumpEvery < 1 then HalPresentDumpEvery := 1;
  HalPlaneDump := GetEnvironmentVariable('VP_PLANE_DUMP');
  { THE DISPLAY OPTIONS (`--k=v` / `--Nx`, the same single-argument shape as --data-dir,
    so the spec's own positional ParamStr(1..3) keep their places):
      --scale=N     the window's integer scale; 1 = pixel-perfect 1:1 pixels
      --Nx          the same, as a shorthand (--1x, --2x, --3x, ...)
      --fullscreen  START in fullscreen (Alt+Enter toggles it any time)
      --integer     fullscreen scales by whole multiples only
      --overscan    FULLSCREEN only: draw the stage at the screen's TOP-LEFT and
                    the HUD strip at the screen's BOTTOM (centred), instead of
                    scaling the game's screen to fit
      --hud-row=N   the HUD panel's first row inside the game's screen (default 160 — the
                    row the level's HUD panel starts at; the map is the 160 rows above it)
    Every one of these RETAINS its size in fullscreen: an explicit scale is honoured
    there exactly (centred on black), and only a run with NO scale flag fills the
    screen.  Parsed HERE rather than in HalTraceSetup: the window is created below,
    and HalTraceSetup only ever runs when a trace is being recorded. }
  for i := 1 to ParamCount do
  begin
    s := ParamStr(i);
    if Pos('--scale=', s) = 1 then
    begin
      HalWinScale := StrToIntDef(Copy(s, 9, 255), HalWinScale);
      HalScaleGiven := True;
    end
    else if HalParseNx(s, nn) then
    begin
      HalWinScale := nn;
      HalScaleGiven := True;
    end
    else if s = '--fullscreen' then HalFullscreenWant := True
    else if s = '--integer' then HalIntegerScale := True
    else if s = '--overscan' then
    begin
      { --overscan ENFORCES fullscreen (user, 2026-10-16): it is a fullscreen feature by
        definition — in a window the window IS the content — so asking for overscan is asking
        for fullscreen in the same breath.  Alt+Enter can still leave fullscreen at runtime,
        in which case the layout falls back to the centred one with a notice. }
      HalOverscan := True;
      HalFullscreenWant := True;
    end
    else if Pos('--hud-row=', s) = 1 then
    begin
      HalHudRow := StrToIntDef(Copy(s, 11, 255), 0);
      HalHudRowGiven := True;
      if HalHudRow < 1 then HalHudRow := 0;
    end
    else if (Pos('--trace-out=', s) = 1) or (Pos('--frames=', s) = 1) or
            (Pos('--keys=', s) = 1) or (Pos('--data-dir=', s) = 1) then
      { parsed elsewhere (HalTraceSetup / HalDataDirInit) — known, nothing here }
    else if (Length(s) > 2) and (s[1] = '-') and (s[2] = '-') then
    begin
      { LOUD: an option nobody parses used to vanish silently, and the display then
        behaved as if no flag had been given at all — the confusion this closes }
      Writeln('vp_display: WARNING: unrecognised option ', s, ' — known: --scale=N, ',
              '--1x/--2x/... (the scale), --fullscreen, --integer');
      Flush(Output);
    end;
  end;
  if HalWinScale < 1 then HalWinScale := 1;
  { QUEUE M2: the mod's screen buffer decision is taken HERE, once the flags are known and BEFORE
    the game allocates its screen (`X022F_HeapAlloc`).  It is a property of the RUN, not of the
    current frame: the buffer's plane stride must not change while the game holds pointers
    derived from it.  --overscan implies fullscreen, and the viewport/reserved neither. }
  HalScrMod := HalOverscan and HalFullscreenWant;
  Headless := EnvOn('HAL_VHEADLESS') or
              (GetEnvironmentVariable('SDL_VIDEODRIVER') = 'dummy');
  { PORT P4.6(b): the text modes cannot be drawn without the MACHINE's character
    generator (the video BIOS ROM) — see HalFontLoad / tools/oracle/build_font.sh }
  HalDataDirInit;   { PORT P4.8: resolve the data dirs BEFORE anything loads }
  HalFontLoad;
  HalPalette[0][0] := 0;   HalPalette[0][1] := 0;   HalPalette[0][2] := 0;
  HalPalette[1][0] := 0;   HalPalette[1][1] := 0;   HalPalette[1][2] := 170;
  HalPalette[2][0] := 0;   HalPalette[2][1] := 170; HalPalette[2][2] := 0;
  HalPalette[3][0] := 0;   HalPalette[3][1] := 170; HalPalette[3][2] := 170;
  HalPalette[4][0] := 170; HalPalette[4][1] := 0;   HalPalette[4][2] := 0;
  HalPalette[5][0] := 170; HalPalette[5][1] := 0;   HalPalette[5][2] := 170;
  HalPalette[6][0] := 170; HalPalette[6][1] := 85;  HalPalette[6][2] := 0;
  HalPalette[7][0] := 170; HalPalette[7][1] := 170; HalPalette[7][2] := 170;
  HalPalette[8][0] := 85;  HalPalette[8][1] := 85;  HalPalette[8][2] := 85;
  HalPalette[9][0] := 85;  HalPalette[9][1] := 85;  HalPalette[9][2] := 255;
  HalPalette[10][0] := 85; HalPalette[10][1] := 255;HalPalette[10][2] := 85;
  HalPalette[11][0] := 85; HalPalette[11][1] := 255;HalPalette[11][2] := 255;
  HalPalette[12][0] := 255;HalPalette[12][1] := 85; HalPalette[12][2] := 85;
  HalPalette[13][0] := 255;HalPalette[13][1] := 85; HalPalette[13][2] := 255;
  HalPalette[14][0] := 255;HalPalette[14][1] := 255;HalPalette[14][2] := 85;
  HalPalette[15][0] := 255;HalPalette[15][1] := 255;HalPalette[15][2] := 255;
  { PORT P4.6c: the screen channel starts at the same BIOS default (see HalScrPal) }
  for i := 0 to 15 do
  begin
    HalScrPal[i][0] := HalPalette[i][0];
    HalScrPal[i][1] := HalPalette[i][1];
    HalScrPal[i][2] := HalPalette[i][2];
  end;

  HalMapMask := $0F;      { the mode-set default: all four planes }
  HalDisplayPage := 0;
  HalVideoModeReg := $03; { the DOS default the game reads before it sets $12 }
  HalFarClear;            { no data bank is loaded yet (P3.1's registry) }
  for i := 0 to 16 do HalPalIdx[i] := Byte(i);
  HalWinFallbacks := 0;
  HalHeapAvail := $7FFFFFF0;  { see HalMaxAvail }
  for i := 0 to 8 do HalGc[i] := 0;

  if SDL_InitSubSystem(SDL_INIT_VIDEO) <> 0 then Exit(-1);
  if Headless then Exit(0);
  Win := SDL_CreateWindow(title, SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,
                          HAL_VW * HalWinScale, HAL_VH * HalWinScale, SDL_WINDOW_SHOWN);
  if Win = nil then Exit(-1);
  Ren := SDL_CreateRenderer(Win, -1, SDL_RENDERER_ACCELERATED);
  if Ren = nil then Ren := SDL_CreateRenderer(Win, -1, 0);
  if Ren = nil then Exit(-1);
  { PIXEL-PERFECT PRESENTATION, established before anything is drawn:
    `SDL_RENDER_SCALE_QUALITY=0` selects NEAREST-NEIGHBOUR sampling (the default is
    linear, which blurs every pixel edge).  The destination rectangle is computed by
    the port itself (HalDispDstRect) and SDL's logical-size rescaling is DISABLED
    (0,0) so nothing scales the image behind the port's back: only that way can
    `--1x` stay exactly 1:1 in fullscreen instead of being stretched to fill. }
  SDL_SetHint('SDL_RENDER_SCALE_QUALITY', '0');
  SDL_RenderSetIntegerScale(Ren, 0);
  SDL_RenderSetLogicalSize(Ren, 0, 0);
  Tex := SDL_CreateTexture(Ren, SDL_PIXELFORMAT_ARGB8888, 1 {STREAMING}, HAL_VW, HAL_VH);
  if Tex = nil then Exit(-1);
  if HalFullscreenWant then
  begin
    SDL_SetWindowFullscreen(Win, SDL_WINDOW_FULLSCREEN_DESKTOP);
    HalFullscreen := True;
  end;
  Result := 0;
end;

procedure HalVideoShutdown;
begin
  if Tex <> nil then SDL_DestroyTexture(Tex);
  if Ren <> nil then SDL_DestroyRenderer(Ren);
  if Win <> nil then SDL_DestroyWindow(Win);
  Tex := nil; Ren := nil; Win := nil;
end;

{ ---------------- the A000 window and the sequencer Map Mask ----------------

  Every copy the game makes into video memory is `set map mask, then Move`.
  The port keeps that order but the destination pointer comes from HalWinPtr
  instead of the literal `Ptr($A000, x)`, so the byte lands in the plane the
  mask selected, at window offset x — exactly the target's addressing. }

function HalSeqMapMask(mask: Byte): Byte;
begin
  Result := HalMapMask;
  HalMapMask := mask;
end;

function HalMapPlane: LongInt;
var p: LongInt; n: LongInt;
begin
  n := 0;
  for p := 0 to 3 do
    if (HalMapMask and (1 shl p)) <> 0 then n := n + 1;
  if n <> 1 then Exit(-1);          { 0 or several planes: not a single view }
  for p := 0 to 3 do
    if (HalMapMask and (1 shl p)) <> 0 then Exit(p);
  Result := -1;
end;

function HalWinSpan: LongInt;
begin
  { QUEUE F3: THE WINDOW'S OWN BOUND.  While the mod is armed the window carries the mod's TWO
    display pages, 2 x HAL_EXT_PAGE_BYTES = 70,656 B (the second page runs past the original's
    own 65,536-B window — that is what lets a 32-column screen exist at all); whenever the mod
    is NOT armed the window is the original's own extent and an access past it is a real
    anomaly, counted by the loud-fallback rule like any other. }
  if HalExtArmed then Result := HAL_EXT_PLANE_SPAN else Result := HAL_PLANE_SPAN;
end;

function HalWinPtr(winOfs: LongInt): PHalByte;
var plane, base: LongInt;
begin
  { the HUD layer is its own region: with the mod on, the game's HUD drawing targets it and the
    view is untouched by it (see HalHudTarget and docs/EXTVIEW.md) }
  base := 0;
  if HalHudTarget then base := HalPageBytes * 2;
  if (winOfs < 0) or (base + winOfs >= HalWinSpan) then
  begin
    Inc(HalWinFallbacks);
    Exit(@HalWinFallback[0]);
  end;
  plane := HalMapPlane;
  if plane < 0 then
  begin
    Inc(HalWinFallbacks);
    Exit(@HalWinFallback[winOfs]);   { counted fallback (see HalWinFallback) }
  end;
  Result := @HalPlanes[plane][base + winOfs];
end;

{ ---------------- the far-address registry (see the interface note) -------- }

procedure HalFarClear;
var i: LongInt;
begin
  for i := 0 to HAL_FAR_SLOTS - 1 do
  begin
    HalFarLive[i] := False;
    HalFarSeg[i] := 0;
    HalFarBase[i] := nil;
    HalFarLen[i] := 0;
  end;
  HalFarUnresolved := 0;
  FillChar(HalFarFallback, SizeOf(HalFarFallback), 0);
end;

procedure HalFarRegister(seg: Word; base: PByte; len: LongInt);
var i: LongInt;
begin
  for i := 0 to HAL_FAR_SLOTS - 1 do
    if (not HalFarLive[i]) or (HalFarSeg[i] = seg) then
    begin
      HalFarLive[i] := True;
      HalFarSeg[i] := seg;
      HalFarBase[i] := base;
      HalFarLen[i] := len;
      Exit;
    end;
  { out of slots: the caller is asking for more banks than the model holds,
    which must be loud rather than silently dropping one }
  Inc(HalFarUnresolved);
end;

function HalFarPtr(seg, ofs: Word): PByte;
var i: LongInt;
begin
  for i := 0 to HAL_FAR_SLOTS - 1 do
    if HalFarLive[i] and (HalFarSeg[i] = seg) then
    begin
      if (HalFarBase[i] = nil) or (LongInt(ofs) >= HalFarLen[i]) then
      begin
        Inc(HalFarUnresolved);
        Exit(@HalFarFallback[0]);
      end;
      Exit(HalFarBase[i] + LongInt(ofs));
    end;
  Inc(HalFarUnresolved);
  Result := @HalFarFallback[0];
end;

{ ---------------- the game's own heap as far pairs (see the interface note) -- }

procedure HalBlkInit;
begin
  HalBlkBump := 0;
  FillChar(HalBlkArena, SizeOf(HalBlkArena), 0);
  HalFarRegister(HAL_BLK_SEG, @HalBlkArena[0], HAL_BLK_BYTES);
end;

procedure HalPairAlloc(var Pair; Size: Word);
var Ofs: LongInt;
begin
  Ofs := HalBlkBump;
  if Ofs + LongInt(Size) > HAL_BLK_BYTES then
  begin
    { out of arena: LOUD (the far-fallback rule) and the pair stays resolvable at
      0 rather than naming whatever the previous block was }
    Inc(HalFarUnresolved);
    Ofs := 0;
  end
  else Inc(HalBlkBump, Size);
  PWord(@Pair)^ := Word(Ofs);
  PWord(PByte(@Pair) + 2)^ := HAL_BLK_SEG;
end;

{ ---------------- THE SCREEN BUFFER (QUEUE M2) ------------------------------- }

var
  HalModScreen: array[0..HAL_MOD_SCR_BYTES - 1] of Byte;

function HalScrPlaneBytes: LongInt;
begin
  { QUEUE F2: the plane stride is the ARMED screen's, not the run's — `HalExtArmed` is True only
    while the level owns the picture (see its declaration), so a whole-screen `Move(...,$7D00)`
    into the buffer lands in the ORIGINAL's own 4 x 8,000 B layout on every non-level screen. }
  if HalExtArmed then Result := HAL_EXT_PAGE_BYTES else Result := HAL_SCR_PLANE_BYTES;
end;

function HalScrRowBytes: LongInt;
begin
  { QUEUE M6: the row stride follows the HORIZONTAL viewport.  Plain: the original's own 40
    bytes (320 px / 20 tiles), so every `row * 40` site below is byte-for-byte the target's.
    Mod: HalMapCols tile columns of 16 px = 2 B each.  QUEUE F2: gated on the same arming, so a
    non-level screen has the original's 40-B rows even though the run has a mod buffer. }
  if HalExtArmed then Result := HalMapCols * 2 else Result := 40;
end;

function HalScrRows: LongInt;
begin
  { the composed screen: the map's tile rows, then the HUD band.  Plain: 10*16 + 40 = 200 — the
    original's own screen, so the plain path's fills and upload have their target lengths. }
  Result := HalMapRows * 16 + HAL_HUD_ROWS;
end;

function HalScrFillBytes: LongInt;
begin
  Result := HalScrRows * HalScrRowBytes;
end;

function HalScrPlanePtr(plane, ofs: LongInt): PByte;
begin
  if (plane < 0) or (plane > 3) or (ofs < 0) or (ofs >= HalScrPlaneBytes) then
  begin
    { a write outside a plane's own slab would land in the NEXT plane's rows — the exact defect
      M2 fixes.  Counted, never silent (the vectors/gates assert this stays 0). }
    Inc(HalScrOverflow);
    Exit(@HalWinFallback[0]);
  end;
  Result := HalFarPtr(HalScrSeg, HalScrOfs) + plane * HalScrPlaneBytes + ofs;
end;

procedure HalScrReport;
begin
  Writeln('vp_scr: overflow=', HalScrOverflow, ' map_rows=', HalMapRows, ' map_cols=',
          HalMapCols, ' row_bytes=', HalScrRowBytes, ' page_bytes=', HalPageBytes,
          ' scr_plane_bytes=', HalScrPlaneBytes, ' fill_bytes=', HalScrFillBytes,
          ' tail_clear=', HalTailClear);
  Flush(Output);
end;

procedure HalScreenAlloc(var Pair; Size: Word);
var Dummy: array[0..3] of Byte;
begin
  { the target's `X022F_HeapAlloc(@ScreenWS)` -> `GetMem(^, $7D00)`.  With the mod the screen
    buffer is the HAL's own: a bigger buffer at the mod's stride, handed to the game as the same
    kind of 4-B far pair (so every call site stays verbatim and HalFarPtr resolves it).
    MEASURED reason for the reservation: `HalPairAlloc` bumps the arena by the requested size, so
    skipping it would move EVERY later allocation ($28 blocks, the font heap, the hi-score table)
    and with them the whole `dgroup.alloc` far-pair set.  Reserving keeps those byte-identical. }
  if HalScrMod then
  begin
    HalPairAlloc(Dummy, Size);            { reserve the game's own 32,000 B, unused with the mod }
    PWord(@Pair)^ := 0;
    PWord(PByte(@Pair) + 2)^ := HAL_MOD_SCR_SEG;
    HalFarRegister(HAL_MOD_SCR_SEG, @HalModScreen[0], HAL_MOD_SCR_BYTES);
    Writeln('vp_display: SCREEN buffer seg=$', IntToHex(HAL_MOD_SCR_SEG, 4),
            ' stride=$', IntToHex(HAL_EXT_PAGE_BYTES, 4),
            ' bytes=', HAL_MOD_SCR_BYTES, ' rows=', HAL_EXT_PAGE_BYTES div 40,
            ' max_cols=', HAL_EXT_MAX_COLS);
    Flush(Output);
  end
  else
  begin
    HalPairAlloc(Pair, Size);
    HalFarRegister(HAL_BLK_SEG, @HalBlkArena[0], HAL_BLK_BYTES);
  end;
  HalScrOfs := PWord(@Pair)^;
  HalScrSeg := PWord(PByte(@Pair) + 2)^;
end;

{ ---------------- INT 10h: mode register, VGA detect, palette ----------------
  The four routines HLP calls through `int $10` (H0000 VGA detect, H002D get
  mode, H0054 set mode, H0069/H03A8 palette, H0082/H0492 DAC) are machine
  coupling exactly like the port I/O: they become HAL state + HAL calls, so the
  spec's own statements stay where they are and the port keeps the target's
  order of operations. }

function HalVideoDetect: Byte;
begin
  { `mov ax,$1A00 / int $10` — the VGA BIOS's "display combination code"
    query, AL = $1A for a VGA with an analog colour display.  The exact value
    is not observable in any trace; what IS observable is the branch the target
    took (H0871 exits the whole load when the detect returns False) — the title
    art is on screen in the oracle's frame 0, so the target took the True
    branch and the port must too.  Same reasoning as MaxAvail. }
  Result := $1A;
end;

function HalVideoGetMode: Word;
begin
  { `mov ax,$0F00 / int $10`: AL = mode, AH = character columns.  H002D's own
    body zeroes AH before the store (`xor ah,ah`), so only AL is kept here. }
  Result := HalVideoModeReg;
end;

{ PORT P4.2 (p25): the A000 WINDOW IS UNMAPPED IN A TEXT MODE.

  MEASURED from the ORIGINAL's own trace (LOG p24/p25): while the game sits in
  mode $03 — between the title's key pause (H0871 restores the mode it found)
  and `Drv200E_Init`'s `X021A_SetMode($0D)` — the recorder's dump of
  A000:0000..3FFF reads ALL $FF in every plane and both pages (f11..f25,
  8 pages, 65,536 B of $FF).  That is open bus, not data: a text mode maps the
  CPU's display window at B800, so a read through A000 sees nothing driving the
  bus.  The port's own plane model holds real bytes there (the title art), so
  the WINDOW READ has to say so — this is the predicate the trace dump uses.
  Text modes on an EGA/VGA: 0,1,2,3 and 7. }
function HalVideoTextMode: Boolean;
begin
  Result := (HalVideoModeReg <= 3) or (HalVideoModeReg = 7);
end;

procedure HalVideoSetMode(m: Byte);
var p: LongInt;
begin
  { `mov ax,Mode / mov ah,0 / int $10`: AH=00h set video mode, AL = mode. }
  HalVideoModeReg := m;
  { PORT P4.6c: a BIOS MODE SET INSTALLS THE MODE'S DEFAULT DAC TABLE, and for a
    text mode that table is MEASURED — `BiosTextDac`, i.e. what the ORIGINAL's
    own 3C7/3C9 readback holds.  The ORIGINAL's own trace header locates the
    event: `dac_changes=2 first_change_frame=0000000B`, the first change landing
    on frame 11 = exactly H0871's `H0054_SetMode(Orig)` (the $03 restore after
    the title's key pause).  This is the DAC STATE only; the text SCREEN is
    rendered from `VgaTextPal` by the presenter (`HalDispColour`) — the two
    tables differ because the emulator's text renderer and its DAC readback
    differ, and both are measured (see BiosTextDac's comment).  Graphics modes
    are NOT given a table: the game loads its own DAC right after those sets. }
  { PORT P4.6c: the SCREEN channel of a mode set.  MEASURED: the ORIGINAL's own
    WINDOW paints a mode-set default (mode $03 ERRB, mode $0D editor) with the
    STANDARD VGA 16-colour palette (`VgaTextPal`, indices 8..15 BRIGHT) — p26/p27's
    0-of-256,000 and 0-of-64,000 — while its 3C7/3C9 READBACK of the same instant
    holds the EGA-style repeat table installed just below.  The two channels are kept
    apart on purpose (see HalScrPal); the DAC one is not touched by a GRAPHICS mode
    set, which is what the oracle's own `dac_changes=2 first_change_frame=0x0B`
    (unchanged through the $0D set at f26) says. }
  for p := 0 to 15 do
  begin
    HalScrPal[p][0] := VgaTextPal[p][0] shl 2;
    HalScrPal[p][1] := VgaTextPal[p][1] shl 2;
    HalScrPal[p][2] := VgaTextPal[p][2] shl 2;
  end;
  if HalVideoTextMode then
    for p := 0 to 15 do
    begin
      HalPalette[p][0] := BiosTextDac[p][0] shl 2;
      HalPalette[p][1] := BiosTextDac[p][1] shl 2;
      HalPalette[p][2] := BiosTextDac[p][2] shl 2;
    end;
  { PORT P4.2 (p25): the BIOS's CLEAR-ON-SET, the second half of the measured
    mode behaviour.  MEASURED: the ORIGINAL's dump reads ALL $00 in all eight
    plane pages from the tick `Drv200E_Init` runs `X021A_SetMode($0D)`
    (f26) — the mode set that maps A000 again finds the window cleared.  A set
    that maps the A000 window therefore clears the plane memory; a text-mode set
    does not (it maps B800, and the raw memory behind an unmapped window is not
    observable by the dump at all — that is what HalVideoTextMode covers).
    H0871 sets $12 BEFORE it decodes TITELD into the planes (HLP.PAS:841-856),
    so this clear can never eat the title art, and the boot gate's V7 (planes
    unchanged across the $03 restore) still holds. }
  if not HalVideoTextMode then
    for p := 0 to 3 do
      FillChar(HalPlanes[p][0], HAL_PLANE_SPAN, 0);
  { QUEUE F3: A MOD RUN'S WINDOW IS TALLER THAN THE ORIGINAL'S, so the mode set clears the whole
    of it — the BIOS's clear-on-set is what the model reproduces, and with the mod armed the
    second display page is live memory the compose can read.  The PLAIN path's clear is
    untouched (the mod's span is not addressable when the mod is off, and the dump never reads
    it), which is what keeps the A7 control dump byte-identical. }
  if HalScrMod then
    for p := 0 to 3 do
      FillChar(HalPlanes[p][HAL_PLANE_SPAN], HAL_EXT_PLANE_SPAN - HAL_PLANE_SPAN, 0);
  { QUEUE M9 (A7): A MODE SET IS A FULL-SCREEN EVENT, so the WINDOW follows it at once.
    Until this fix the window (and the `vp_display: mode=...` banner with it) followed the
    NEXT PRESENT instead, and a present only happens where the game WAITS (HalIdle) — the
    tick service is driven from inside HalIdle.  MEASURED (the flake `make display`'s V-title
    caught, reproduced deterministically): with a key already in the BIOS buffer the title's
    key pause (`H0859_KeyPause` -> `HalBiosKeyRead`) returns without ever calling HalIdle, so
    NO present happened while the mode was $12 and the run's FIRST banner named a LATER mode
    (`VP_BOOT_KEYS=3B` -> `vp_display: mode=$03 TEXT 640x400 ...`; `VP_BOOT_KEYS=3B,39` ->
    `vp_display: mode=$0d 320x200 ...`, 10 of 10 runs) with a window belonging to that mode.
    The same key source is what a stray keystroke is: the SDL window takes the keyboard focus
    when it is created (MEASURED: `xdotool getactivewindow` == the port's own window, and a
    real X keystroke leaves the title).  Presenting HERE makes the FIRST banner of every
    windowed run the mode the run STARTS composing with — deterministic, independent of keys,
    of the load, and of where the game happens to wait.  The screen shown is the mode set's
    own cleared plane memory (the BIOS clear-on-set above), which is exactly what the CRT
    shows right after a mode set.  Headless runs skip it (the gates compare plane bytes). }
  if not Headless then HalVideoPresent;
end;

procedure HalPaletteSetIdx(tab: PByte; n: LongInt);
var i: LongInt;
begin
  { `INT 10h AX=1002` with ES:DX = the table: the Attribute Controller's 16
    palette registers (the BIOS reads 17 bytes — the 17th is the overscan,
    which the target's IdxTabA/IdxTabB pair supply as their neighbour byte) }
  for i := 0 to n - 1 do
    if i <= High(HalPalIdx) then HalPalIdx[i] := tab[i];
end;

procedure HalPaletteSetDac(idx, r, g, b: Byte);
begin
  { `INT 10h AX=1010`: BX = colour number, DH = red, CH = green, CL = blue,
    6 bits each.  The HAL's palette is 8-bit (the display model), so the 6-bit
    value is expanded the way the VGA's DAC does it (<< 2).

    PORT P4.6c: a GAME DAC WRITE MOVES BOTH CHANNELS — the readback state and the
    screen the oracle paints with.  That is why the TITELD title (the file's own
    table, loaded in mode $12) renders and reads back identically; the two channels
    only part company on a MODE SET's default (see HalScrPal). }
  HalPalette[idx and $0F][0] := r shl 2;
  HalPalette[idx and $0F][1] := g shl 2;
  HalPalette[idx and $0F][2] := b shl 2;
  HalScrPal[idx and $0F][0] := r shl 2;
  HalScrPal[idx and $0F][1] := g shl 2;
  HalScrPal[idx and $0F][2] := b shl 2;
end;

procedure HalPaletteSetDacBlock(tab: PByte; n: LongInt);
var i: LongInt;
begin
  { `INT 10h AX=1012` with BX = the first register (the game passes 0) and
    CX = the count: n entries of 3 bytes read as (red, green, blue) — the same
    register roles HalPaletteSetDac takes, so the table order the game builds
    is preserved byte-for-byte (the census notes the loader's R/B rotation in
    the file->table copy; whichever order the BIOS register roles imply, the
    port reproduces the target's mapping instead of "correcting" it). }
  for i := 0 to n - 1 do
    HalPaletteSetDac(Byte(i), tab[3 * i], tab[3 * i + 1], tab[3 * i + 2]);
end;

procedure HalVideoSetPage(p: Byte);
begin
  HalDisplayPage := p and 1;
  { PORT P4.6: the original programmed the CRTC start address here — that is a
    visible flip, so show it at once.  Headless runs skip it (the gates compare
    HalPlanes, not a window). }
  if not Headless then HalVideoPresent;
end;

function HalVideoGetPage: Byte;
begin
  Result := HalDisplayPage;
end;

{ the Graphics Controller (3CE index / 3CF data).  Write mode 0 = the CPU byte
  goes to every plane the sequencer Map Mask selected; the mode-1/2/3 paths
  (latch/bit-mask based) are NOT modelled — no ported routine uses them, and a
  routine that would is a loud mistake, so the mode register is readable and the
  model documents the assumption. }

procedure HalVideoGcWrite(idx, val: Byte);
begin
  if idx <= 8 then HalGc[idx] := val;
end;

function HalVideoGcRead(idx: Byte): Byte;
begin
  if idx <= 8 then Result := HalGc[idx] else Result := 0;
end;

procedure HalVideoGcInit;
begin
  { D026D's prologue: GC[1] (Enable Set/Reset) = 0, GC[0] (Set/Reset) = 0x0F,
    GC[5] (Mode) = 0 -> write mode 0, CPU data used directly. }
  HalVideoGcWrite(1, 0);
  HalVideoGcWrite(0, $0F);
  HalVideoGcWrite(5, 0);
end;

{ MaxAvail is the TPC 6.0 System routine the target's H018F calls at
  System:0x2B8 (probe PU138/R2 measured MaxAvail = 0x2B8, MemAvail = 0x29C);
  FPC 3.2.2 has no such entry, so the HAL provides it under the SAME name and
  HLP.PAS:295 keeps the target's own line verbatim.  The gate is a 640 KB DOS
  check:
  it decides whether the 0xFA00-B image heap can be allocated at all.  The
  target takes the GO branch (the TITLED art is on screen in the oracle trace's
  frame 0 — ../valley-port-work/oracle/trace400.bin f0 == the decoded TITELD
  planes, P2.1 gate G10), so the port must also take it: its heap is the OS's,
  not a 64 KB segment.  The value is deliberately huge rather than exact —
  MaxAvail's DOS return depends on the TSR/break state and is not observable in
  any trace; what IS observable is the branch the target took, and this
  reproduces it. }
function MaxAvail: LongInt;
begin
  Result := HalHeapAvail;
end;

{ ---- PORT p29 (P4.2's measured residual): the TARGET's OWN Random/RandSeed ----

  WHY THIS IS NOT FPC's Random.  The target's TP 6.0 System unit keeps its
  generator in DGROUP and the game consumes it at boot:

      RandSeed: Longint at DS:0x0A96        (census d_system_data.md §2: the RTL's
                                             own `A1 96 0A` / `A3 96 0A` operands)
      P01_FillBag (VALLEY.PAS)  for i := 0 to 100 do BagWords[i] := Random(2);
      P57's tile variants       if Random($14) > $11 then tile := $2C;   (x3)

  so every random decision in the game is a pure function of this sequence.
  FPC's Random is a DIFFERENT generator with its own state, and the port kept
  neither the target's state nor its algorithm: MEASURED (p29, the port's own
  keyed trace at DS:0x0A96..0x0A9A vs the ORIGINAL's) the port's RandSeed slot
  held 00 00 00 00 and its BagWords differed from the ORIGINAL's on 52 of the
  101 words.

  THE TARGET'S OWN CODE (read-only; valley-decomp/tools/vd/disasm.py on
  valley-work/valley_census/system.bin, System seg 0x3980):

      0CC9  Random(Range: Word): Word
              e8 4C 00        call 0xD18            (NextRand)
              33 C0           xor  ax,ax
              8B DC / 36 8B 5F 04   bx := ss:[sp+4]  (Range)
              0B DB / 74 04   if bx = 0 -> return AX = 0
              92 / F7 F3 / 92 ax := dx; dx := ax mod bx; ax := dx
              CA 02 00        lret 2
            => Random(N) = hi(RandSeed) mod N   (a MOD, not a scale)
      0D18  NextRand
              A1 96 0A        ax := [0A96]              (seed low)
              8B 1E 98 0A     bx := [0A98]              (seed high)
              2E F7 26 4E 0D  mul cs:[0D4E]             (word cs:0D4E = 0x8405)
              03 D1 03 D3 ... add dx, cx ; add dx, bx   (the 32-bit multiply by
                 0x08088405 decomposed: lo*0x8405 + 2^16*(lo*0x0808 + hi*0x8405))
              05 01 00 / 83 D2 00   ax += 1 ; dx += carry
              A3 96 0A / 89 16 98 0A   store back
            => RandSeed := RandSeed * 0x08088405 + 1   (mod 2^32)

  VALIDATED AGAINST THE ORIGINAL'S OWN DGROUP, not against a derivation: from
  RandSeed = 0 the sequence reproduces the ORIGINAL's 101 BagWords words
  (**101/101**) and the seed it leaves behind, 0xBF148B2D, is the value the
  ORIGINAL's DS:0x0A96 held at that frame (traces ../valley-port-work/p28/
  trace_f1bios_fast20k.bin f37 and p16/trace_f1bios_400.bin f400).

  `RandSeed` is declared `absolute HalDgroup[$0A96]` so the RNG state lives in
  the SAME DGROUP byte range as the target's and is COMPARED by the parity
  harness (the range left docs/DGROUP_MASK.tsv's RTL mask in p29). }
function Random(Range: Word): Word;
var s: LongWord;
begin
  s := RandSeed * $08088405 + 1;             { the target's LCG, 32-bit wrap }
  RandSeed := s;
  if Range = 0 then
    Result := 0                              { the target's bx=0 arm returns AX=0 }
  else
    Result := Word((s shr 16) mod Range);    { hi(RandSeed) mod Range }
end;

procedure HalVideoWriteByte(plane, ofs: LongInt; val, mask: Byte);
begin
  if (plane < 0) or (plane > 3) or (ofs < 0) or (ofs >= HalWinSpan) then Exit;
  HalPlanes[plane][ofs] := (HalPlanes[plane][ofs] and (not mask)) or (val and mask);
end;

function HalVideoReadByte(plane, ofs: LongInt): Byte;
begin
  if (plane < 0) or (plane > 3) or (ofs < 0) or (ofs >= HalWinSpan) then Exit(0);
  Result := HalPlanes[plane][ofs];
end;

{ the pixel model addresses the DISPLAYED page (HalVideoSetPage), the way the
  CRTC start address does: page 1 = window offset 0x2000 }

function HalOfs(x, y: LongInt): LongInt;
begin
  Result := HalDisplayPage * HAL_PAGE_BYTES + y * (HAL_VW div 8) + (x shr 3);
end;

procedure HalVideoSetPixel(x, y: LongInt; color: Byte);
var ofs: LongInt; bit, p: Byte;
begin
  if (x < 0) or (x >= HAL_VW) or (y < 0) or (y >= HAL_VH) then Exit;
  ofs := HalOfs(x, y);
  bit := 1 shl (7 - (x and 7));
  for p := 0 to 3 do
    if (color and (1 shl p)) <> 0 then HalPlanes[p][ofs] := HalPlanes[p][ofs] or bit
    else HalPlanes[p][ofs] := HalPlanes[p][ofs] and (not bit);
end;

function HalVideoGetPixel(x, y: LongInt): Byte;
var ofs: LongInt; b, c, p: Byte;
begin
  if (x < 0) or (x >= HAL_VW) or (y < 0) or (y >= HAL_VH) then Exit(0);
  ofs := HalOfs(x, y);
  b := 7 - (x and 7);
  c := 0;
  for p := 0 to 3 do
    c := c or (((HalPlanes[p][ofs] shr b) and 1) shl p);
  Result := c;
end;

procedure HalVideoClear(color: Byte);
var x, y: LongInt;
begin
  for y := 0 to HAL_VH - 1 do
    for x := 0 to HAL_VW - 1 do HalVideoSetPixel(x, y, color);
end;

function HalFrameBuffer: PByte;
begin
  Result := @FB[0];
end;

{ ---------------- PORT P4.6(b): the DISPLAY path ------------------------------
  What the CRT shows, composed from the machine state the game wrote:

    graphics modes  the A000 window IS the plane memory (one bit per plane per
                    pixel, `ofs = page*0x2000 + y*RowBytes + (x shr 3)`, bit
                    `7 - (x and 7)`), so the frame is the plane compose at the
                    mode's own stride — 40 B/row for 320x200, 80 B/row for
                    640x480.  THE STRIDE IS THE BUG P4.6(b) FOUND: before this
                    the display used 40 for every mode, i.e. it showed a 320x200
                    *reading* of a 640x480 screen.
    text modes      the CRT walks the $B800 character/attribute buffer through the
                    video BIOS's 8x16 character generator (the MACHINE's ROM, not
                    the game's data — see tools/oracle/build_font.sh).  Attribute
                    byte: 0..3 foreground, 4..6 background, 7 = blink (the blink
                    PHASE is the CRTC's, not the game's, so bit 7 is read as the
                    background's high bit and that is documented rather than
                    faked with a timer). }

function HalModeGeom(m: Byte): THalDispGeom;
begin
  { Only the modes this game sets are modelled; anything else falls back to the
    text geometry, and the display BANNER names the mode it composed for, so an
    unmodelled mode is visible in a run's own output instead of silently wrong. }
  case m of
    $0D:      begin
                { THE HEIGHT IS FIXED AT 200 in the PLAIN path, and that is a HARD limit of the
                  game's own addressing, not a choice: in mode $0D one plane is 8,000 bytes =
                  exactly 320*200/8, and the game's two display pages live 0x2000 apart INSIDE
                  that one plane (window offsets 0x0000 and 0x2000 — see HAL_PAGE_BYTES and the
                  header note).  A grid taller than 200 rows therefore writes rows 200+ into the
                  other display page: MEASURED (2026-10-16, an earlier cut drew 21 tile rows =
                  376): corrupted colours on the page the flip shows, flicker, and a glitch on
                  the ESC that ends the level.  Growing the viewport needs the page stride and
                  every page-base computation changed together — the MOD does exactly that
                  (HAL_EXT_PAGE_BYTES + HalScrRowBytes), which is why the mod's geometry is a
                  function of the viewport. }
                { QUEUE M6: with the mod on, the compose's WIDTH and ROW STRIDE follow the
                  horizontal viewport (HalMapCols 16-px tile columns, 2 B each); the height
                  follows the vertical one.  Outside a level HalMapRows is 10 and HalMapCols is
                  20, so this is the original's own 320 x 200 x 40 B again. }
                if (HalMapCols > 20) or (HalMapRows > 10) then
                begin
                  Result.W := HalMapCols * 16;
                  if HalMapRows > 10 then Result.H := HalMapRows * 16 + HAL_HUD_ROWS
                  else Result.H := 200;
                  Result.RowBytes := HalMapCols * 2;
                  Result.Text := False;
                end
                else
                begin
                  Result.W := 320;
                  Result.H := 200;
                  Result.RowBytes := 40;
                  Result.Text := False;
                end;
              end;
    $0E:      begin Result.W := 640; Result.H := 200; Result.RowBytes := 80; Result.Text := False; end;
    $0F, $10: begin Result.W := 640; Result.H := 350; Result.RowBytes := 80; Result.Text := False; end;
    $12:      begin Result.W := 640; Result.H := 480; Result.RowBytes := 80; Result.Text := False; end;
  else
    { the text modes: 0, 1, 2, 3, 7 }
    Result.W := HAL_TXT_COLS * HAL_TXT_CELL; Result.H := HAL_TXT_ROWS * HAL_TXT_CH;
    Result.RowBytes := 80; Result.Text := True;
  end;
end;

function HalDisplayFrame: PByte;
begin
  Result := @DispIdx[0];
end;

function HalDisplayWidth: LongInt;
begin
  Result := DispW;
end;

function HalDisplayHeight: LongInt;
begin
  Result := DispH;
end;

{ ---- PORT P4.8: the data-file resolver (see the interface comment) ------------- }

var
  HalDataDirs: array[0..HAL_DATA_MAXDIRS - 1] of string;
  HalDataNDirs: LongInt = 0;

function HalDirOf(const p: string): string;
var i: LongInt;
begin
  i := Length(p);
  while (i > 0) and (p[i] <> '/') do Dec(i);
  if i = 0 then Result := ''
  else if i = 1 then Result := '/'
  else Result := Copy(p, 1, i - 1);
end;

{ the port binary's OWN directory: /proc/self/exe is exact even for a symlink or
  a PATH lookup, ParamStr(0) is the fallback (it is relative when the caller
  invoked it relatively) }
function HalExeDir: string;
var p: string;
begin
  p := fpReadLink('/proc/self/exe');
  if p = '' then
  begin
    p := ParamStr(0);
    if (p <> '') and (p[1] <> '/') then p := GetCurrentDir + '/' + p;
  end;
  Result := HalDirOf(p);
end;

procedure HalDataAddDir(const d: string);
var i: LongInt; s: string;
begin
  s := d;
  while (Length(s) > 1) and (s[Length(s)] = '/') do s := Copy(s, 1, Length(s) - 1);
  if s = '' then Exit;                       { '' = "no directory", never '\file' }
  if HalDataNDirs >= HAL_DATA_MAXDIRS then Exit;
  for i := 0 to HalDataNDirs - 1 do
    if HalDataDirs[i] = s then Exit;
  HalDataDirs[HalDataNDirs] := s;
  Inc(HalDataNDirs);
end;

procedure HalDataDirInit;
var i: LongInt; s, exed, cwd: string;
begin
  if HalDataNDirs > 0 then Exit;
  { the port's own options are single-argument `--k=v` forms (see HalTraceSetup);
    this one is parsed HERE because the font loads during HalVideoInit, i.e.
    before HalTraceSetup ever runs }
  HalDataDirFlag := GetEnvironmentVariable('VP_DATA_DIR');
  for i := 1 to ParamCount do
  begin
    s := ParamStr(i);
    if Pos('--data-dir=', s) = 1 then HalDataDirFlag := Copy(s, 12, 255);
  end;
  cwd := GetCurrentDir;
  exed := HalExeDir;
  HalDataAddDir(HalDataDirFlag);              { 1. explicit }
  HalDataAddDir(cwd);                         { 2. the cwd (the DOS rule) }
  HalDataAddDir(exed);                        { 3. the binary's own directory }
  HalDataAddDir(exed + '/data');              { 4. ... and the repo's data/ }
  HalDataAddDir(cwd + '/data');
  Writeln('vp_data: dirs=', HalDataSearchPath);
  Flush(Output);
end;

function HalDataSearchPath: string;
var i: LongInt;
begin
  Result := '';
  for i := 0 to HalDataNDirs - 1 do
  begin
    if i > 0 then Result := Result + ':';
    Result := Result + HalDataDirs[i];
  end;
  if Result = '' then Result := '(none)';
end;

function HalDataFile(const Name: string): string;
var i, j: LongInt; cand: string;
begin
  if HalDataNDirs = 0 then HalDataDirInit;
  for i := 0 to HalDataNDirs - 1 do
  begin
    if HalDataDirs[i] = '/' then cand := '/' + Name
    else cand := HalDataDirs[i] + '/' + Name;
    if FileExists(cand) then
    begin
      { remember it once per name, so a run can SAY what it loaded (and a gate
        can tell a staged file from the exe-relative fallback) }
      j := 0;
      while (j < HalDataNResolved) and (Copy(HalDataResolved[j], 1, Length(Name) + 1)
            <> Name + '=') do Inc(j);
      if (j = HalDataNResolved) and (HalDataNResolved < HAL_DATA_MAXHITS) then
      begin
        HalDataResolved[HalDataNResolved] := Name + '=' + cand;
        Inc(HalDataNResolved);
      end;
      Exit(cand);
    end;
  end;
  Inc(HalDataMissing);
  Writeln(ErrOutput, 'vp_data: MISSING ', Name, ' -- searched ', HalDataSearchPath);
  Flush(ErrOutput);
  Result := Name;   { the game's own DOS failure path takes over (Reset + IOResult) }
end;

procedure HalFontLoad;
var f: File; n: LongInt; path: string;
begin
  { VP_FONT is the explicit override (the display gate and the boot gate use it
    for a staged font); otherwise the MACHINE's font comes from the data dir. }
  path := GetEnvironmentVariable('VP_FONT');
  if path <> '' then
  begin
    if not FileExists(path) then
    begin
      Writeln(ErrOutput, 'vp_data: MISSING ', path, ' (VP_FONT)');
      Flush(ErrOutput);
      path := HalDataFile('BIOSFONT.BIN');
    end;
  end
  else
    path := HalDataFile('BIOSFONT.BIN');
  HalFontOk := False;
  HalFontPath := '';
  if not FileExists(path) then
  begin
    { PORT P4.8: LOUD, because the screen that follows is WRONG — a text mode
      composed without the character generator has no glyphs at all, and the
      user sees an empty screen with no other clue. }
    Writeln(ErrOutput, 'vp_data: NO FONT (', path, ') -- TEXT MODES WILL RENDER ',
            'FONTLESS (blank glyphs).  Put BIOSFONT.BIN next to the binary, in ',
            './data, or pass --data-dir=DIR.');
    Flush(ErrOutput);
    Exit;
  end;
  Assign(f, path);
  {$I-} Reset(f, 1); {$I+}
  if IOResult <> 0 then Exit;
  n := FileSize(f);
  if n >= HAL_FONT_BYTES then
  begin
    BlockRead(f, HalFont, HAL_FONT_BYTES);
    HalFontOk := True;
    HalFontPath := path;
  end;
  Close(f);
end;

{ the plane-composed pixel at a window coordinate, for any row stride }
function HalWinPixelAtIn(base, x, y, rowBytes: LongInt): Byte;
var ofs: LongInt; b: Byte; p: LongInt;
begin
  ofs := base + y * rowBytes + (x shr 3);
  if (x < 0) or (y < 0) or (ofs < 0) or (ofs >= HalWinSpan) then Exit(0);
  b := 7 - (x and 7);
  Result := 0;
  for p := 0 to 3 do
    Result := Result or (((HalPlanes[p][ofs] shr b) and 1) shl p);
end;

function HalWinPixelAt(x, y, rowBytes: LongInt): Byte;
var base: LongInt;
begin
  { the DISPLAYED page, at the ACTIVE page stride (the original's $2000, or the mod's own).
    WITH THE MOD ON the rule is the ORIGINAL's own: the game paints into its screen buffer and
    `D026D_VgaInit` uploads the whole composed screen into the hidden page at the flip, so BOTH
    pages hold a complete composed screen and the one the CRTC shows is `HalDisplayPage`.  (Before
    QUEUE M2 the compose was pinned to page 0, because the mod's page was written directly and the
    game's own page-1 copy is a 32,000-B buffer it could not extend — that pin is gone with the
    upload carrying the extended rows.) }
  base := HalDisplayPage * HalPageBytes;
  Result := HalWinPixelAtIn(base, x, y, rowBytes);
end;

procedure HalComposeFrame;
var g: THalDispGeom; x, y, col, row, gy, gx: LongInt; ch, at, fg, bg, bits, c: Byte;
begin
  g := HalModeGeom(Byte(HalVideoModeReg));
  HalDisplayMode := Byte(HalVideoModeReg);
  if not g.Text then
  begin
    for y := 0 to g.H - 1 do
      for x := 0 to g.W - 1 do
      begin
        { the HUD band is its own LAYER with the mod on: the composed screen's rows from the map's
          end on are read out of the HUD region, not out of the map's page }
        if HalHudLayerOn and (y >= HalMapRows * 16) then
          DispIdx[y * g.W + x] := HalWinPixelAtIn(HalPageBytes * 2, x, y - HalMapRows * 16, g.RowBytes)
        else
          DispIdx[y * g.W + x] := HalWinPixelAt(x, y, g.RowBytes);
      end;
  end
  else
  begin
    { PORT P4.8: a fontless text screen is a WRONG PICTURE with no other symptom,
      so it is said out loud ONCE (HalFontMissing stays 0 when the font loaded,
      and the banner's `font=` field carries the state too) }
    if (not HalFontOk) and (HalFontMissing = 0) then
    begin
      Writeln(ErrOutput, 'vp_display: FONTLESS mode $',
              LowerCase(IntToHex(HalVideoModeReg, 2)), ' -- glyphs are blank ',
              '(no BIOSFONT.BIN; see vp_data: above)');
      Flush(ErrOutput);
    end;
    if not HalFontOk then Inc(HalFontMissing);
    for row := 0 to HAL_TXT_ROWS - 1 do
      for col := 0 to HAL_TXT_COLS - 1 do
      begin
        ch := HalTextScreen[(row * HAL_TXT_COLS + col) * 2];
        at := HalTextScreen[(row * HAL_TXT_COLS + col) * 2 + 1];
        fg := at and $0F;
        bg := (at shr 4) and $0F;
        for gy := 0 to HAL_TXT_CH - 1 do
        begin
          if HalFontOk then bits := HalFont[ch * HAL_TXT_CH + gy] else bits := 0;
          for gx := 0 to 7 do
          begin
            if (bits and (1 shl (7 - gx))) <> 0 then c := fg else c := bg;
            DispIdx[(row * HAL_TXT_CH + gy) * g.W + col * HAL_TXT_CELL + gx] := c;
          end;
        end;
      end;
  end;
  DispW := g.W;
  DispH := g.H;
end;

procedure HalDispRects(out stage, hud: TSDLRect; out hasHud: Boolean; out hudTop: LongInt); forward;
  { defined below, but the retarget logs the rectangles it will use }

{ the placement banner: printed when the DECISION changes, not only on a mode change.  With
  --overscan the placement changes WITHOUT one (the level's announcement and its playfield are
  both mode $0D), so a banner tied to mode changes described a screen that was no longer on.
  MEASURED: the walk over keys_play_2400 printed 'image=640x400 at (363,184)' while the frame
  was in fact split. }
procedure HalNotePlacement(kind: LongInt; const stage, hud: TSDLRect);
  { QUEUE M5 (A5/A6): the line carries the TRACE TICK it happened at, so a gate can tie a
    presentation change to the DGROUP state at that instant (`HalTraceWrote` counts the records
    written so far = the tick being drawn).  Without a trace the run has no tick index at all,
    so the field is then omitted rather than printed as a misleading 0. }
var anchor: string;
begin
  if kind = HalLastPlacement then Exit;
  HalLastPlacement := kind;
  HalTickField := '';
  if HalTraceArmed then HalTickField := '  tick ' + IntToStr(HalTraceWrote);
  if kind = 2 then
  begin
    if HalOverscanStageCentred then anchor := 'centred' else anchor := 'top-left';
    Writeln('vp_display: PLACEMENT OVERSCAN: stage ', stage.w, 'x', stage.h, ' at (', stage.x, ',',
            stage.y, ')  HUD ', hud.w, 'x', hud.h, ' at (', hud.x, ',', hud.y,
            ') centred on the bottom', HalTickField, '  stage=', anchor);
  end
  else
    Writeln('vp_display: PLACEMENT centred: image ', stage.w, 'x', stage.h, ' at (', stage.x, ',',
            stage.y, ')  mode=$', LowerCase(IntToHex(HalDisplayMode, 2)), HalTickField);
  Flush(Output);
end;

{ ---- QUEUE F2 (round f2): THE SCREEN'S CLASS, SAID OUT LOUD --------------------------
  The user's defect #2 is about WHICH TREATMENT a screen gets, and the port's screen classes
  are NOT distinguishable by mode (the menu, the banners and the level all run in mode $0D), so
  the port announces the class it just decided on — when it CHANGES, with the rectangle it chose
  and the tick it happened at, exactly like the placement line.  It is a separate line ON
  PURPOSE: `PLACEMENT centred/OVERSCAN` stays the layout decision of record (A6's walk sequence
  is built from those), while this one names the CLASS:

      vp_display: SCREEN CLASS banner: image 320x200 at (352,284)  mode=$0d  tick 108

    text   a text mode ($03 and friends): 1:1 centred, like the splash
    splash `HalInSplash` (the TITELD art, the ERRB notice, the copyright screen)
    banner a BANNER or the CLEAR screen (see `HalBanner`): in a mod run, the splash's own 1x
           treatment; in a plain run the ordinary placement rules apply (unchanged)
    level  the mod's overscan geometry (stage centred when it fits, top-left when it does not,
           HUD band on the bottom)
    scaled everything else — the menu and the front end, which follow the scale flags
  A gate reads the class in force at a tick by taking the last line at or before it. }
const
  HSC_TEXT = 1;
  HSC_SPLASH = 2;
  HSC_BANNER = 3;
  HSC_LEVEL = 4;
  HSC_SCALED = 5;

var HalLastScreenClass: LongInt = 0;
    { QUEUE G2 (round g1): the owner the last class line named (see HalNoteScreenClass). }
    HalLastScreenOwner: string = '';

procedure HalNoteScreenClass(cls: LongInt; const stage, hud: TSDLRect; hasHud: Boolean);
var s: string;
begin
  { QUEUE G2 (round g1): the line is printed when the CLASS **or the OWNER** changes.  The
    announcement and the menu are BOTH `scaled` now, so a class-only trigger would say nothing when
    the game moves from the menu to the stage's announcement -- and the run's own log is where the
    mission's class TABLE (screen -> owner -> class) has to be readable. }
  if (cls = HalLastScreenClass) and (HalScreenOwner = HalLastScreenOwner) then Exit;
  HalLastScreenClass := cls;
  HalLastScreenOwner := HalScreenOwner;
  case cls of
    HSC_TEXT:   s := 'text';
    HSC_SPLASH: s := 'splash';
    HSC_BANNER: s := 'banner';
    HSC_LEVEL:  s := 'level';
  else          s := 'scaled';
  end;
  Write('vp_display: SCREEN CLASS ', s, ': image ', stage.w, 'x', stage.h,
        ' at (', stage.x, ',', stage.y, ')');
  if hasHud then Write('  HUD ', hud.w, 'x', hud.h, ' at (', hud.x, ',', hud.y, ')');
  Write('  mode=$', LowerCase(IntToHex(HalDisplayMode, 2)));
  if HalScreenOwner <> '' then Write('  owner=', HalScreenOwner);
  if HalTraceArmed then Write('  tick ', HalTraceWrote);
  Writeln;
  Flush(Output);
end;

procedure HalDisplayRetarget(g: THalDispGeom);
var dm: TSDLDisplayMode; sc, ww, wh, ow, oh: LongInt; dr, drh: TSDLRect;
    st: string; hudOn: Boolean; hudTop: LongInt;
begin
  if Tex <> nil then SDL_DestroyTexture(Tex);
  Tex := SDL_CreateTexture(Ren, SDL_PIXELFORMAT_ARGB8888, 1 {STREAMING}, g.W, g.H);
  if Tex = nil then Exit;
  SDL_RenderSetLogicalSize(Ren, 0, 0);   { the port places the image itself }
  TexW := g.W;
  TexH := g.H;
  { the window: the largest integer scale of the mode's OWN pixels that fits the
    desktop.  Without this a 640x480 title would be shown in a 1920x1440 window
    (scale 3) — larger than this box's 1366x768 panel, where the window is partly
    off-screen and cannot be read back or inspected.  HAL_VSCALE overrides it
    (the display gate runs at 1 for a 1:1 window capture); until P4.6(b3) that
    override was silently ignored because the variable was named like
    HalVideoInit's own parameter — see the note there. }
  sc := HalWinScale;
  if (sc > 1) and (SDL_GetDesktopDisplayMode(0, @dm) = 0) and (dm.w > 0) and (dm.h > 0) then
  begin
    while (sc > 1) and (g.W * sc > dm.w) do Dec(sc);
    while (sc > 1) and (g.H * sc > dm.h) do Dec(sc);
  end;
  if sc < 1 then sc := 1;
  HalDisplayScale := sc;
  { in FULLSCREEN the window belongs to the desktop and SDL ignores a resize (or
    drops out of fullscreen), so the size is only applied in windowed mode — the
    renderer's logical size + integer scale map the mode's grid into whatever the
    fullscreen window happens to be. }
  if not HalFullscreen then SDL_SetWindowSize(Win, g.W * sc, g.H * sc);
  if g.Text then
    Writeln('vp_display: mode=$', LowerCase(IntToHex(HalDisplayMode, 2)), ' TEXT ',
            g.W, 'x', g.H, ' scale=', sc, ' window=', g.W * sc, 'x', g.H * sc,
            ' font=', HalFontOk)
  else
    Writeln('vp_display: mode=$', LowerCase(IntToHex(HalDisplayMode, 2)), ' ',
            g.W, 'x', g.H, ' stride=', g.RowBytes, ' scale=', sc,
            ' window=', g.W * sc, 'x', g.H * sc);
  { FULLSCREEN: the windowed numbers above are not where the image lands — report the
    rectangle the present path will use, together with the WINDOW size and the
    RENDERER's output size.  A destination rectangle is interpreted in the RENDERER's
    space, so the two must agree with each other or the image lands somewhere else
    entirely; printing all three is what makes that visible instead of mysterious. }
  if HalFullscreen then
  begin
    ww := 0; wh := 0; ow := -1; oh := -1;
    SDL_GetWindowSize(Win, @ww, @wh);
    if Ren <> nil then SDL_GetRendererOutputSize(Ren, @ow, @oh);
    HalDispRects(dr, drh, hudOn, hudTop);
    if HalScaleGiven then st := 'exact --scale' else st := 'fit';
    if hudOn then
      Writeln('vp_display: FULLSCREEN OVERSCAN stage rows 0..', hudTop - 1, ' -> ',
              dr.w, 'x', dr.h, ' at (', dr.x, ',', dr.y, ')  HUD rows ', hudTop, '..', g.H - 1,
              ' -> ', drh.w, 'x', drh.h, ' at (', drh.x, ',', drh.y,
              ') centred on the bottom  window=', ww, 'x', wh, '  renderer-output=', ow, 'x', oh)
    else
      Writeln('vp_display: FULLSCREEN image=', dr.w, 'x', dr.h, ' at (', dr.x, ',', dr.y,
              ')  window=', ww, 'x', wh, '  renderer-output=', ow, 'x', oh, '  (', st, ')');
  end;
  Flush(Output);
end;

{ THE DESTINATION RECTANGLE: where the mode's pixel grid lands inside the window.

  The rules, in order — the first two exist because the user's `--1x` means ONE host
  pixel per game pixel EVERYWHERE, not just in a window:

  * WINDOWED: the window IS the grid times HalDisplayScale (HalDisplayRetarget sized
    it that way), so the copy is 1:1 and the rectangle is the whole window.
  * FULLSCREEN, an explicit scale was asked for (`--1x`, `--scale=N`, HAL_VSCALE): the
    image is drawn at EXACTLY that scale, CENTRED, on the cleared (black) background.
    `--1x` + Alt+Enter therefore shows the game at its own size in the middle of the
    screen instead of an enlarged picture that covers it (user, 2026-10-16).
  * FULLSCREEN, no explicit scale, `--integer`: the largest WHOLE multiple that fits,
    centred — whole pixels, letterboxed.
  * FULLSCREEN, no explicit scale: the image fills the screen with its aspect kept.
    Nearest-neighbour sampling keeps the edges crisp; the scale is not a whole number,
    which is the price of filling a 4:3 grid on a wider panel. }
procedure HalDispRects(out stage, hud: TSDLRect; out hasHud: Boolean; out hudTop: LongInt);
var g: THalDispGeom; ww, wh, sc, fw, fh: LongInt;
begin
  hasHud := False;
  hudTop := 0;                       { 0 = no split: the whole grid is the stage }
  hud.x := 0; hud.y := 0; hud.w := 0; hud.h := 0;
  g := HalModeGeom(HalDisplayMode);
  ww := 0; wh := 0;
  if Win <> nil then SDL_GetWindowSize(Win, @ww, @wh);
  if (ww <= 0) or (wh <= 0) or (g.W <= 0) or (g.H <= 0) then
  begin
    stage.x := 0; stage.y := 0; stage.w := g.W; stage.h := g.H;
    Exit;
  end;

  { ---- THE SPLASH IS NEVER SCALED ------------------------------------------
    It is a TEXT mode (its cell grid composes to 640x400), and it is shown 1:1 and centred
    whatever the scale flags say — user, 2026-10-16: "there is no need for any scaling modes to
    scale the initial splash screen.  it must be fixed at 1x for all modes".  So this branch
    sits BEFORE the fullscreen scale choices: --1x, --scale=N, --integer and --overscan are all
    irrelevant to the splash, which is what the original showed and nothing else.  The graphics
    screens that follow (menu $12, level $0D) still honour those flags. }
  if g.Text or HalInSplash or (HalBanner and HalScrMod) then
  begin
    stage.w := g.W;
    stage.h := g.H;
    stage.x := (ww - stage.w) div 2;
    stage.y := (wh - stage.h) div 2;
    if stage.x < 0 then stage.x := 0;
    if stage.y < 0 then stage.y := 0;
    { QUEUE F2: WHICH of the three 1x cases this is, so a gate (and a reader) can tell the
      splash from the banner screens the user asked to be treated like it. }
    if g.Text then HalNoteScreenClass(HSC_TEXT, stage, hud, hasHud)
    else if HalInSplash then HalNoteScreenClass(HSC_SPLASH, stage, hud, hasHud)
    else HalNoteScreenClass(HSC_BANNER, stage, hud, hasHud);
    HalNotePlacement(1, stage, hud);
    Exit;
  end;

  { ---- OVERSCAN, fullscreen only (see HalOverscan) -------------------------
    The game's screen is neither scaled to fit nor centred as a whole.  The STAGE is
    CENTRED in the screen when it fits there; it is anchored at the screen's TOP-LEFT
    only when the stage is BIGGER than the screen.  The HUD strip is always drawn at
    the screen's BOTTOM, CENTRED.

    The user's rule (2026-10-29) SUPERSEDES the old "stage top-left / never shifted
    horizontally" rule: "the stage should be centered if the size of the screen is
    bigger than the stage. it should only be anchored to the top left if the stage is
    bigger than the size of the screen."  The scale is the one asked for; with no
    scale flag it is the largest whole multiple that fits, i.e. "as far as the scaling
    allows". }
  if HalFullscreen and HalOverscan and HalInLevel and (HalDisplayMode = HAL_LEVEL_MODE) then
  begin
    if HalScaleGiven then
    begin
      sc := HalWinScale;
      if sc < 1 then sc := 1;
    end
    else
    begin
      sc := ww div g.W;
      if wh div g.H < sc then sc := wh div g.H;
      if sc < 1 then sc := 1;
    end;
    { the HUD panel's first row in the game's own screen.  MEASURED, not chosen: the level's
      screen is the map in rows 0..159 (20x10 tiles of 16 px — the painters' own window) and
      then a SOLID HUD PANEL from row 160: rows 160-161 and 196-198 measure as uniform
      (84,84,252), i.e. the panel's top and bottom borders, with P17_DrawHUD's text at rows
      172..179 inside it.  Splitting at 172 (the text row) cut the middle of the panel, so the
      part above it (the border and 11 rows) went into the STAGE and the piece below became the
      "HUD" — which is what the user saw as a HUD of the wrong height ("the hud looks like it is
      3 tiles tall and not two").  At 160 the stage is exactly the map and the panel travels
      whole.  `--hud-row=N` overrides it (e.g. 168 gives a 32-row = two-tile strip). }
    { --overscan's VIEWPORT is computed by HalUpdateMapRows before the frame is composed (the
      composed mode's height depends on it); here it only decides the split row. }
    if HalHudRowGiven and (HalHudRow > 0) then hudTop := HalHudRow
    else hudTop := HalMapRows * 16;
    if hudTop >= g.H then hudTop := g.H - 1;
    if hudTop < 1 then hudTop := 1;
    stage.w := g.W * sc;
    stage.h := hudTop * sc;
    hud.w := g.W * sc;
    hud.h := (g.H - hudTop) * sc;
    hud.x := (ww - hud.w) div 2;
    hud.y := wh - hud.h;
    if hud.x < 0 then hud.x := 0;
    if hud.y < 0 then hud.y := 0;
    { THE STAGE'S PLACEMENT: centre it when it fits the screen, top-left when it does not.
      If a very short screen makes the centred stage run under the HUD band, lift it to sit
      just above the band (and never above the screen's own top edge). }
    if (stage.w <= ww) and (stage.h <= wh) then
    begin
      HalOverscanStageCentred := True;
      stage.x := (ww - stage.w) div 2;
      stage.y := (wh - stage.h) div 2;
      if stage.y + stage.h > hud.y then
      begin
        stage.y := hud.y - stage.h;
        if stage.y < 0 then stage.y := 0;
      end;
    end
    else
    begin
      HalOverscanStageCentred := False;
      stage.x := 0;
      stage.y := 0;
    end;
    hasHud := hud.h > 0;
    HalNoteScreenClass(HSC_LEVEL, stage, hud, hasHud);
    HalNotePlacement(2, stage, hud);
    Exit;
  end;

  if HalFullscreen then
  begin
    if HalScaleGiven then
    begin
      sc := HalWinScale;
      if sc < 1 then sc := 1;
      stage.w := g.W * sc;
      stage.h := g.H * sc;
    end
    else if HalIntegerScale then
    begin
      sc := ww div g.W;
      if wh div g.H < sc then sc := wh div g.H;
      if sc < 1 then sc := 1;
      stage.w := g.W * sc;
      stage.h := g.H * sc;
    end
    else
    begin
      fw := ww; fh := (ww * g.H) div g.W;
      if fh > wh then
      begin
        fh := wh; fw := (wh * g.W) div g.H;
      end;
      if fw < 1 then fw := 1;
      if fh < 1 then fh := 1;
      stage.w := fw; stage.h := fh;
    end;
  end
  else
  begin
    sc := HalDisplayScale;
    if sc < 1 then sc := 1;
    stage.w := g.W * sc;
    stage.h := g.H * sc;
  end;
  { centring: the remainder goes to the RIGHT/BOTTOM (integer division), so the
    image sits one pixel high/left of centre when the remainder is odd — the same
    convention a 320x200 game shown on an even panel has always had }
  stage.x := (ww - stage.w) div 2;
  stage.y := (wh - stage.h) div 2;
  if stage.x < 0 then stage.x := 0;
  if stage.y < 0 then stage.y := 0;
  { QUEUE F2: everything that reaches here is the front end (the menu, the sound screen, the
    hi-score/table screens) — the class the user asked to KEEP scaled. }
  HalNoteScreenClass(HSC_SCALED, stage, hud, False);
  HalNotePlacement(1, stage, hud);
end;

{ THE ACTIVATION SWITCH for the mod's own addressing.  False = the port renders the original's own
  picture (verified); True = the mod's page stride, viewport and HUD layer are used.  It is False
  because the mod's picture is still WRONG (see the note in HalUpdateMapRows and docs/EXTVIEW.md);
  flipping this one line is what re-enables it. }
const HalExtModEnabled = True;
var HalHudFilled: Boolean = False;   { has the HUD layer's panel been laid down for this level? }
    HalPrevInLevel: Boolean = False; { the level flag as of the last call, for the epoch }
    HalLevelEpoch: LongInt = 0;      { bumped on entering a level }
    HalHudFillEpoch: LongInt = -1;   { the epoch the band was last filled for }
    { QUEUE M5 (A5): HOW MANY TIMES the band has been laid down, and the epoch/rows of each
      fill.  A5's clause is "filled once per level (epoch), never per present": the count is
      the measurement (it must stay in the single digits while the presents are in the
      hundreds) and the line is what makes a per-present regression visible in the run's own
      log instead of only as a flicker on the user's screen. }
    HalHudFills: LongInt = 0;
    { QUEUE F4: the record the band's last fill actually blitted (its own header's W/H), printed
      in the fill line so the run's own log names what went into the band -- and 0/0 when the
      game's own pair did not resolve. }
    HalHudPanelW: LongInt = 0;
    HalHudPanelH: LongInt = 0;
    { QUEUE F1 (round f1): THE ROW COUNT THE LAST PAINT ACTUALLY COVERED — `HalMapRowsFor`'s own
      last result, i.e. the tile rows the painters drew in the frame just composed.  The painters
      evaluate their loop bound ONCE (`for y := 0 to HalMapRowsFor(Y0) - 1`), so this is exactly
      the coverage of that frame's window, and `HalStageTailClear` trims the screen by it. }
    HalPaintRows: LongInt = 10;

{ the HUD BAND's backing: the ORIGINAL's OWN PANEL RECORD (QUEUE F4, round f9).
  The band was NOT a flat colour.  MEASURED on the plain path's own complete-frame dump (page 0,
  rows 160..199, the page the run displays): the original's HUD IS the U6 record `P24_DrawStatusGlyph`
  blits -- a 320x40 px panel (W=40, H=40 planes, the U6 payload record at 0x75D0) whose pixels
  differ from colour 9 in 11,085 of its 12,800 px (colour 15 white body, a dark bottom border,
  coloured separators and the two icons the user calls "the other tiles") -- with `P17_DrawHUD`'s
  four digit FIELDS drawn ON TOP of it at row 12 of the band.  MEASURED, the plain band equals
  that record byte for byte outside the four digit rects (0 differing of the 5,746 bytes outside
  them) and differs INSIDE them (654 B) exactly because the digits are painted there.
  The earlier rounds instead filled the band with the flat colour 9 that the record's own FRAME
  rows happen to use (planes 0/3 = $FF, 1/2 = $00 — the (84,84,252) bytes), so the mod's HUD lost
  the panel's whole non-number art: the user's "the hud has glitched tiles, they are not what they
  used to be; the numbers are ok, its the other tiles that are not the correct ones" (the numbers
  survived because P17 draws them AFTER this fill, at its own columns, every pass).
  So this fill keeps the panel's own background (colour 9) and then blits THE GAME'S OWN RECORD
  into the band's first `W` bytes of each of its first `H` rows, at the mod's row stride -- the
  same bytes the plain path's P24 puts at rows 160..199, at the band's own row base instead.  The
  record is reached through the game's OWN published far pair (HAL_DG_FONTBASE0/1, the pair P24
  blits with), never a hard-coded offset, and the copy is the same plane-major grammar
  `D08CD_GlyphBlit` walks: header W,H then 4 planes of H x W bytes.
  QUEUE G1 (round g1) CORRECTED WHAT IS BESIDE THE PANEL.  f9 left the record at the row's left edge
  and kept the panel's background colour 9 across the rest of the composed screen's row (the mod's
  row is wider than the original's screen), i.e. up to 24 B = 12 TILES of plate the original never
  draws.  QUEUE G1 measured the two widths -- the record's own W = 40 B = 20 TILES against the
  composed row's `HalMapCols*2` = 64 B = 32 tiles -- and made the band the PANEL's own width,
  CENTRED, with the frame's own background (colour 0) beside it; see the procedure's note.
  It is laid into the band's rows, once per level: the map painters never touch those rows (they
  stop at HalMapRows*16), and the present runs after the game has drawn the HUD digits. }
function HalHudRecordWH(out w, h: LongInt): Boolean;
  { QUEUE G1 (round g1): THE PANEL RECORD'S OWN W AND H, read out of the U6 payload through the
    game's OWN published far pair (`FontBase0`/`FontBase1`, the pair `P24_DrawStatusGlyph` blits
    with) -- never a hard-coded offset, so the band's width is the ASSET's own.  MEASURED: W=40,
    H=40 (320 x 40 px = 20 tiles wide, 40 rows). }
var rec: PByte;
begin
  w := 0;
  h := 0;
  Result := False;
  rec := PByte(HalFarPtr(PWord(@HalDgroup[HAL_DG_FONTBASE1])^,
                         PWord(@HalDgroup[HAL_DG_FONTBASE0])^));
  if rec <> nil then
  begin
    w := rec[0];
    h := rec[1];
    Result := (w > 0) and (h > 0);
  end;
end;

procedure HalHudBandFill;
var p, i, off, w, h, r, hudx: LongInt; rec: PByte;
begin
  { INTO THE SCREEN BUFFER, not into a display page (QUEUE M2): the band must ride the SAME
    buffer+upload route as the map and the HUD text, because the upload is what puts the composed
    screen on the page — a band written straight into a page is erased by the next upload to that
    page.  Its own row base is HalMapRows*16, i.e. the band sits BELOW the tiles.  QUEUE M6: its
    rows are HalScrRowBytes wide, i.e. as wide as the extended screen. }
  off := HalMapRows * 16 * HalScrRowBytes;
  { QUEUE G1 (round g1): THE BAND'S OWN WIDTH IS THE PANEL'S, NOT THE PLAY AREA'S.  The band's rows
    are the COMPOSED SCREEN's rows (`HalScrRowBytes` = HalMapCols*2 B = 512 px = 32 tiles at 1x),
    but the HUD's own picture is the record's `W` bytes = 40 B = 320 px = 20 tiles — the ORIGINAL's
    own screen width, because in the original the panel IS the whole screen row.  Round f9 painted
    the panel's background colour 9 across the WHOLE play-area row and blitted the record at byte 0,
    so the band carried 24 B = 192 px = 12 TILES of invented plate beside the panel and the panel sat
    off-centre at the row's left edge — the user's "the hud is drawing more tiles than necessary in
    its width (might be because both play and hud are being drawn the same amount of tiles) that
    means the hud is not centered and padded ... with blue solid tiles that shouldn't be there".
    So: the band's rows are CLEARED to colour 0 — the frame's own background, the same black
    `HalStageClear` leaves where no painter covers — and the panel is blitted at its own CENTRED
    offset `(HalScrRowBytes - W) div 2` = 12 B = 96 px at 1x, so nothing is invented outside it. }
  for p := 0 to 3 do
    for i := 0 to HAL_HUD_ROWS * HalScrRowBytes - 1 do
      HalScrPlanePtr(p, off + i)^ := $00;
  { THE PANEL (QUEUE F4): the game's own record, at the band's own rows and the mod's stride. }
  HalHudPanelW := 0;
  HalHudPanelH := 0;
  HalHudXOff := 0;
  if not HalHudRecordWH(w, h) then Exit;
  rec := PByte(HalFarPtr(PWord(@HalDgroup[HAL_DG_FONTBASE1])^,
                         PWord(@HalDgroup[HAL_DG_FONTBASE0])^));
  if rec <> nil then
  begin
    if (w > 0) and (h > 0) and (w <= HalScrRowBytes) and (h <= HAL_HUD_ROWS) and
       (off + h * HalScrRowBytes <= HalScrPlaneBytes) then
    begin
      { QUEUE G1: the panel's own x offset inside the composed screen's rows — CENTRED, and the HUD
        text follows it (`HalHudXOff`, read by P16_DrawGlyphString), because the game's four digit
        fields are columns OF THE PANEL. }
      hudx := (HalScrRowBytes - w) div 2;
      if hudx < 0 then hudx := 0;
      for p := 0 to 3 do
        for r := 0 to h - 1 do
          Move(rec[2 + (p * h + r) * w],
               HalScrPlanePtr(p, off + r * HalScrRowBytes + hudx)^, w);
      HalHudPanelW := w;
      HalHudPanelH := h;
      HalHudXOff := hudx;
    end;
  end;
  { A5: one line per fill, with the epoch it served and the tick it happened at, so the run's own
    log answers "once per level, not per present" with numbers (see HalHudFills).  QUEUE F4: it
    also names the panel record it blitted. }
  Inc(HalHudFills);
  Write('vp_display: HUD band fill #', HalHudFills, ' epoch=', HalLevelEpoch,
        ' map_rows=', HalMapRows, ' map_cols=', HalMapCols,
        ' rows ', HalMapRows * 16, '..', HalMapRows * 16 + HAL_HUD_ROWS - 1,
        ' panel=', HalHudPanelW, 'x', HalHudPanelH,
        ' at x=', HalHudXOff, ' of ', HalScrRowBytes, '-B rows (',
        HalScrRowBytes div 2, ' tiles); panel ', HalHudPanelW div 2, ' tiles wide, pad=',
        HalHudXOff, '+', HalScrRowBytes - HalHudXOff - HalHudPanelW, ' B');
  if HalTraceArmed then Write('  tick ', HalTraceWrote);
  Writeln;
  Flush(Output);
end;

{ the game CLEARED the screen buffer, so the band it carried is gone: force the next
  HalUpdateMapRows (which runs BEFORE the frame's paint) to lay it again.  Once per clear, not
  once per present — the A5 rule. }
procedure HalScrCleared;
begin
  HalHudFillEpoch := -1;
end;

{ the HUD LAYER's own backing — UNUSED while the band lives in the map's page (kept for a
  separate layer, which would need the glyph path redirected too).  Pre-fills a region at
  HalPageBytes*2 with the original's panel pattern ($55 in every plane). }
procedure HalHudLayerFill;
var p, i, base: LongInt;
begin
  base := HalPageBytes * 2;
  for p := 0 to 3 do
    for i := 0 to HAL_HUD_ROWS * 40 - 1 do
      HalPlanes[p][base + i] := $55;
end;

{ THE MOD'S OWN ADDRESSING AND VIEWPORT (docs/EXTVIEW.md).  Called at the top of every present  AND when the game enters or leaves a level, so the page stride and the viewport are right
  BEFORE the frame that uses them.  Every value it sets is the original's while the mod is off,
  which is what keeps the plain port byte-identical: page stride $2000, 10 tile rows, the HUD
  text at row 10*16+12 = $AC, no HUD layer.

  With the mod on: the page stride becomes the mod's own (so the game's back page, which DRV
  writes at +HalPageBytes, cannot collide with the taller grid), the grid takes every tile row
  the screen and scale allow up to the map's own 32, and the HUD moves into its own layer. }
{ QUEUE M8 (A8): THE STAGE IS REDRAWN EVERY PRESENT — the painters paint the window, and this
  clears the REST of the composed screen to BLACK (colour 0) so the picture never carries the
  stale pixels of an earlier camera.  MEASURED (m13, the A4 camera X0=6 / Y0=7, where the window
  is 26 columns wide and 25 tile rows tall): before this clear the mod's own screen buffer held
  tiles from an earlier camera position in the region NO painter covers — screen columns 26..28
  differed from the asset decoder in **8,400 of 28,800** bytes and rows 400..511 (below the
  window) in **15,680 of 17,920** — because `HalMapRowsFor`/`HalMapColsFor` trim the window to
  the map's own end, and a cell past that end is painted by nobody once the camera has left the
  map's edge (the byte that is there is whatever the LAST paint that covered it wrote).
  ONLY BYTES THE ORIGINAL'S OWN 200-row x 40-B SCREEN CANNOT ADDRESS ARE TOUCHED — rows >= 200
  and bytes >= 40 of each row — so nothing the game itself draws can be affected: its HUD text
  lives at row 172 / byte columns 4..39, its panels and cards inside rows 0..199 x 40 B, and the
  band's own rows (`HalMapRows*16`..+39) start past `HalMapRows*16` and are untouched.  The plain
  path never calls it (`HalScrMod` is off), which is why the plain dump stays byte-identical. }
procedure HalStageClear;
var p, y, rb: LongInt;
begin
  if not HalExtArmed then Exit;
  rb := HalScrRowBytes;
  for p := 0 to 3 do
  begin
    if HalMapRows * 16 > 200 then
      FillChar(HalScrPlanePtr(p, 200 * rb)^, (HalMapRows * 16 - 200) * rb, 0);
    for y := 0 to 199 do
      if rb > 40 then FillChar(HalScrPlanePtr(p, y * rb + 40)^, rb - 40, 0);
  end;
end;

{ QUEUE F1 (round f1) — THE ROW-SIDE TWIN OF THE BYTE-COLUMN STRIP ABOVE.
  The painters draw the window from screen row 0 downwards and `HalMapRowsFor` TRIMS that window
  at the map's own end, so a camera pressed against the map's bottom rows leaves the screen rows
  `HalMapRowsFor(PaintRows)*16 .. HalMapRows*16-1` painted by NOBODY: they keep whatever the LAST
  paint that covered them wrote, i.e. the tiles of an EARLIER camera — the map's last rows drawn a
  second time.  MEASURED on the pre-fix binary at the bottom limit (the new `keys_mod_bottom.txt`
  run: Checkpoint (22,27) -> X0=12, Y0=22, HalMapRowsFor(22)=10 of 32 tile rows): the mod screen
  buffer's screen rows 160..199 and the DISPLAYED page's are 0-differing copies of tile row 9 (the
  last painted row = map row 31), 5,600 non-zero bytes each — the user's defect exactly ("the last
  rows get duplicated"), while the byte columns never did, because `HalStageClear` clears the
  column strip and only rows >= 200 (so the strip was invisible until Y0 >= 20, where
  `HalMapRowsFor*16 < 200`).
  What is cleared and what is NOT: only rows `HalPaintRows*16 .. HalMapRows*16-1`, in the mod's own
  screen buffer, at the mod's row stride — the region the frame's OWN painters did not cover.
  `HalPaintRows` is the `HalMapRowsFor` result the frame's painters used (the game calls this
  immediately after `P23_PaintDispatch`), so the boundary is the paint's own, not a re-derivation
  of the camera law.  The covered rows and the HUD band (first row `HalMapRows*16`) lie outside it,
  and the plain path never reaches here (`HalScrMod` off).  The clear rides the buffer, so the
  frame's own upload carries it to the page the player sees. }
procedure HalStageTailClear;
var p, row0, row1, n: LongInt;
begin
  if not HalExtArmed then Exit;
  row0 := HalPaintRows * 16;
  if HalPaintRows < 1 then row0 := 0;
  row1 := HalMapRows * 16;                      { the band's own first row: nothing past it }
  if row0 > row1 then row0 := row1;
  if row1 <= row0 then Exit;
  n := (row1 - row0) * HalScrRowBytes;
  for p := 0 to 3 do FillChar(HalScrPlanePtr(p, row0 * HalScrRowBytes)^, n, 0);
  Inc(HalTailClear, n * 4);
end;

procedure HalUpdateMapRows;
var ww, wh, sc, rows, cols, w2, h2: LongInt;
begin
  { A LEVEL EPOCH: the band's fill must happen once per level, and "once per call" is not that —
    this procedure runs at every present, so a flag reset here would re-fill (and wipe the HUD
    text the game just drew) on every frame.  Entering a level bumps the epoch. }
  if HalInLevel and not HalPrevInLevel then Inc(HalLevelEpoch);
  HalPrevInLevel := HalInLevel;
  { QUEUE F2: THE ARMING.  Everything the mod owns falls back to the ORIGINAL's own values here,
    because this runs at every present AND when the game enters/leaves a level: the page stride,
    the viewport, the HUD row — and, since f2, the SCREEN BUFFER's strides too (`HalExtArmed`),
    so a screen that is not the level is addressed exactly as the original addressed it. }
  HalExtArmed := False;
  HalMapRows := 10;
  HalMapCols := 20;
  HalPageBytes := HAL_PAGE_BYTES;
  HalHudTextRow := 10 * 16 + 12;
  HalHudLayerOn := False;
  { QUEUE G1 (round g1): the HUD text's own x offset is the PANEL's, so it is 0 wherever the band is
    the original's own (the panel starts at the screen's byte column 0 in the plain path). }
  HalHudXOff := 0;
  if not (HalFullscreen and HalOverscan and HalInLevel) then Exit;
  if HalDisplayMode <> HAL_LEVEL_MODE then Exit;
  ww := 0; wh := 0;
  if Win <> nil then SDL_GetWindowSize(Win, @ww, @wh);
  if (ww <= 0) or (wh <= 0) then Exit;
  if HalScaleGiven then
  begin
    sc := HalWinScale;
    if sc < 1 then sc := 1;
  end
  else
  begin
    sc := ww div 320;
    if wh div 200 < sc then sc := wh div 200;
    if sc < 1 then sc := 1;
  end;
  rows := (wh div sc - HAL_HUD_ROWS) div 16;
  if rows > 32 then rows := 32;
  { QUEUE M6: the HORIZONTAL viewport, by the same rule — the tile columns the screen and the
    scale allow, capped by the map's own 32 columns AND by HAL_EXT_MAX_COLS (the most whose two
    display pages fit in the mod's plane window; QUEUE F3 raised it to the map's own 32, so at a
    scale where the screen is wider than the map the ADDRESSING is no longer the limit), and
    never below the original's own 20 (the mod only ever ADDS columns). }
  cols := ww div sc div 16;
  if cols > 32 then cols := 32;
  if cols > HAL_EXT_MAX_COLS then cols := HAL_EXT_MAX_COLS;
  if cols < 20 then cols := 20;
  { *** NOT ENABLED YET ***  The mod's OWN ADDRESSING is written and in place (the page stride,
    the viewport, the HUD layer — see the body below), but enabling it still produces a WRONG
    PICTURE: MEASURED (headless, same tick, same inputs) the composed frame's map region differs
    from the plain run's own screen by 165,472 of 204,800 sub-pixels and the HUD band comes out
    half black / half white, so the fault is in the addressing or the compose, NOT in the HUD
    layer (disabling the layer changes nothing).  The activation is therefore gated off: with
    --overscan the port renders the original's own picture, which is verified, instead of a
    broken one.  Re-enable the two lines marked MOD-ON below once the plane contents have been
    compared per plane rather than by composed colour. }
  { ---- MOD-ON (both lines) ------------------------------------------------- }
  if not HalExtModEnabled then Exit;   { the switch: True activates the mod's own addressing }
  HalExtArmed := True;                 { QUEUE F2: the mod's buffer strides, page stride and
                                         viewport apply ONLY here — from this point on, while the
                                         LEVEL owns the picture (the level's play loop and the
                                         panels of the level's own flow that opt back in) }
  HalMapRows := rows;
  HalMapCols := cols;
  HalPageBytes := HAL_EXT_PAGE_BYTES;
  { THE HUD BAND, DECOUPLED BY POSITION.  It is its own band with its own row base that the HAL
    owns — the view's tile rows are decided by the screen and the scale, and the HUD rides below
    them — but it lives in the SAME page as the map, because MEASURED (VP_PLANE_DUMP, 2026-10-17)
    the game's glyph writes do not go through HalWinPtr at all: P16_DrawGlyphString passes
    ScreenPtr, which resolves into the heap arena, and the arena's screen slice is BYTE-IDENTICAL
    to HalPlanes (8000/8000 per plane, 0 of 200 rows differing).  A separate region would
    therefore never receive the text: a HalWinPtr-only redirection cannot reach a write that
    bypasses it.  Within one page the band works and cannot collide — the page stride is the
    mod's own (HAL_EXT_PAGE_BYTES = 35,328 B since QUEUE F3 = 883 rows of 40 B), and the
    tallest band position (32 tile rows + 40) is exactly 552 rows of a 64-B row = the page. }
  HalHudTextRow := HalMapRows * 16 + 12;
  HalHudLayerOn := False;
  HalStageClear;                 { QUEUE M8 (A8): the stage is REDRAWN each present -- black
                                   where no painter covers it (see HalStageClear) }
  if HalHudFillEpoch <> HalLevelEpoch then
  begin
    HalHudFillEpoch := HalLevelEpoch;
    HalHudBandFill;                 { the panel the original showed, at the band's own rows }
  end;
  { QUEUE G1 (round g1): THE HUD TEXT FOLLOWS THE PANEL, ON EVERY PRESENT.  The band is laid down
    once per level, but this procedure runs at every present, and the game's four digit fields are
    columns OF THE PANEL (byte columns 4/$13/$1B/$23 of the record the band blits), so the offset
    the text is drawn at has to be known at every P17_DrawHUD -- including the frames between a
    level's first present and its fill (there are none: the fill happens first) and any present
    after a re-arm.  Read from the same record, so the two can never disagree. }
  HalHudXOff := 0;
  if HalHudRecordWH(w2, h2) and (w2 <= HalScrRowBytes) then
    HalHudXOff := (HalScrRowBytes - w2) div 2;
  HalHudPanelW := w2;
  HalHudPanelH := h2;
end;

{ QUEUE F2: THE BANNER'S OWN CLAIM ON THE PICTURE (see the interface note).  The level flow's
  announcement panels are NOT the playfield: they are presented like the boot splash (1x, the
  mode's own pixels) AND addressed like the original's own screen (4 x 8,000 B planes at the
  original's $2000 page stride).  Setting `HalInLevel := False` is what makes HalUpdateMapRows'
  own reset section (HalMapRows 10 / HalMapCols 20 / HalPageBytes $2000 / HalExtArmed False) the
  state this panel draws in -- P64/P65 are called from INSIDE P70, where the level flag is still
  True.  The epoch rule is untouched: with the flag cleared at the panel and set again by the next
  level's play loop, HalUpdateMapRows still bumps the HUD band's epoch exactly once per level
  (MEASURED: the A5 fill count stays one per level entry). }
procedure HalBannerClaim(const owner: string);
begin
  HalInLevel := False;
  HalBanner := True;          { QUEUE F2: the BIG IMAGES' own 1x class (QUEUE G2 corrected who uses it) }
  HalScreenOwner := owner;
  HalUpdateMapRows;
end;

{ QUEUE G2 (round g1): THE STAGE ANNOUNCEMENT'S AND THE GAME OVER PANEL'S OWN CLAIM.  The user's
  binding correction of round 2's split: "when i said the banners should not be scalled, i was
  refering to the big images.  of course the stage's announcement must be scale as much as game over
  screen."  So these two screens are NOT the 1x class: they draw in the FRONT END's own state --
  the original's addressing (HalInLevel False, so HalUpdateMapRows' reset section is the state they
  paint in) and the mode's own 320x200 geometry, which the scale flags then apply to, exactly like
  the menu (`P77_Unit25AD_Wrap`) and the level's own screens.  `HalBanner` is cleared so the
  placement takes the ordinary scale rules instead of the splash's 1x branch. }
procedure HalScaledClaim(const owner: string);
begin
  HalInLevel := False;
  HalBanner := False;
  HalScreenOwner := owner;
  HalUpdateMapRows;
end;

{ QUEUE G2 (round g1): name the owner without touching the class (see the interface note). }
procedure HalOwnerClaim(const owner: string);
begin
  HalScreenOwner := owner;
end;

function HalMapRowsFor(Y0: LongInt): LongInt;
begin
  Result := HalMapRows;
  if Result > 32 - Y0 then Result := 32 - Y0;    { the map's own rows end at 32 }
  if Result < 1 then Result := 1;
  { QUEUE F1: THE PAINT'S OWN COVERAGE.  The painters use this as their loop bound, so recording
    it here is what lets `HalStageTailClear` blank exactly the rows this frame did NOT draw —
    without re-deriving the view-origin law (`Y0 := clamp(cam - 5, 0, 22)`) in the HAL. }
  HalPaintRows := Result;
end;

function HalMapColsFor(X0: LongInt): LongInt;
begin
  { the horizontal twin of HalMapRowsFor (QUEUE M6): the map's own columns end at 32, and the
    screen has HalMapCols of them.  The PLAIN path is the identity — HalMapCols = 20 and the
    painters clamp X0 to 12, so 32 - X0 >= 20 always holds and this returns the original's 20. }
  Result := HalMapCols;
  if Result > 32 - X0 then Result := 32 - X0;    { the map's own columns end at 32 }
  if Result < 1 then Result := 1;
end;

function HalCameraCol(anchor: LongInt): LongInt;
begin
  if not HalExtArmed then
  begin
    Result := anchor - 10;
    if Result < 0 then Result := 0;
    if Result > 12 then Result := 12;
    Exit;
  end;
  { the viewport covers the map: no horizontal scroll, and the map starts at column 0 }
  if HalMapCols >= 32 then
  begin
    Result := 0;
    Exit;
  end;
  Result := anchor - HalMapCols div 2;
  if Result < 0 then Result := 0;
  if Result > 32 - HalMapCols then Result := 32 - HalMapCols;
end;

function HalCameraRow(anchor: LongInt): LongInt;
begin
  if not HalExtArmed then
  begin
    Result := anchor - 5;
    if Result < 0 then Result := 0;
    if Result > 22 then Result := 22;
    Exit;
  end;
  { the viewport covers the map: no vertical scroll, and the map starts at row 0 }
  if HalMapRows >= 32 then
  begin
    Result := 0;
    Exit;
  end;
  Result := anchor - HalMapRows div 2;
  if Result < 0 then Result := 0;
  if Result > 32 - HalMapRows then Result := 32 - HalMapRows;
end;

procedure HalScreenPtrPublish(p: Pointer);
begin
  ScreenPtrVal := p;
end;

{ VP_PLANE_DUMP: the raw planes, for comparing two runs plane by plane (see HalPlaneDump) }
procedure HalPlaneDumpWrite;
var p: LongInt; f: File;
begin
  Assign(f, HalPlaneDump);
  {$I-} Rewrite(f, 1); {$I+}
  if IOResult <> 0 then Exit;
  { where do the two candidate screen memories actually live?  Writing it out answers the question
    the byte comparison cannot: identical bytes either mean one memory or two written alike.
    ONCE only — this is a diagnostic, not a per-frame log. }
  if not HalAddrPrinted then
  begin
    HalAddrPrinted := True;
    Writeln('vp_display: ADDR HalPlanes[0]=', PtrUInt(@HalPlanes[0][0]), ' HalBlkArena[0]=',
            PtrUInt(@HalBlkArena[0]), ' ScreenPtr=', PtrUInt(ScreenPtrVal));
    Flush(Output);
  end;
  { QUEUE F3: THE MOD'S WINDOW IS TALLER THAN THE ORIGINAL'S — its second display page runs past
    the original's 65,536-B extent — so a mod run dumps ITS OWN span and a reader can see the
    whole page the mod uploads into.  The PLAIN path's shape (4 x HAL_PLANE_SPAN + the
    arena = 306,259 B) is what the A7 control dump compares, and it is untouched. }
  if HalScrMod then
    for p := 0 to 3 do BlockWrite(f, HalPlanes[p], HAL_EXT_PLANE_SPAN)
  else
    for p := 0 to 3 do BlockWrite(f, HalPlanes[p], HAL_PLANE_SPAN);
  { AND the heap arena, because the game's glyph blit writes through ScreenPtr, which resolves
    into THIS memory (HalFarRegister(HAL_BLK_SEG, @HalBlkArena[0])), not into HalPlanes — so a
    text that never reaches HalPlanes is invisible to the compose.  Comparing the two says which
    memory a given write actually landed in. }
  BlockWrite(f, HalBlkArena, HAL_BLK_BYTES);
  { AND, with the mod, ITS OWN SCREEN BUFFER (QUEUE M2): a THIRD memory, at the mod's plane
    stride, that the game paints into and `D026D_VgaInit` uploads.  Without it a reader cannot
    tell "the row was never painted" from "the upload did not carry it" — the two halves of the
    M2 defect. }
  if HalScrMod then BlockWrite(f, HalModScreen, HAL_MOD_SCR_BYTES);
  Close(f);
end;

{ VP_PRESENT_DUMP: see HalPresentDump.  Writes the renderer's target (what the port just
  composed) as a binary PPM.  Dumped every 30th present rather than every frame: a
  1366x768 PPM is 3 MB, and writing one per frame at 18 Hz would distort the very run
  being measured. }
procedure HalPresentDumpWrite;
var w, h, y, x, i: LongInt; px, b: PByte; f: File; hdr: string;
begin
  if (Ren = nil) or (HalPresentDump = '') then Exit;
  w := 0; h := 0;
  if SDL_GetRendererOutputSize(Ren, @w, @h) <> 0 then Exit;
  if (w <= 0) or (h <= 0) then Exit;
  GetMem(px, w * h * 4);
  if px = nil then Exit;
  if SDL_RenderReadPixels(Ren, nil, SDL_PIXELFORMAT_ARGB8888, px, w * 4) <> 0 then
  begin
    FreeMem(px);
    Exit;
  end;
  {$I-}
  AssignFile(f, HalPresentDump);
  Rewrite(f, 1);
  {$I+}
  if IOResult <> 0 then
  begin
    FreeMem(px);
    Exit;
  end;
  hdr := 'P6' + #10 + IntToStr(w) + ' ' + IntToStr(h) + #10 + '255' + #10;
  BlockWrite(f, hdr[1], Length(hdr));
  GetMem(b, w * 3);
  if b <> nil then
  begin
    for y := 0 to h - 1 do
    begin
      for x := 0 to w - 1 do
      begin
        i := (y * w + x) * 4;
        { ARGB8888 on a little-endian machine stores B,G,R,A }
        b[x * 3] := px[i + 2];
        b[x * 3 + 1] := px[i + 1];
        b[x * 3 + 2] := px[i];
      end;
      BlockWrite(f, b^, w * 3);
    end;
    FreeMem(b);
  end;
  CloseFile(f);
  FreeMem(px);
  Writeln('vp_display: present dump -> ', HalPresentDump, '  (', w, 'x', h, ')');
  Flush(Output);
end;

{ ---------------- ALT+ENTER: fullscreen --------------------------------

  The user's feature (2026-10-16): "implement full screen with alt+enter and a
  flag for scalling to 1x to pixel perfect play".

  Alt+Enter is the DOSBox (-X) and Doom convention, so the chord is also what a
  player arriving from the emulator will try first.  FULLSCREEN_DESKTOP is used
  rather than the mode-switching SDL_WINDOW_FULLSCREEN: the panel keeps its
  resolution, the window is simply made desktop-sized, so nothing has to be
  restored when the game exits — the failure mode the user hit with other
  fullscreen games on this box.

  The chord is SWALLOWED: the guest's ISR never sees the Enter down, and the
  matching key-up is swallowed too (HalSwallowEnter) so no stray BREAK code
  clears a key the game never saw pressed. }
procedure HalToggleFullscreen;
var g: THalDispGeom; w, h, eff, pct: LongInt; st, st2: string; dr, drh: TSDLRect;
    hudOn: Boolean; hudTop: LongInt;
begin
  if Headless or (Win = nil) then Exit;
  if HalFullscreen then
  begin
    SDL_SetWindowFullscreen(Win, 0);
    HalFullscreen := False;
    { FULLSCREEN_DESKTOP left the window desktop-sized; SDL does not restore the
      old geometry, so put the windowed integer scale back explicitly }
    g := HalModeGeom(HalDisplayMode);
    SDL_SetWindowSize(Win, g.W * HalDisplayScale, g.H * HalDisplayScale);
  end
  else
  begin
    SDL_SetWindowFullscreen(Win, SDL_WINDOW_FULLSCREEN_DESKTOP);
    HalFullscreen := True;
  end;
  { report the state and the INTEGER scale the desktop actually affords: this is
    the line that makes the feature verifiable without a screenshot (a 320x200
    mode on a 1366x768 panel is 3x = 960x600 centred; a 640x480 mode is only 1x) }
  g := HalModeGeom(HalDisplayMode);
  w := 0; h := 0;
  SDL_GetWindowSize(Win, @w, @h);
  HalDispRects(dr, drh, hudOn, hudTop);
  eff := 1;
  if (g.W > 0) and (g.H > 0) and (w > 0) and (h > 0) then
  begin
    eff := w div g.W;
    if h div g.H < eff then eff := h div g.H;
    if eff < 1 then eff := 1;
  end;
  if HalFullscreen then st := 'on' else st := 'off';
  if hudOn then
  begin
    if HalOverscanStageCentred then st2 := 'OVERSCAN: stage centred, HUD centred on the bottom'
    else st2 := 'OVERSCAN: stage top-left, HUD centred on the bottom';
  end
  else if HalScaleGiven then st2 := 'at the scale you asked for'
  else if HalIntegerScale then st2 := 'whole-pixel fill'
  else st2 := 'fill (nearest, aspect kept)';
  pct := 0;
  if g.W > 0 then pct := (dr.w * 100) div g.W;
  if hudOn then
    Writeln('vp_display: fullscreen ', st, ' window=', w, 'x', h, ' mode=', g.W, 'x', g.H,
            ' stage=', dr.w, 'x', dr.h, ' at (', dr.x, ',', dr.y, ')  HUD rows ', hudTop,
            '..', g.H - 1, ' -> ', drh.w, 'x', drh.h, ' at (', drh.x, ',', drh.y, ')  ',
            st2, '  [Alt+Enter toggles]')
  else
    Writeln('vp_display: fullscreen ', st, ' window=', w, 'x', h, ' mode=', g.W, 'x', g.H,
            ' image=', dr.w, 'x', dr.h, ' at (', dr.x, ',', dr.y, ') = ', pct, '% of the grid',
            ' (fits ', eff, 'x whole), ', st2, '  [Alt+Enter toggles]');
  Flush(Output);
end;

{ PORT P4.6c: WHICH TABLE A COMPOSED PIXEL INDEX IS SHOWN THROUGH.
  `HalScrPal` is the SCREEN channel: it follows a mode set's own default (the
  standard VGA 16-colour palette, MEASURED from the ORIGINAL's own windows for
  modes $03 and $0D) and every DAC write the game makes (MEASURED at the title).
  `HalPalette` is the state a 3C7/3C9 READBACK returns and is what the DAC gates
  compare; DOSBox-X's two disagree on mode defaults, so the presenter must not
  assume the readback is the picture (see HalScrPal's comment). }
procedure HalDispColour(c: Byte; var r, g, b: Byte);
begin
  c := HalPalIdx[c and $0F];
  r := HalScrPal[c][0]; g := HalScrPal[c][1]; b := HalScrPal[c][2];
end;

procedure HalFrameCompleteDump;
begin
  { writes the same files as the present-time dumps, but the caller is the game at the END of its
    drawing block, so what lands on disk is a COMPLETE frame.  MEASURED why this exists: a dump
    taken at a present catches a half-painted screen — in the PLAIN path too (111 of 200 rows). }
  if HalPlaneDump <> '' then HalPlaneDumpWrite;
  if HalPresentDump <> '' then HalPresentDumpWrite;
end;

procedure HalVideoPresent;
var g: THalDispGeom; x, y, c: LongInt; pr, pg, pb: Byte;
    dst, hdst, src: TSDLRect; hasHud: Boolean; hudTop: LongInt;
begin
  HalUpdateMapRows;                       { --overscan: the viewport, BEFORE composing }
  HalComposeFrame;
  g := HalModeGeom(HalDisplayMode);
  { the pre-P4.6 parity view (HalFrameBuffer's contract: the 320x200 EGA page
    view the HAL self-check and the P4.x gates hash) }
  for y := 0 to HAL_VH - 1 do
    for x := 0 to HAL_VW - 1 do FB[y * HAL_VW + x] := HalWinPixelAt(x, y, HAL_VW div 8);

  if Headless or (Ren = nil) or (Win = nil) then Exit;
  if HalOverscan and (not HalFullscreen) and (not HalOverscanNoted) then
  begin
    HalOverscanNoted := True;
    Writeln('vp_display: --overscan applies to FULLSCREEN only — in a window the window IS the');
    Writeln('            content, so there is nothing beyond it to overscan.  Alt+Enter for it.');
  end;
  if (Tex = nil) or (g.W <> TexW) or (g.H <> TexH) then HalDisplayRetarget(g);
  if (Tex = nil) or (g.W <> TexW) or (g.H <> TexH) then Exit;

  { compose the indexed frame into ARGB8888 through the mode's colour table
    (the DAC the game loaded, or for a text mode the palette the emulator
    renders text with — see HalDispColour, PORT P4.6c) }
  for y := 0 to g.H - 1 do
    for x := 0 to g.W - 1 do
    begin
      c := DispIdx[y * g.W + x];
      HalDispColour(Byte(c), pr, pg, pb);
      DispRGBA[y * g.W + x] := $FF000000 or (LongWord(pr) shl 16)
                                           or (LongWord(pg) shl 8)
                                           or LongWord(pb);
    end;
  SDL_UpdateTexture(Tex, nil, @DispRGBA[0], g.W * 4);
  SDL_RenderClear(Ren);
  HalDispRects(dst, hdst, hasHud, hudTop);
  { --overscan draws the game's screen as TWO copies from one texture: the rows above
    the HUD (the stage, anchored top-left) and the HUD rows (centred on the bottom).
    Everything else is a single copy of the whole grid. }
  src.x := 0; src.y := 0; src.w := g.W;
  if hasHud and (hudTop > 0) and (hudTop < g.H) then
  begin
    src.h := hudTop;
    SDL_RenderCopy(Ren, Tex, @src, @dst);
    src.y := hudTop;
    src.h := g.H - hudTop;
    SDL_RenderCopy(Ren, Tex, @src, @hdst);
  end
  else
  begin
    src.h := g.H;
    SDL_RenderCopy(Ren, Tex, @src, @dst);
  end;
  Inc(HalPresentFrames);
  if (HalPresentDump <> '') and ((HalPresentFrames mod HalPresentDumpEvery) = 0) then HalPresentDumpWrite;
  if (HalPlaneDump <> '') and ((HalPresentFrames mod HalPresentDumpEvery) = 0) then HalPlaneDumpWrite;
  SDL_RenderPresent(Ren);
end;

{ ---------------- P5.2: the HUMAN PATH's own log ----------------------------

  The user's first hands-on session reported two things no gate in the suite
  covered (QUEUE P5.2), and the reason is that EVERY keyed gate drives the port
  with REC-style `latch`/`rel` words written straight into DGROUP - i.e. they
  skip the ring, HalKbdService and the game's own INT 9 ISR, which is the whole
  path a real keyboard travels.  `VP_KBD_LOG=<file>` records that path: every
  SDL key event as SDL delivered it, every byte pushed into the 8042 model, every
  byte the ISR read, and every service pass.  It is env-gated and OFF by default
  (nothing but this unit's own counters is touched), so it cannot change what a
  run does - the same rule the trace writer follows.  The file is what a `push`
  script or an xdotool-driven window is measured with. }
var
  KbdLogOn: Boolean;
  KbdLogF: Text;
  KbdLogPath: string;

procedure KbdLog(const s: string);
begin
  if not KbdLogOn then Exit;
  Writeln(KbdLogF, Ticks, ' ', HalTraceWrote, ' ', s);
  Flush(KbdLogF);
end;

procedure KbdLogOpen;
begin
  KbdLogPath := GetEnvironmentVariable('VP_KBD_LOG');
  if KbdLogPath = '' then Exit;
  {$I-}
  AssignFile(KbdLogF, KbdLogPath);
  Rewrite(KbdLogF);
  {$I+}
  if IOResult <> 0 then
  begin
    Writeln('vp_kbd: cannot write ', KbdLogPath);
    Flush(Output);
    Exit;
  end;
  KbdLogOn := True;
  Writeln(KbdLogF, '#VPKBD 1 tick_hz=', HAL_TICK_HZ:0:4, ' kbuf=', HAL_KBUF,
          ' (columns: ticks trace_frame event)');
  Flush(KbdLogF);
end;

function HalInputInit: LongInt;
begin
  KbdH := 0; KbdT := 0; KBufN := 0;
  BioH := 0; BioT := 0; BioN := 0;
  QuitFlag := False;
  KbdLogOpen;
  Result := SDL_InitSubSystem(SDL_INIT_EVENTS);
end;

procedure HalInputPoll;
var e: TSDLEvent; sd: LongWord; dsc: Byte; k: LongWord;
begin
  while SDL_PollEvent(@e) <> 0 do
    case SDLEventType(e) of
      SDL_EV_QUIT: QuitFlag := True;
      SDL_EV_KEYDOWN:
        begin
          sd := SDLEventScancode(e);
          k := sd and $FF;
          dsc := SdlSc[k];                       { the machine's translation }
          { PORT (2026-10-16, user's feature): ALT+ENTER toggles fullscreen.  The
            modifier is carried ON the key event (SDL_KeyboardEvent.keysym.mod, read
            by SDLEventMod), so no SDL_GetModState call is needed, and the chord is
            SWALLOWED: pushing $1C here would hand the game an Enter it never asked
            for (in a menu that is Enter-committed, that is a stray selection). }
          if ((SDLEventMod(e) and KMOD_ALT) <> 0) and
             ((k = SDL_SCANCODE_RETURN) or (k = SDL_SCANCODE_KP_ENTER)) then
          begin
            if SDLEventRepeat(e) = 0 then     { a HELD Alt+Enter must not strobe }
            begin
              HalSwallowEnter := True;
              HalToggleFullscreen;
            end;
          end
          else
          begin
            KbdLog('sdl down sc=' + IntToStr(k) +
                   ' repeat=' + IntToStr(SDLEventRepeat(e)) +
                   ' dsc=' + IntToStr(dsc));
            { PORT P4.6(a2): ESC is NOT a quit key — it is a GAME key
              (P79_MenuDispatcher exits its menu on #$1B; in a level it sets the game's
              own exit byte).  Only a window-manager close ends the process.  This
              assignment used to set the flag for ESC and nothing ever read it, which is
              half of why the window could not be closed (user-reported 2026-10-15). }
            if (dsc <> 0) and (SDLEventRepeat(e) = 0) then HalKbdPush(dsc);
          end;
        end;
      SDL_EV_KEYUP:
        begin
          { the ISR needs the BREAK code: scancode or $80 (a key that is never
            released would stay held forever in KeyHeld) }
          k := SDLEventScancode(e) and $FF;
          dsc := SdlSc[k];
          if ((k = SDL_SCANCODE_RETURN) or (k = SDL_SCANCODE_KP_ENTER)) and HalSwallowEnter then
            HalSwallowEnter := False          { the Alt+Enter chord's own release }
          else
          begin
            KbdLog('sdl up   sc=' + IntToStr(k) + ' dsc=' + IntToStr(dsc));
            if dsc <> 0 then HalKbdPush(dsc or $80);
          end;
        end;
    else
      KbdLog('sdl other type=' + IntToStr(SDLEventType(e)));
    end;
end;

function HalInputGet(var scan: Byte): Boolean;
begin
  { the next 8042 output byte, exactly what the game's ISR reads from port $60 }
  Result := HalKbdRead(scan);
end;

function HalInputQuit: Boolean;
begin
  Result := QuitFlag;
end;

{ ---------------- the keyboard: 8042 bytes, the INT 9 hook, the BIOS buffer --
  See the interface note: two byte streams, because the target has two. }

procedure HalKbdInstall(h: THalKbdHook);
begin
  KbdHook := h;
  HalKbdHooked := h <> nil;
end;

procedure HalKbdRemove;
begin
  KbdHook := nil;
  HalKbdHooked := False;
end;

function HalKbdInstalled: Boolean;
begin
  Result := HalKbdHooked;
end;

procedure HalKbdPush(sc: Byte);
begin
  if KBufN >= HAL_KBUF then
  begin
    { the 8042 has a one-byte output buffer and a small FIFO; a full queue drops
      the byte exactly as a real controller overrun does.  Counted so a runaway
      producer cannot hide behind this branch. }
    Inc(HalKbdStalls);
    KbdLog('push DROPPED sc=' + IntToStr(sc) + ' n=' + IntToStr(KBufN) +
           ' stalls=' + IntToStr(HalKbdStalls));
    Exit;
  end;
  KbdQ[KbdT] := sc;
  KbdT := (KbdT + 1) mod HAL_KBUF;
  Inc(KBufN);
  Inc(HalKbdPushes);
  KbdLog('push sc=' + IntToStr(sc) + ' (' +
         IntToStr(HalKbdPushes) + ') n=' + IntToStr(KBufN));
end;

function HalKbdRead(var sc: Byte): Boolean;
begin
  if KBufN = 0 then Exit(False);
  sc := KbdQ[KbdH];
  KbdH := (KbdH + 1) mod HAL_KBUF;
  Dec(KBufN);
  KbdLog('isr read sc=' + IntToStr(sc) + ' n=' + IntToStr(KBufN));
  Result := True;
end;

function HalKbdPending: LongInt;
begin
  Result := KBufN;
end;

procedure HalKbdAck;
begin
  { the target's tail (`in al,$61` / `or $80` / `out $61` / `and $7F` / `out
    $61`, then `mov al,$20` / `out $20`) clears and re-sets the keyboard clock
    line and sends the PIC its EOI.  The byte read is the controller status and
    the target tests none of its bits, so its observable effect on the game is
    nothing; a real EOI is what lets the NEXT interrupt through, and in the port
    "the next interrupt" is HalKbdService's next pending byte — so the model is
    this counter, which also lets a vector prove the ISR reached its tail. }
  Inc(HalKbdAcks);
end;

procedure HalBiosPushRaw(ascii, sc: Byte);
begin
  if BioN > HAL_BBUF - 2 then Exit;
  BioQ[BioT] := ascii;
  BioT := (BioT + 1) mod HAL_BBUF;
  Inc(BioN);
  if ascii = 0 then
  begin
    { an EXTENDED key: the BIOS buffer word is (0, scancode) and DOS hands the
      scancode out on the NEXT read (the game's LineReader turns that into
      `#0 + Chr(sc)`) }
    BioQ[BioT] := sc;
    BioT := (BioT + 1) mod HAL_BBUF;
    Inc(BioN);
  end;
end;

procedure HalBiosPush(ascii, sc: Byte);
begin
  HalBiosPushRaw(ascii, sc);
end;

procedure HalBiosPushSc(sc: Byte);
begin
  HalBiosPushRaw(HalScToAscii(sc), sc);
end;

function HalBiosPending: LongInt;
begin
  Result := BioN;
end;

{ ---------------- P4.1: the $B800 text screen + the boot dump --------------- }

procedure HalTextScreenWrite(src: Pointer; n: LongInt);
var i: LongInt; p: PByte;
begin
  if (src = nil) or (n <= 0) then Exit;
  if n > HAL_TEXT_BYTES then
  begin
    { the target's own Move is exactly $0FA0 = 4,000 B, i.e. the whole screen;
      anything longer would run off the buffer, so it is clamped AND counted
      (a silent clamp is how a wrong constant hides). }
    Inc(HalTextOverruns);
    n := HAL_TEXT_BYTES;
  end;
  p := PByte(src);
  for i := 0 to n - 1 do HalTextScreen[i] := p[i];
  Inc(HalTextWrites);
end;

procedure HalSaveRawFile(const path: string; var b; n: LongInt);
var f: File;
begin
  Assign(f, path);
  Rewrite(f, 1);
  BlockWrite(f, b, n);
  Close(f);
end;

var
  BootDumpPath: string;
  BootDumpInit: Boolean = False;
  BootDumped: Boolean = False;
  BootDumpAt: LongInt = 1;        { which BIOS key read dumps (VP_BOOT_DUMP_AT) }
  BootKeyCalls: LongInt = 0;      { HalBiosKeyRead calls so far }

function HalBootDumpDir: string;
begin
  Result := BootDumpPath;
end;

procedure HalBootDump(const why: string);
var d, s: string; p: LongInt; f: Text; pal: array[0..47] of Byte;
begin
  if not BootDumpInit then
  begin
    BootDumpPath := GetEnvironmentVariable('VP_BOOT_DUMP');
    s := GetEnvironmentVariable('VP_BOOT_DUMP_AT');
    if s <> '' then BootDumpAt := StrToIntDef(s, 1);
    BootDumpInit := True;
  end;
  Inc(BootKeyCalls);
  if (BootDumpPath = '') or BootDumped or (BootKeyCalls <> BootDumpAt) then Exit;
  BootDumped := True;
  d := BootDumpPath;
  if d[Length(d)] <> '/' then d := d + '/';
  for p := 0 to 3 do
    HalSaveRawFile(d + 'plane' + IntToStr(p) + '.bin', HalPlanes[p], HAL_PLANE_SPAN);
  HalSaveRawFile(d + 'text.bin', HalTextScreen, HAL_TEXT_BYTES);
  for p := 0 to 15 do
  begin
    pal[p * 3] := HalPalette[p][0];
    pal[p * 3 + 1] := HalPalette[p][1];
    pal[p * 3 + 2] := HalPalette[p][2];
  end;
  HalSaveRawFile(d + 'dac.bin', pal, 48);
  Assign(f, d + 'boot_info.txt');
  Rewrite(f);
  Writeln(f, 'vp_boot: dumped at ', why, ' (key read ', BootKeyCalls, ')');
  Writeln(f, 'video_mode=', HalVideoModeReg, ' (0x', IntToHex(HalVideoModeReg, 4), ')');
  { ONE key per line: tools/boot_gate.py parses `k=v` lines, and a second pair
    on the same line would hide behind the first key's value. }
  Writeln(f, 'map_mask=', HalMapMask);
  Writeln(f, 'display_page=', HalDisplayPage);
  Writeln(f, 'plane_span=', HAL_PLANE_SPAN);
  Writeln(f, 'win_fallbacks=', HalWinFallbacks);
  Writeln(f, 'bios_reads=', HalBiosReads);
  Writeln(f, 'text_writes=', HalTextWrites);
  Writeln(f, 'text_overruns=', HalTextOverruns);
  Writeln(f, 'speaker_gates=', HalSpeakerGates);
  Writeln(f, 'pit_writes=', HalPitWrites_Total);
  Writeln(f, 'far_unresolved=', HalFarUnresolved);
  { PORT P4.8: what the data resolver found (the boot gate's own expectation is
    that a run from ANY directory resolves both machine files) }
  Writeln(f, 'data_missing=', HalDataMissing);
  Writeln(f, 'data_dirs=', HalDataSearchPath);
  for p := 0 to HalDataNResolved - 1 do
    Writeln(f, 'data_file=', HalDataResolved[p]);
  Writeln(f, 'font_ok=', HalFontOk);
  Writeln(f, 'font_missing_frames=', HalFontMissing);
  Writeln(f, 'font_path=', HalFontPath);
  for p := 0 to HAL_FAR_SLOTS - 1 do
    if HalFarLive[p] then
      Writeln(f, 'far[', p, ']=seg ', HalFarSeg[p], ' len ', HalFarLen[p]);
  Writeln(f, 'dac0_7bit=', HalPalette[0][0], ',', HalPalette[0][1], ',', HalPalette[0][2],
             ' dac1=', HalPalette[1][0], ',', HalPalette[1][1], ',', HalPalette[1][2]);
  Close(f);
  Writeln('vp_boot: dumped 4 x ', HAL_PLANE_SPAN, ' B planes + the text screen to ', d,
          ' (', why, ')');
  Flush(Output);
  Halt(0);
end;

{ PORT P4.1: scripted input for the headless boot gate.  `VP_BOOT_KEYS=3B,39`
  pushes those scancodes into the BIOS buffer (the same injection the DOS
  harness's REC.PAS did through 0040:001E), so a run with no SDL window can
  still walk the boot path's key waits. }
procedure HalBootKeys;
var s: string; i: LongInt; acc: LongInt; have: Boolean; c: Char;
begin
  s := GetEnvironmentVariable('VP_BOOT_KEYS');
  if s = '' then Exit;
  acc := 0; have := False;
  for i := 1 to Length(s) + 1 do
  begin
    if i <= Length(s) then c := s[i] else c := ',';
    if c = ',' then
    begin
      if have then HalBiosPushSc(Byte(acc));
      acc := 0; have := False;
    end
    else
    begin
      have := True;
      if (c >= '0') and (c <= '9') then acc := acc * 16 + (Ord(c) - Ord('0'))
      else if (c >= 'a') and (c <= 'f') then acc := acc * 16 + (Ord(c) - Ord('a') + 10)
      else if (c >= 'A') and (c <= 'F') then acc := acc * 16 + (Ord(c) - Ord('A') + 10);
    end;
  end;
end;

function HalBiosKeyRead: Byte;
begin
  HalBootDump('HalBiosKeyRead');
  while BioN = 0 do HalIdle;      { `mov ah,7 / int $21` BLOCKS until a key }
  Result := BioQ[BioH];
  BioH := (BioH + 1) mod HAL_BBUF;
  Dec(BioN);
  Inc(HalBiosReads);
end;

function HalScToAscii(sc: Byte): Byte;
begin
  if sc <= $58 then Result := ScAscii[sc] else Result := 0;
end;

function HalSdlToSc(code: Word): Byte;
begin
  { TRAP PAID (P3.2): FPC is case-insensitive, so a parameter named `sdlsc`
    IS the const `SdlSc` — `SdlSc[sdlsc]` then reads "illegal qualifier"
    (indexing a Word).  Same family as the SDL_QUIT/SDL_Quit collision in the
    bindings. }
  if code <= $FF then Result := SdlSc[code] else Result := 0;
end;

procedure HalKbdService;
var sc, ascii: Byte; before: LongInt;
begin
  if KbdLogOn and (KBufN > 0) then
    KbdLog('service enter hook=' + IntToStr(Ord(HalKbdHooked)) +
           ' n=' + IntToStr(KBufN));
  while KBufN > 0 do
    if HalKbdHooked and (KbdHook <> nil) then
    begin
      before := KBufN;
      KbdHook;                       { the ISR does its own `in al,$60` }
      if KBufN >= before then
      begin
        { a hook that never read the port would spin here forever: drop the
          byte and count it, so the mistake is loud instead of a hang }
        HalKbdRead(sc);
        Inc(HalKbdStalls);
      end;
    end
    else
    begin
      HalKbdRead(sc);
      ascii := HalScToAscii(sc);
      HalBiosPushRaw(ascii, sc);     { the BIOS's own INT 9 handler owns it now }
    end;
end;

{ ---------------- the tick: INT 1C, the PIT and the speaker ---------------- }

procedure HalTimerInstall(h: THalTickHook);
begin
  TickHook := h;
  HalTickHooked := h <> nil;
end;

procedure HalTimerRemove;
begin
  TickHook := nil;
  HalTickHooked := False;
end;

function HalTimerInstalled: Boolean;
begin
  Result := HalTickHooked;
end;

procedure HalTickChain;
begin
  { the target's `pushf / call OldTVec`: the old INT 1C vector, i.e. the BIOS's
    own per-tick work.  The port's BIOS has no resident tick handler and nothing
    in the game reads what the chained handler does, so the model counts the
    call — the port keeps the STATEMENT, which is what the parity harness needs
    to see. }
  Inc(HalTickChainCalls);
end;

procedure HalTickService;
begin
  { P4.3: the recorder's own point.  The original's REC.EXE is the INT 1Ch
    handler the game's TimerISR chains to FIRST (`pushf / call OldTVec`), so the
    oracle's record for tick N is the state BEFORE that tick's game work — the
    port writes its record in the same place, before firing the hook. }
  HalTraceTick;
  Inc(HalTickFired);
  if HalTickHooked and (TickHook <> nil) then TickHook;
  { PORT P4.6: what a CRT does — the displayed page is on screen CONTINUOUSLY, so
    the game's picture follows at the tick rate without the game asking.  This is
    the whole reason a windowed `valley` shows something at all: nothing in the
    ported code calls HalVideoPresent (the original wrote to video memory and the
    hardware displayed it).  Headless runs (every gate) skip it, and the model,
    the trace and the tick are untouched by it. }
  if not Headless then
  begin
    { P8.1: this tick's worth of the speaker, under the same guard as the picture -
      a run with a real clock and a real window is the only place anything plays
      into, and the model, the trace and the tick are untouched by it too. }
    HalAudioSync;
    HalVideoPresent;
  end;
end;

function HalTimerFreeRun(on: Boolean): Boolean;
begin
  Result := FreeRun;
  FreeRun := on;
end;

function HalTimerVirtual: Boolean;
begin
  Result := FreeRun;
end;

procedure HalClockAdvance;
var nowMs: LongWord; dt: Double;
begin
  nowMs := SDL_GetTicks;
  dt := Double(nowMs - LastMs);
  LastMs := nowMs;
  TickAcc := TickAcc + dt / (1000.0 / HAL_TICK_HZ);
  while TickAcc >= 1.0 do
  begin
    TickAcc := TickAcc - 1.0;
    Inc(Ticks);
    HalTickService;
  end;
end;

procedure HalClockProbe;
var ms: LongWord; ticks: LongInt;
begin
  { PORT P4.7: `VP_CLOCK_PROBE=<ms>` measures the port's INTERACTIVE clock (the
    wall-clock tick source a player gets) against real time and exits.  The
    deterministic free-run clock (`--trace-out`: one tick per HalIdle) is the
    parity harness's own convention and is deliberately NOT what this measures:
    the point is that the port's PLAYER-facing clock is the hardware's 18.2065 Hz
    BIOS rate, while a deterministic trace's tick INDEX is a harness quantity. }
  if HalClockProbeT0 = 0 then
  begin
    HalClockProbeT0 := SDL_GetTicks;
    HalClockProbeTicks0 := HalTickFired;
    Exit;
  end;
  ms := SDL_GetTicks - HalClockProbeT0;
  if ms < LongWord(HalClockProbeMs) then Exit;
  ticks := HalTickFired - HalClockProbeTicks0;
  Writeln('vp_clock: probe_ms=', ms, ' ticks=', ticks,
          ' rate_hz=', Double(ticks) * 1000.0 / Double(ms):0:4,
          ' hz_expected=', HAL_TICK_HZ:0:4);
  Flush(Output);      { HalExitNow is _exit(2): unflushed stdout would be lost }
  HalExitNow(0);
end;

procedure HalIdle;
begin
  HalInputPoll;
  { PORT P4.6(a2): ACT on a window-manager close.  SDL_QUIT was recorded into a flag
    that no caller ever read, so the WM's close button did nothing and the window
    could not be closed at all (user-reported 2026-10-15).  HalIdle is the pump every
    wait loop spins on (HalBiosKeyRead, the key pauses, the tick waits), so acting
    here also keeps the window responsive while the game sits at the title/menu.
    HalExitNow is the _exit(2) path — SDL's own teardown spins on this box once the
    audio device has been opened. }
  if HalInputQuit then HalExitNow(0);
  HalKbdService;
  if FreeRun then
  begin
    { the deterministic clock: the tick cadence follows the GAME's own calls }
    Inc(Ticks);
    HalTickService;
  end
  else
  begin
    HalClockAdvance;
    SDL_Delay(1);
  end;
  if HalClockProbeMs > 0 then HalClockProbe;
end;

function HalTimerInit: LongInt;
var f: string;
begin
  f := GetEnvironmentVariable('HAL_FPS');
  if f <> '' then FPS := StrToFloatDef(f, 70.0);
  if FPS <= 0 then FPS := 70.0;
  Ticks := 0; TickAcc := 0; LastMs := SDL_GetTicks;
  FreeRun := EnvOn('HAL_TICKVIRTUAL');   { the parity harness's clock }
  f := GetEnvironmentVariable('VP_CLOCK_PROBE');
  if f <> '' then HalClockProbeMs := StrToIntDef(f, 0);
  HalKbdHooked := False; KbdHook := nil;
  HalTickHooked := False; TickHook := nil;
  Result := 0;
end;

function HalTimerTicks: LongWord;
begin
  Result := Ticks;
end;

procedure HalTimerWaitFrame;
var t0, spent: LongWord; period: Double;
begin
  t0 := SDL_GetTicks;
  HalClockAdvance;
  period := 1000.0 / FPS;
  spent := SDL_GetTicks - t0;
  if Double(spent) < period then SDL_Delay(LongWord(Trunc(period - Double(spent))));
end;

function EnsureAudio: Boolean; forward;

function HalAudioInit: LongInt;
var ms, t0: LongWord; n0: LongInt;
begin
  AudioOff := EnvOn('HAL_NOAUDIO');
  AudioDev := 0; AudioTried := False;
  Result := 0;
  { P8.1: `VP_AUDIO_SELFTEST=<ms>` — the DEVICE-level self-test.  It is the one
    path a parity gate cannot reach (the gates run headless, and the live pump
    deliberately does nothing there), so the port can be asked to prove its own
    audio path by itself: open the device, hold a 1000 Hz tone (the game's own
    registers: divisor 1193 through `out $43/$42` and the gate through `out $61`),
    pump for <ms>, then report what reached the device and whether it DRAINED
    (a paused device never drains a queue - that is the defect this hook exists to
    catch).  Off unless the env var is set. }
  ms := LongWord(StrToIntDef(GetEnvironmentVariable('VP_AUDIO_SELFTEST'), 0));
  if ms > 0 then
  begin
    if not EnsureAudio then
    begin
      Writeln('vp_audio: SELFTEST FAILED - no device (driver=',
              GetEnvironmentVariable('SDL_AUDIODRIVER'), ')');
      Halt(9);
    end;
    Writeln('vp_audio: device=', AudioDev, ' freq=', AudioFreq, ' channels=',
            AudioChannels, ' samples=', AudioSamples);
    HalPitWrite($43, $B6);
    HalPitWrite($42, Lo(1193));
    HalPitWrite($42, Hi(1193));
    HalSpeakerPortWrite(HalSpeakerPortRead or 3);
    if HalSpeakerFreq <> HAL_PIT_HZ div 1193 then
    begin
      Writeln('vp_audio: SELFTEST FAILED - tone register says ', HalSpeakerFreq,
              ' Hz, expected ', HAL_PIT_HZ div 1193);
      Halt(9);
    end;
    t0 := SDL_GetTicks;
    n0 := HalAudQueued;
    HalAudForce := True;      { the pump is normally gated OFF in a headless or
                                free-run process; this self-test IS the exception }
    while (SDL_GetTicks - t0) < ms do
    begin
      SDL_Delay(10);
      HalAudioSync;
    end;
    HalAudForce := False;
    Writeln('vp_audio: selftest ', ms, ' ms -> ', HalAudQueued - n0,
            ' sample(s) handed to the device at ', HalSpeakerFreq, ' Hz (',
            HalSpkVoiced, ' voiced of ', HalSpkSamples, ' generated)');
    SDL_Delay(300);
    Writeln('vp_audio: queue 300 ms after the pump stopped = ',
            SDL_GetQueuedAudioSize(AudioDev), ' B (0 = the device PLAYED them)');
    HalAudioShutdown;
    Halt(0);
  end;
end;

function EnsureAudio: Boolean;
var want, have: TSDLAudioSpec;
begin
  if AudioOff then Exit(False);
  if AudioDev <> 0 then Exit(True);
  if AudioTried then Exit(False);
  AudioTried := True;
  if SDL_InitSubSystem(SDL_INIT_AUDIO) <> 0 then Exit(False);
  FillChar(want, SizeOf(want), 0);
  want.freq := HAL_AUD_HZ; want.format := SDL_AUDIO_S16SYS; want.channels := 1;
  want.samples := 1024;
  want.callback := nil;              { the queue API: SDL pulls what we push }
  AudioDev := SDL_OpenAudioDevice(nil, 0, @want, @have, 0);
  if AudioDev = 0 then Exit(False);
  { P8.1 DEFECT, MEASURED: a device opened this way is PAUSED - it consumes
    NOTHING until it is unpaused, so every sample the port ever queued sat in the
    queue for ever and the port had never made a sound.  Probe
    `../valley-port-work/p70/probe_pause.pas` measures it directly: 8,820 B
    queued -> 8,820 B after 400 ms without the unpause, -> 0 B with it (same
    result on the dummy and the real driver). }
  SDL_PauseAudioDevice(AudioDev, 0);
  AudioFreq := have.freq; AudioChannels := LongInt(have.channels);
  AudioSamples := LongInt(have.samples);
  Result := True;
end;

procedure HalAudioBeep(freq_hz, ms: LongInt);
var half, samples, i: LongWord; buf: PSmallInt; amp: SmallInt;
begin
  if (freq_hz <= 0) or (ms <= 0) or (not EnsureAudio) then Exit;
  half := LongWord(Trunc(HAL_AUD_HZ / (2.0 * freq_hz) + 0.5));
  if half = 0 then half := 1;
  samples := LongWord(Trunc(HAL_AUD_HZ * ms / 1000.0));
  if samples > HAL_AUD_HZ then samples := HAL_AUD_HZ;
  GetMem(buf, samples * SizeOf(SmallInt));
  if buf = nil then Exit;
  amp := 6000;
  for i := 0 to samples - 1 do
    if ((i div half) and 1) <> 0 then buf[i] := amp else buf[i] := -amp;
  SDL_QueueAudio(AudioDev, buf, samples * SizeOf(SmallInt));
  FreeMem(buf);
end;

procedure HalAudioShutdown;
begin
  if AudioDev <> 0 then begin SDL_CloseAudioDevice(AudioDev); AudioDev := 0; end;
end;

{ the PIT + the speaker: the target's TimerISR and Drv1E62_TimerRemove write
  channel 2 (`out $43` mode byte, then `out $42` twice: divisor lo, hi) and gate
  the speaker through port $61 bits 0/1 (`or 3` on, `and $FC` off).  The port
  keeps the same registers as real state, LOGS every write (the P3.3 gate
  compares the sequence against beep.py's model) and sounds the gate as a square
  wave at 1,193,182 / divisor.

  ---- P8.1: WHAT THE MODEL WAS, AND WHAT IT IS NOW --------------------------
  UNTIL P8.1 the port did not sound the speaker, it BEEPED: every gate-ON write
  queued a FIXED 60 ms burst (`HalSpeakerTone` -> HalAudioBeep) at the divisor's
  frequency, and only while the audio queue happened to be short.  Two things are
  wrong with that against the original, and both are audible:
    (a) DURATION.  On the real machine the 8253's channel 2 runs CONTINUOUSLY and
        the gate only CONNECTS it to the speaker (a switch, port $61 bit 0/1).
        The tone therefore lasts exactly as long as the GAME holds the gate on -
        its own note length, counted in ticks by `SndB` in the handler - which can
        be 2 ticks (the step voice) or 50.  A 60 ms burst is 1.09 ticks: it stops
        before a note is over, and it re-attacks on every write.
    (b) CONTINUITY.  `if queue short` throttling means a note is retriggered at
        whatever rate the queue drains - the original's note has ONE attack and
        one clean release (`and $FC`).
  THE MODEL BELOW is the hardware's own structure: the state is the two registers
  the game writes (the gate and the channel-2 divisor) and the emitted stream is
      gate OFF or divisor 0  ->  0 (unconnected: silence)
      gate ON                ->  +/-amp, one half period per
                                 (HAL_AUD_HZ * divisor) / (2 * HAL_PIT_HZ) samples
  The half period is kept as a FRACTIONAL phase accumulator in 8253 input-clock
  units, so the average frequency is EXACTLY HAL_PIT_HZ / divisor - a note is not
  quantised to the nearest integer half period (at 397 Hz that quantisation would
  be 2.6% = 10 Hz flat). }

function HalSpeakerPortRead: Byte;
begin
  Result := HalSpeakerPort;
end;

function HalSpeakerFill(dst: PSmallInt; n: LongInt): LongInt;
var i, thr: LongInt;
begin
  thr := (LongInt(HAL_AUD_HZ) * PitCh2Div) div 2;
  if HalSpeakerGateOn and (PitCh2Div > 0) and (thr > 0) then
  begin
    for i := 0 to n - 1 do
    begin
      Inc(HalSpkPhase, HAL_PIT_HZ);
      if HalSpkPhase >= thr then
      begin
        Dec(HalSpkPhase, thr);
        HalSpkLevel := -HalSpkLevel;
      end;
      if dst <> nil then dst[i] := SmallInt(HalSpkLevel * HAL_SPK_AMP);
    end;
    Inc(HalSpkVoiced, n);
  end
  else
  begin
    HalSpkPhase := 0;
    HalSpkLevel := 1;
    if dst <> nil then FillChar(dst^, LongInt(n) * SizeOf(SmallInt), 0);
  end;
  Inc(HalSpkSamples, n);
  Result := n;
end;

procedure HalAudioSync;
var ms: LongWord; want, n: LongInt;
    buf: array[0..HAL_AUD_BURST - 1] of SmallInt;
begin
  { THE LIVE PATH.  Runs only where there IS a real clock and a real device: in a
    headless run (every gate) or under the deterministic free-run clock
    (`--trace-out`) it returns immediately, so the parity harness is untouched by
    the audio model - exactly as the original's CRT does not care about the
    speaker.  The samples owed are the ones the wall clock has passed since the
    last call, rendered from the state in force NOW, i.e. the tone the game is
    holding at this instant. }
  if AudioOff or ((Headless or FreeRun) and not HalAudForce) then Exit;
  if not EnsureAudio then Exit;      { P8.1: opens AND unpauses on first use }
  if AudioDev = 0 then Exit;
  ms := SDL_GetTicks;
  if HalAudMsRef = 0 then
  begin
    HalAudMsRef := ms;
    Exit;
  end;
  if ms <= HalAudMsRef then Exit;
  want := LongInt(ms - HalAudMsRef) * HAL_AUD_HZ div 1000;
  HalAudMsRef := ms;
  if want <= 0 then Exit;
  if want > HAL_AUD_MAXFILL then want := HAL_AUD_MAXFILL;
  while want > 0 do
  begin
    n := want;
    if n > HAL_AUD_BURST then n := HAL_AUD_BURST;
    HalSpeakerFill(@buf[0], n);
    SDL_QueueAudio(AudioDev, @buf[0], LongWord(n) * SizeOf(SmallInt));
    Inc(HalAudQueued, n);
    Dec(want, n);
  end;
end;

procedure HalSpeakerPortWrite(v: Byte);
begin
  { the samples owed under the gate/tone that is STILL in force (the switch has
    not moved yet) ... }
  HalAudioSync;
  HalSpeakerPort := v;
  HalSpeakerGateOn := (v and 3) = 3;
  if HalSpeakerGateOn then
  begin
    Inc(HalSpeakerGates);           { P3.3: the gate's own rising-edge count }
    if PitCh2Div > 0 then HalSpeakerFreq := HAL_PIT_HZ div PitCh2Div;
  end
  else
    HalSpeakerFreq := 0;
  { a fresh half period at every transition: the switch never leaves the cone
    mid-swing }
  HalSpkPhase := 0;
  HalSpkLevel := 1;
  { ... and the new state takes over from here }
  HalAudioSync;
end;

procedure HalPitWrite(port, val: Byte);
begin
  { the samples owed under the divisor that is still in force: the pitch of a
    note only changes at the $42 write that latches it (P8.1) }
  HalAudioSync;
  Inc(HalPitWrites_Total);
  if HalPitWrites_Total <= HAL_PITLOG then
  begin
    PitLogPort[HalPitWrites_Total - 1] := port;
    PitLogVal[HalPitWrites_Total - 1] := val;
  end;
  if port = $43 then
  begin
    PitCh2Mode := val;      { the target's $B6: channel 2, mode 3, lo then hi }
    PitCh2Bytes := 0;
  end
  else if port = $42 then
  begin
    if PitCh2Bytes = 0 then
    begin
      PitCh2Lo := val; PitCh2Bytes := 1;
    end
    else
    begin
      PitCh2Hi := val; PitCh2Bytes := 0;
      PitCh2Div := LongInt(PitCh2Lo) or (LongInt(PitCh2Hi) shl 8);
      if PitCh2Div = 0 then PitCh2Div := 65536;
      HalSpeakerFreq := HAL_PIT_HZ div PitCh2Div;
      { P8.1: no burst here - the tone's PITCH just changed, and it keeps sounding
        at the new one for as long as the game holds the gate on.  Nothing else to
        do: HalSpeakerFill reads these two registers on every sample. }
    end;
  end;
end;

function HalPitWriteCount: LongInt;
begin
  Result := HalPitWrites_Total;
end;

function HalPitLogPortAt(i: LongInt): Byte;
begin
  if (i >= 0) and (i < HAL_PITLOG) and (i < HalPitWrites_Total) then
    Result := PitLogPort[i] else Result := 0;
end;

function HalPitLogValAt(i: LongInt): Byte;
begin
  if (i >= 0) and (i < HAL_PITLOG) and (i < HalPitWrites_Total) then
    Result := PitLogVal[i] else Result := 0;
end;

procedure HalPitLogClearWrites;
begin
  HalPitWrites_Total := 0;
end;

procedure HalPitLogClear;
begin
  { the FULL clear: the log AND the register/byte-latch state.  Kept for callers
    that want a virgin chip (P8.1's replay uses HalPitLogClearWrites instead - the
    hardware's divisor register does not clear between ticks, and a model that
    resets it cannot sound a note that outlives its own reprogramming). }
  HalPitLogClearWrites;
  PitCh2Div := 0; PitCh2Bytes := 0; PitCh2Lo := 0; PitCh2Hi := 0;
end;

{ ---------------- P4.3: the DGROUP image + the trace writer ---------------- }

procedure HalDgCheck(ofs: LongInt; p: Pointer; len: LongInt);
begin
  Inc(HalDgChecks);
  if PtrUInt(p) <> PtrUInt(@HalDgroup[ofs]) then
  begin
    Inc(HalDgCheckFail);
    Writeln('vp_dg: PIN FAILED at 0x', IntToHex(ofs, 4), ' len ', len);
  end
  else
    Inc(HalDgModelled, len);
end;

procedure HalDgPut(ofs: LongInt; src: Pointer; n: LongInt);
begin
  if (n <= 0) or (ofs < 0) or (ofs + n > HAL_DGROUP_BYTES) then Exit;
  Move(src^, HalDgroup[ofs], n);
  { P4.4: a typed constant the loader places in the image is MODELLED bytes, so
    it counts exactly like a verified pin (dg_modelled + dg_unmodelled must
    account for the whole 48,000-B record). }
  Inc(HalDgModelled, n);
end;

procedure HalDgPutStrPadded(ofs: LongInt; src: Pointer; count, slot: LongInt);
var i, j, l: LongInt; b: PByte;
begin
  if (slot <= 0) or (count <= 0) or (ofs < 0) or
     (ofs + count * slot > HAL_DGROUP_BYTES) then Exit;
  for i := 0 to count - 1 do
  begin
    b := PByte(PtrUInt(src) + PtrUInt(i * slot));
    l := b^;
    if l > slot - 1 then l := slot - 1;
    HalDgroup[ofs + i * slot] := Byte(l);
    for j := 1 to slot - 1 do
      if j <= l then HalDgroup[ofs + i * slot + j] := (b + j)^
      else HalDgroup[ofs + i * slot + j] := 0;
  end;
  Inc(HalDgModelled, count * slot);
end;

const
  { the recorder's own DGROUP offsets for the two input latches (REC.PAS
    KeyHeldOfs/KeyLatchOfs = DRV.PAS's KeyHeld/KeyLatch, which P4.3 pins at the
    same addresses) — so the port's scripted input can use the recorder's OWN
    idiom instead of inventing one. }
  HAL_DG_KEYHELD  = $AD38;
  HAL_DG_KEYLATCH = $AE38;
  { PORT P5.0: the game's own tick counter, DRV.PAS:383, written by TimerISR and
    zeroed by Drv1ECE_TickReset at the start of every main-loop pass - the origin
    of the GAME FRAME address space the script's `g<N>` fields use. }
  HAL_DG_TICKCNT  = $AF3A;
  { PORT P5.0: the player's own cell, U1.PAS:125/126, pinned at the target's
    addresses (docs/DGROUP_MAP.tsv 0xA9DC/0xA9DE).  The WALK STEP servo reads
    them to decide when a step's move has happened (see TrServeStep). }
  HAL_DG_CHKY     = $A9DC;
  HAL_DG_CHKX     = $A9DE;
  HAL_STEP_STALL_MAX = 12;      { captures a pressed step may go unmoved }
  { PORT P7.10: the game's own `Level` word (U1.PAS:117, pinned at 0xA9CC).  The
    LEVEL STEP servo holds ENTER until this word changes - see TrServeLevel for why
    a plain latch/rel pair cannot do the job. }
  HAL_DG_LEVEL    = $A9CC;
  HAL_LVL_HOLD_MAX = 4;         { captures to hold a press before releasing }
  HAL_LVL_GAP_MAX  = 6;         { captures to wait before pressing again }
  HAL_LVL_RETRY_MAX = 200;      { re-presses before the servo gives up loudly }

type
  THalKeyEv = record
    Tick: LongInt; Mode: Byte; Sc, Asc: Byte;   { Mode: 0=bios 1=latch 2=rel
                                                   3=WALK STEP (servo)
                                                   4=RAW 8042 BYTE (P5.2) }
    Gf: Boolean;                                { P5.0: Tick is a GAME FRAME }
  end;

var
  TrF: File;
  TrBuf: array[0..HAL_TRACE_REC - 1] of Byte;
  TrHdr: array[0..HAL_TRACE_HDR - 1] of Byte;
  TrHPos: LongInt;
  TrKey: array[0..HAL_TRACE_KEYS - 1] of THalKeyEv;
  TrKeyN: LongInt;
  { P5.0 BUG FIXED (MEASURED 2026-10-15): ONE HINT PER FRAME SPACE.  With a
    single hint the two spaces were sequential in FILE order, so a script whose
    press train runs to the END of the run as absolute ticks could never reach
    its `g<N>` walk events: MEASURED - 845 events reported fired, ZERO movement
    key in DGROUP, the walk never happened, while the train's own Tab presses
    did land.  Keys are partitioned absolute-first at load (TrSortKeys), so the
    spaces are TrKey[0..TrKeyAbsN-1] and TrKey[TrKeyAbsN..TrKeyN-1] and each has
    its own hint.  Mirrors tools/oracle/REC.PAS (SortKeys + Tick). }
  TrKeyAbs: LongInt;          { next absolute-tick event to fire }
  TrKeyGf: LongInt;           { next game-frame event to fire }
  TrKeyAbsN: LongInt;         { how many of TrKey[] are absolute events }
  TrGfCount: LongInt;         { the port's own GAME FRAME counter }
  TrGfPrev: LongInt;          { the previous tick's TickCnt }
  TrNAbs, TrNGf: LongInt;     { events in each frame space }
  TrGfFirst, TrGfLast: LongInt;
  TrDropped: LongInt;         { script lines the table could not hold }

procedure TrHStr(const s: string);
var i: LongInt;
begin
  for i := 1 to Length(s) do
  begin
    if TrHPos >= HAL_TRACE_HDR - 2 then Exit;
    TrHdr[TrHPos] := Byte(s[i]);
    Inc(TrHPos);
  end;
  TrHdr[TrHPos] := 13; Inc(TrHPos);
  TrHdr[TrHPos] := 10; Inc(TrHPos);
end;

procedure TrHNum(const k: string; v: LongInt);
begin
  TrHStr(k + '=' + IntToStr(v));
end;

{ the input script: the SAME file format the oracle's REC.EXE reads (one event
  per line, `<mode> <tick> <scancode> [ascii]`, `;` comments — see
  tools/oracle/REC.PAS LoadKeys and tools/oracle/keys_f1bios.txt).  Firing is
  verbatim REC's rule: events fire on their recorded tick, BEFORE that tick's
  capture, and `rel` clears KeyLatch as well (REC's own documented caveat). }
procedure TrLoadKeys;
var f: Text; ln, mode, sig: string;
    ev: THalKeyEv; gf: Boolean;
    t0, t1, step, len, sc, asc, tk: LongInt;

  function Tok(var s: string): string;
  var p: LongInt;
  begin
    while (s <> '') and (s[1] = ' ') do Delete(s, 1, 1);
    p := Pos(' ', s);
    if p = 0 then begin Result := s; s := ''; end
    else begin Result := Copy(s, 1, p - 1); Delete(s, 1, p); end;
  end;
  function Num(const s: string): LongInt;
  begin Result := StrToIntDef(Trim(s), -1); end;
  { P5.0: a frame field of the form `g<N>` is a GAME FRAME, not a tick: the Nth
    time the game's own TickCnt (DRV.PAS:383 @ 0xAF3A) goes non-zero -> 0
    (DRV.Drv1ECE_TickReset), which is the instant a main-loop pass starts and
    P53/P18/P57 read the latches.  tools/oracle/REC.PAS implements the same
    rule, which is what makes one script mean the same thing on both runs
    (their tick indices differ by a step function - LOG p28/p31). }
  function NumGf(var s: string; var isGf: Boolean): LongInt;
  begin
    isGf := False;
    if (s <> '') and ((s[1] = 'g') or (s[1] = 'G')) then
    begin
      isGf := True;
      Delete(s, 1, 1);
    end;
    Result := Num(s);
  end;

  procedure AddEv(tick: LongInt; mode: Byte; sc: LongInt; asc: LongInt; isGf: Boolean);
  begin
    if TrKeyN >= HAL_TRACE_KEYS then begin Inc(TrDropped); Exit; end;
    ev.Tick := tick; ev.Mode := mode; ev.Gf := isGf;
    ev.Sc := Byte(sc and $FF); ev.Asc := Byte(asc and $FF);
    if asc < 0 then ev.Asc := 0;
    TrKey[TrKeyN] := ev;
    Inc(TrKeyN);
    if isGf then
    begin
      Inc(TrNGf);
      if (TrGfFirst = 0) or (tick < TrGfFirst) then TrGfFirst := tick;
      if tick > TrGfLast then TrGfLast := tick;
    end
    else Inc(TrNAbs);
  end;

begin
  TrKeyN := 0;
  TrNAbs := 0; TrNGf := 0; TrGfFirst := 0; TrGfLast := 0; TrDropped := 0;
  TrKeyAbs := 0; TrKeyGf := 0; TrKeyAbsN := 0;
  if HalTraceKeyFile = '' then Exit;
  {$I-}
  AssignFile(f, HalTraceKeyFile);
  Reset(f);
  {$I+}
  if IOResult <> 0 then
  begin
    Writeln('vp_trace: no keys file ', HalTraceKeyFile);
    Exit;
  end;
  while not EOF(f) do
  begin
    ReadLn(f, ln);
    ln := Trim(ln);
    if (ln = '') or (ln[1] = ';') or (ln[1] = '#') then Continue;
    mode := Tok(ln);
    if (mode = 'pulse') or (mode = 'P') then
    begin
      { P5.0 `pulse <from> <to> <step> <len> <sc>`: a CLOCK-INDEPENDENT press
        train, so a script does not have to know the tick index at which the
        level-intro card or the well-done panel waits (Drv1A94_WaitNoKey wants
        NOTHING held, Drv1A64_WaitAnyKey wants SOMETHING): the train's gaps and
        presses satisfy both whenever they are entered.  Mirrors REC.PAS. }
      t0 := Num(Tok(ln)); t1 := Num(Tok(ln)); step := Num(Tok(ln));
      len := Num(Tok(ln)); sc := Num(Tok(ln));
      if (t0 >= 0) and (t1 >= t0) and (step > 0) and (sc >= 0) then
      begin
        tk := t0;
        while (tk <= t1) do
        begin
          AddEv(tk, 1, sc, 0, False);
          AddEv(tk + len, 2, sc, 0, False);
          Inc(tk, step);
        end;
      end;
      Continue;
    end;
    if (mode <> 'bios') and (mode <> 'latch') and (mode <> 'rel')
       and (mode <> 'step') and (mode <> 'push') and (mode <> 'advance') then Continue;
    sig := Tok(ln);
    ev.Tick := NumGf(sig, gf);
    if ev.Tick < 0 then Continue;
    ev.Mode := 0;
    if mode = 'latch' then ev.Mode := 1
    else if mode = 'rel' then ev.Mode := 2
    { P5.0 WALK STEP: `step <gN> <sc>` - press at the step's game frame and
      hold until the player's own cell moves, then release (TrServeStep).  A
      press/release PAIR is a RACE: the pass polls the latches once per pass and
      the fire happens at a tick, so one step in 194 was read by no pass at all
      (MEASURED on the ORACLE, LOG p36).  Mirrors tools/oracle/REC.PAS. }
    { P5.2 HUMAN PATH: `push <tick|gN> <8042 byte>` hands the HAL's keyboard
      queue EXACTLY the byte SDL's own key handler pushes (`HalKbdPush(dsc)` on a
      make, `HalKbdPush(dsc or $80)` on a break), so a gate can drive the port
      through the path a human hand uses - the ring, HalKbdService and the
      game's own INT 9 ISR - instead of writing KeyHeld/KeyLatch in DGROUP the
      way `latch`/`rel` do (which skips the ISR entirely).  NOTE the shape: it is
      one more arm of the SAME if-chain, so it must sit BEFORE the chain's
      terminating statement - a comment between `... := 3;` and `else` would
      leave a dangling `else`. }
    else if mode = 'step' then ev.Mode := 3
    { P7.10 LEVEL STEP: `advance <gN> <sc>` - press at the game frame and hold,
      releasing and re-pressing, until the game's own `Level` word changes
      (TrServeLevel).  Mirrors tools/oracle/REC.PAS's mode 5. }
    else if mode = 'advance' then ev.Mode := 5
    else if mode = 'push' then ev.Mode := 4;
    { P5.0 FIX (p34): read the scancode and the ascii into LOCALS, in STATEMENT
      order.  The p33 form was one call, `AddEv(ev.Tick, ev.Mode, Num(Tok(ln)),
      Num(Tok(ln)), gf)`, and FPC evaluates a call's arguments RIGHT-TO-LEFT
      (MEASURED with a probe, LOG p34: `Add(N,N)` with a counter returns
      a=58 b=57) — so the token read FIRST (the scancode) landed in the ASCII
      parameter and the ascii in the scancode.  Every scripted event was then
      delivered with the pair reversed: `bios 90 59 0` (F1, an EXTENDED key =
      ascii 0 + scancode 59) became ascii 59 + scancode 0, so the BIOS never
      pushed the (0, sc) pair the game's `int 16h`/`int 21h` reads need and the
      port never got past the boot key waits (MEASURED: its KbdFlag stayed 0 for
      200 ticks, i.e. Drv200E_Init never ran, while the p32 binary reached it at
      frame 91 — see the clock regression this closed). }
    sc := Num(Tok(ln));
    asc := Num(Tok(ln));
    AddEv(ev.Tick, ev.Mode, sc, asc, gf);
  end;
  CloseFile(f);
end;

{ P5.0 (MEASURED): partition TrKey[] into [0..TrKeyAbsN-1] = absolute-tick events
  and [TrKeyAbsN..TrKeyN-1] = game-frame events, preserving the order INSIDE each
  space (the rule is `Tick <= now`, so at one instant a release must stay before
  the press that follows it - the generator emits rel-before-latch for exactly
  that reason), then insertion-sort each space by Tick.  Both parts are no-ops for
  a script tools/play_script.py generated (absolute lines first, each space
  tick-ordered) and make the two-hint rule safe for a hand-written one.  Mirrors
  tools/oracle/REC.PAS SortKeys. }
procedure TrSortKeys;
var i, j, n: LongInt; t: THalKeyEv;
  procedure Ins(a, b: LongInt);
  var k, l: LongInt; v: THalKeyEv;
  begin
    if b <= a then Exit;
    for l := a + 1 to b do
    begin
      v := TrKey[l];
      k := l;
      while (k > a) and (TrKey[k-1].Tick > v.Tick) do
      begin
        TrKey[k] := TrKey[k-1];
        Dec(k);
      end;
      TrKey[k] := v;
    end;
  end;
begin
  n := 0;
  for i := 0 to TrKeyN - 1 do
    if not TrKey[i].Gf then
    begin
      if i <> n then
      begin
        t := TrKey[i]; TrKey[i] := TrKey[n]; TrKey[n] := t;
      end;
      Inc(n);
    end;
  TrKeyAbsN := n;
  if TrKeyAbsN >= 2 then Ins(0, TrKeyAbsN - 1);
  if (TrKeyN - TrKeyAbsN) >= 2 then Ins(TrKeyAbsN, TrKeyN - 1);
  Writeln('vp_trace: script sorted - abs=', TrKeyAbsN, ' gf=', TrKeyN - TrKeyAbsN);
end;

var
  { P5.0: the walk-step servo's own state (see TrServeStep). }
  TrStepPend: Boolean;
  TrStepSc: Byte;
  TrStepX, TrStepY: LongInt;
  TrStepStall, TrStepFired, TrStepDone, TrStepStalls: LongInt;
  { P7.10: the level-advance servo's state (see TrServeLevel). }
  TrLvlPend: Boolean;
  TrLvlSc: Byte;
  TrLvl0: LongInt;
  TrLvlPhase: Byte;
  TrLvlT, TrLvlFired, TrLvlDone, TrLvlRetries, TrLvlStalls: LongInt;

function TrLvlCur: LongInt;
begin
  TrLvlCur := HalDgroup[HAL_DG_LEVEL] or (LongInt(HalDgroup[HAL_DG_LEVEL + 1]) shl 8);
end;

procedure TrLvlPress(sc: Byte);
begin
  if TrLvlPend then Exit;
  HalDgroup[HAL_DG_KEYHELD + sc] := 1;
  HalDgroup[HAL_DG_KEYLATCH + sc] := 1;
  TrLvlPend := True;
  TrLvlSc := sc;
  TrLvl0 := TrLvlCur;
  TrLvlPhase := 0;
  TrLvlT := 0;
  TrLvlRetries := 0;
  Inc(TrLvlFired);
  if TrLvlFired <= 8 then
    Writeln('vp_trace: advance fired at gf=', TrGfCount);
end;

{ The LEVEL ADVANCE servo (QUEUE P7.10), polled once per trace tick next to the
  walk's.  The play loop's cheat arm (VALLEY.PAS:2531) is
      if Drv19EA_KeyHeldOrLatched($1C) <> 0 then Drv1A4A_WaitRelease($1C); Inc(Level);
  so the pass BLOCKS until the key is RELEASED and only then advances: waiting for
  the level to change before releasing would deadlock.  Phase 0 holds the press for
  HAL_LVL_HOLD_MAX captures (enough for the pass to reach the arm and block), then
  releases - the release is what lets `Inc(Level)` run.  Phase 1 waits and, if the
  level still has not changed (the press landed while the loop was inside a death
  sequence or a panel - MEASURED, that is what cost 4 of 31 levels with a timed
  release), PRESSES AGAIN, up to HAL_LVL_RETRY_MAX times. }
procedure TrServeLevel;
begin
  if not TrLvlPend then Exit;
  Inc(TrLvlT);
  if TrLvlCur <> TrLvl0 then
  begin
    HalDgroup[HAL_DG_KEYHELD + TrLvlSc] := 0;
    HalDgroup[HAL_DG_KEYLATCH + TrLvlSc] := 0;
    TrLvlPend := False;
    Inc(TrLvlDone);
    Exit;
  end;
  if TrLvlPhase = 0 then
  begin
    if TrLvlT >= HAL_LVL_HOLD_MAX then
    begin
      HalDgroup[HAL_DG_KEYHELD + TrLvlSc] := 0;
      HalDgroup[HAL_DG_KEYLATCH + TrLvlSc] := 0;
      TrLvlPhase := 1;
      TrLvlT := 0;
    end;
  end
  else if TrLvlT >= HAL_LVL_GAP_MAX then
  begin
    if TrLvlRetries >= HAL_LVL_RETRY_MAX then
    begin
      TrLvlPend := False;
      Inc(TrLvlStalls);
      Writeln('vp_trace: advance STALLED (level never changed) - released');
    end
    else
    begin
      Inc(TrLvlRetries);
      HalDgroup[HAL_DG_KEYHELD + TrLvlSc] := 1;
      HalDgroup[HAL_DG_KEYLATCH + TrLvlSc] := 1;
      TrLvlPhase := 0;
      TrLvlT := 0;
    end;
  end;
end;

procedure TrStepPress(sc: Byte);
begin
  if TrStepPend then Exit;
  HalDgroup[HAL_DG_KEYHELD + sc] := 1;
  HalDgroup[HAL_DG_KEYLATCH + sc] := 1;
  TrStepPend := True;
  TrStepSc := sc;
  TrStepX := HalDgroup[HAL_DG_CHKX] or (LongInt(HalDgroup[HAL_DG_CHKX + 1]) shl 8);
  TrStepY := HalDgroup[HAL_DG_CHKY] or (LongInt(HalDgroup[HAL_DG_CHKY + 1]) shl 8);
  TrStepStall := 0;
  Inc(TrStepFired);
  if TrStepFired <= 8 then
    Writeln('vp_trace: step fired at gf=', TrGfCount);
end;

{ The servo, polled once per trace tick (before the dump, like REC's ServeStep):
  hold the key until the player's own cell moves, then release at that capture -
  the release always lands before the next main-loop pass polls, so one step is
  exactly one cell whatever the phase of the fire point inside the pass. }
procedure TrServeStep;
var cx, cy: LongInt;
begin
  if not TrStepPend then Exit;
  cx := HalDgroup[HAL_DG_CHKX] or (LongInt(HalDgroup[HAL_DG_CHKX + 1]) shl 8);
  cy := HalDgroup[HAL_DG_CHKY] or (LongInt(HalDgroup[HAL_DG_CHKY + 1]) shl 8);
  if (cx <> TrStepX) or (cy <> TrStepY) then
  begin
    HalDgroup[HAL_DG_KEYHELD + TrStepSc] := 0;
    HalDgroup[HAL_DG_KEYLATCH + TrStepSc] := 0;
    TrStepPend := False;
    Inc(TrStepDone);
  end
  else
  begin
    Inc(TrStepStall);
    if TrStepStall >= HAL_STEP_STALL_MAX then
    begin
      HalDgroup[HAL_DG_KEYHELD + TrStepSc] := 0;
      HalDgroup[HAL_DG_KEYLATCH + TrStepSc] := 0;
      TrStepPend := False;
      Inc(TrStepStalls);
      Writeln('vp_trace: step STALLED (no move) - released');
    end;
  end;
end;

procedure TrFireKeys(tick: LongInt);
var ev: THalKeyEv; done: Boolean;
begin
  { P5.0: ONE HINT PER SPACE - the two are independent address spaces and must not
    gate each other (see the TrKeyAbs/TrKeyGf declaration). }
  done := False;
  while (not done) and (TrKeyAbs < TrKeyAbsN) do
  begin
    ev := TrKey[TrKeyAbs];
    if ev.Tick <= tick then
    begin
      case ev.Mode of
        0: HalBiosPushRaw(ev.Asc, ev.Sc);
        3: TrStepPress(ev.Sc);
        5: TrLvlPress(ev.Sc);         { P7.10: the level-advance servo, BOTH spaces
                                        (REC.PAS's FireKey handles mode 5 for either
                                        one; the game-frame space is the one the
                                        generator uses, this arm keeps the two
                                        implementations symmetric) }
        4: HalKbdPush(ev.Sc);         { P5.2: SDL's own make/break byte }
        1: begin
             HalDgroup[HAL_DG_KEYHELD + ev.Sc] := 1;
             HalDgroup[HAL_DG_KEYLATCH + ev.Sc] := 1;
           end;
        2: begin
             HalDgroup[HAL_DG_KEYHELD + ev.Sc] := 0;
             HalDgroup[HAL_DG_KEYLATCH + ev.Sc] := 0;
           end;
      end;
      Inc(HalTraceEvents);
      Inc(TrKeyAbs);
    end
    else done := True;
  end;
  done := False;
  while (not done) and (TrKeyAbsN + TrKeyGf < TrKeyN) do
  begin
    ev := TrKey[TrKeyAbsN + TrKeyGf];
    { P5.0/P7.10: the walk and the level advance are SERIAL - a step whose move has
      not happened yet (or an advance whose level has not changed yet) blocks the
      next game-frame event, so two servos can never overlap into one pass. }
    if ((ev.Mode = 3) and TrStepPend) or ((ev.Mode = 5) and TrLvlPend) then
      done := True
    else if ev.Tick <= TrGfCount then
    begin
      case ev.Mode of
        0: HalBiosPushRaw(ev.Asc, ev.Sc);
        4: HalKbdPush(ev.Sc);         { P5.2: SDL's own make/break byte }
        1: begin
             HalDgroup[HAL_DG_KEYHELD + ev.Sc] := 1;
             HalDgroup[HAL_DG_KEYLATCH + ev.Sc] := 1;
           end;
        2: begin
             HalDgroup[HAL_DG_KEYHELD + ev.Sc] := 0;
             HalDgroup[HAL_DG_KEYLATCH + ev.Sc] := 0;
           end;
        3: TrStepPress(ev.Sc);
        5: TrLvlPress(ev.Sc);
      end;
      Inc(HalTraceEvents);
      Inc(TrKeyGf);
    end
    else done := True;
  end;
  { the servo is served once per tick, before the capture }
  TrServeStep;
  TrServeLevel;
end;

{ P5.0: the GAME FRAME clock for the port: the SAME rule REC.PAS applies to the
  ORIGINAL's DGROUP.  The port's TickCnt is the target's own global, pinned at
  DS:0xAF3A (tools/pin_dgroup.py), and `HalTraceTick` runs where the original's
  INT 1Ch ran, so counting its non-zero -> 0 transitions counts the game's own
  main-loop passes on both sides.  MEASURED asymmetry (LOG p32): the port's pass
  costs exactly 2 ticks (the spec's Drv1EDF_WaitTicks(0,2)) while the ORIGINAL's
  costs 3..5, so a tick-indexed script cannot address the same game moment on
  both runs - a game frame can. }
procedure TrGameFrame;
var tc: LongInt;
begin
  tc := HalDgroup[HAL_DG_TICKCNT] or (LongInt(HalDgroup[HAL_DG_TICKCNT + 1]) shl 8);
  if (TrGfPrev > 0) and (tc = 0) then Inc(TrGfCount);
  TrGfPrev := tc;
end;

procedure TrWriteHeader;
var i: LongInt; s: string;
begin
  FillChar(TrHdr, HAL_TRACE_HDR, 0);
  TrHPos := 0;
  TrHStr('#VPTRACE 1');
  TrHStr('tool=valley-port pas/hal_sdl.pas (the PORT''s own writer, P4.3)');
  TrHStr('source=the port''s own tick: HalTickService, where the original''s INT 1Ch ran');
  TrHStr('tick_hz=18.2065');
  TrHStr('frame_ticks=2');
  TrHStr('note=one record per ported BIOS tick; the game waits 2 ticks per frame');
  TrHStr('game_dgroup=native (HalDgroup, DS offsets are the target''s own)');
  TrHStr('dgroup_check=HalDgCheck pins (dg_pin / dg_fail)');
  TrHStr('record_bytes=' + IntToStr(HAL_TRACE_REC));
  TrHStr('header_bytes=' + IntToStr(HAL_TRACE_HDR));
  TrHStr('region_layout=dgroup 0x00000; then plane 0..3: page0 then page1');
  TrHStr('region 0: name=dgroup base=native off=0x0 len=0x0C000 file_off=0x00000');
  for i := 0 to 3 do
  begin
    TrHStr('region name=video plane=' + Chr(Ord('0') + i) + ' page=0 a000=0x0000 len=0x02000');
    TrHStr('region name=video plane=' + Chr(Ord('0') + i) + ' page=1 a000=0x2000 len=0x02000');
  end;
  TrHNum('dg_pin', HalDgChecks);
  TrHNum('dg_fail', HalDgCheckFail);
  TrHNum('dg_modelled', HalDgModelled);
  TrHNum('dg_unmodelled', HalDgUnmodelled);
  TrHNum('dg_image_bytes', HAL_DGROUP_BYTES);
  TrHStr('dg_map=docs/DGROUP_MAP.tsv (offset/len/object/class, generated by tools/pin_dgroup.py)');
  TrHNum('win_fallbacks', HalWinFallbacks);
  TrHNum('far_unresolved', HalFarUnresolved);
  TrHNum('frames_requested', HalTraceWant);
  if HalTraceKeyFile <> '' then
    TrHStr('inject_file=' + HalTraceKeyFile + ' events=' + IntToStr(TrKeyN));
  { P5.0: the same four lines REC.PAS emits (its HInit block), so a gate can read
    the script's shape out of EITHER container: how many events live in each frame
    space, and the g<N> span they fire over. }
  TrHNum('inject_abs', TrNAbs);
  TrHNum('inject_gf', TrNGf);
  if TrNGf > 0 then
    TrHStr('inject_gf_span=' + IntToStr(TrGfFirst) + ':' + IntToStr(TrGfLast));
  TrHNum('inject_dropped', TrDropped);
  { P5.2: the HUMAN PATH's counters live in the header too, because the trace is
    the only artifact the run leaves (the recorder closes it) and a gate must be
    able to prove the queue never dropped a byte and that the ISR was reached. }
  TrHNum('kbd_pushes', HalKbdPushes);
  TrHNum('kbd_stalls', HalKbdStalls);
  TrHNum('kbd_acks', HalKbdAcks);
  { P5.0: the echo is CAPPED (REC.PAS EchoMax): ~2 events per walked cell cannot
    fit this 2,048-B header.  The authoritative copy is the file above. }
  s := '';
  for i := 0 to TrKeyN - 1 do
  begin
    if i >= HAL_TRACE_ECHOMAX then
    begin
      TrHStr('inject_ev_more=' + IntToStr(TrKeyN - HAL_TRACE_ECHOMAX) + ' (see inject_file)');
      Break;
    end;
    s := s + IntToStr(TrKey[i].Tick) + ':' + IntToStr(TrKey[i].Mode) + ':'
         + IntToStr(TrKey[i].Sc) + ':' + IntToStr(TrKey[i].Asc) + ',';
    if Length(s) > 200 then begin TrHStr('inject_ev=' + s); s := ''; end;
  end;
  if s <> '' then TrHStr('inject_ev=' + s);
  TrHStr('#END');
  BlockWrite(TrF, TrHdr, HAL_TRACE_HDR);
end;

procedure HalTraceSetup;
var s: string; i: LongInt;
begin
  HalTraceArmed := False;
  HalTraceWrote := 0;
  HalTraceEvents := 0;
  HalTraceWant := 0;
  TrKeyAbs := 0; TrKeyGf := 0;
  TrGfCount := 0;
  TrGfPrev := 0;
  HalTracePath := GetEnvironmentVariable('VP_TRACE_OUT');
  s := GetEnvironmentVariable('VP_TRACE_FRAMES');
  if s <> '' then HalTraceWant := StrToIntDef(s, 0);
  HalTraceKeyFile := GetEnvironmentVariable('VP_TRACE_KEYS');
  { the port's own options are SINGLE-argument `--k=v` forms so the spec's own
    positional ParamStr(1..3) (`fast`/`cheat`/`edit`) keep their places }
  for i := 1 to ParamCount do
  begin
    s := ParamStr(i);
    if Pos('--trace-out=', s) = 1 then HalTracePath := Copy(s, 13, 255)
    else if Pos('--frames=', s) = 1 then HalTraceWant := StrToIntDef(Copy(s, 10, 255), 0)
    else if Pos('--keys=', s) = 1 then HalTraceKeyFile := Copy(s, 8, 255);
  end;
  if HalTracePath = '' then Exit;
  AssignFile(TrF, HalTracePath);
  {$I-} Rewrite(TrF, 1); {$I+}
  if IOResult <> 0 then
  begin
    Writeln('vp_trace: cannot write ', HalTracePath);
    Flush(Output);
    Halt(2);
  end;
  HalTraceArmed := True;
  TrLoadKeys;
  TrSortKeys;                 { P5.0: absolute-first + tick order per space }
  TrWriteHeader;
  { the deterministic clock: the tick cadence must follow the GAME's own waits,
    not how fast the host happens to run (hal_sdl's FreeRun mode) }
  HalTimerFreeRun(True);
  Writeln('vp_trace: RECORDING ', HalTraceWant, ' tick(s) -> ', HalTracePath,
          '  (', TrKeyN, ' scripted input event(s), deterministic tick clock)');
  Flush(Output);
end;

procedure HalTraceTick;
var ofs: LongInt; p, q: LongInt;
begin
  if not HalTraceArmed then Exit;
  { P5.0: count the game's own frames BEFORE firing, so a `g<N>` event lands in
    the pass that owns that frame (see TrGameFrame) }
  TrGameFrame;
  TrFireKeys(HalTraceWrote);
  Move(HalDgroup, TrBuf[0], HAL_TRACE_DG);
  ofs := HAL_TRACE_DG;
  { PORT P4.2 (p25): the recorder reads the A000 WINDOW, so what it captures is
    the window's behaviour, not the plane array behind it.  In a TEXT mode the
    window is unmapped and every read returns open bus $FF — MEASURED on the
    ORIGINAL at f11..f25 (all 8 pages, 65,536 B of $FF, LOG p24).  In a graphics
    mode the window IS the plane memory, which is what the copy below models. }
  for p := 0 to 3 do
    for q := 0 to 1 do
    begin
      if HalVideoTextMode then
        FillChar(TrBuf[ofs], HAL_TRACE_PAGE, $FF)
      else
        Move(HalPlanes[p][q * HAL_TRACE_PAGE], TrBuf[ofs], HAL_TRACE_PAGE);
      Inc(ofs, HAL_TRACE_PAGE);
    end;
  BlockWrite(TrF, TrBuf, HAL_TRACE_REC);
  Inc(HalTraceWrote);
  if (HalTraceWant > 0) and (HalTraceWrote >= HalTraceWant) then
    HalTraceFinish('tick limit reached');
end;

procedure HalTraceFinish(const why: string);
var i, n: LongInt;
begin
  if not HalTraceArmed then Exit;
  HalTraceArmed := False;
  for i := 0 to 63 do TrHdr[i] := 32;
  TrHdr[0] := Ord('V'); TrHdr[1] := Ord('P'); TrHdr[2] := Ord('E');
  TrHdr[3] := Ord('N'); TrHdr[4] := Ord('D'); TrHdr[5] := Ord(' ');
  BlockWrite(TrF, TrHdr, 64);
  CloseFile(TrF);
  Writeln('vp_trace: wrote ', HalTraceWrote, ' record(s) + VPEND (', why, '); ',
          HalTraceEvents, ' event(s) fired');
  { P5.0: the walk servo's own account, exactly what REC.PAS writes into its
    durable C:\REC.LOG (`steps fired=/done=/stalled=`), so the P5.0 gate can
    require the same contract on BOTH sides of the reference pair. }
  Writeln('vp_trace: steps fired=', TrStepFired, ' done=', TrStepDone,
          ' stalled=', TrStepStalls);
  { P7.10: the level-advance servo's account - `done` is the number of advances the
    game's own `Level` word confirmed, `retries` the re-presses a death sequence or a
    panel forced, `stalled` the servos that ran out of retries. }
  Writeln('vp_trace: advances fired=', TrLvlFired, ' done=', TrLvlDone,
          ' retries=', TrLvlRetries, ' stalled=', TrLvlStalls);
  { P5.2: the human path's own account.  `held_end` is the number of KeyHeld
    bytes still non-zero when the run ended - a key stuck held is exactly the
    "the miner freezes in place" report (the game sees an opposite direction held
    for ever after a dropped BREAK code). }
  n := 0;
  for i := 0 to $7F do
    if HalDgroup[HAL_DG_KEYHELD + i] <> 0 then Inc(n);
  Writeln('vp_kbd: pushes=', HalKbdPushes, ' stalls=', HalKbdStalls,
          ' acks=', HalKbdAcks, ' held_end=', n);
  HalScrReport;
  Flush(Output);
  { PORT P4.2 (p25): exit through the C runtime's _exit, NOT through Halt.  The
    trace is already complete on disk here (CloseFile above), and Halt runs the
    exit procedures — SDL's teardown — which on this box never returns once the
    game has opened the SDL audio device: measured with strace, the process sits
    in the dummy driver's event/audio thread loop and a 400-tick keyed run that
    writes its last record in under a second still had to be SIGKILLed 90 s
    later.  A harness must not depend on that teardown, so the trace path leaves
    the process immediately; nothing after this point can influence the file. }
  HalExitNow(0);
end;

{ PORT P5.1: THE GAME'S OWN EXIT PATH.  `HalTraceFinish` above runs only when the
  tick limit is reached (and leaves the process through `_exit(0)`), so a run that
  ends the way `P79_MenuDispatcher`'s ESC branch ends it — the PROGRAM terminating —
  left its trace file with NO 64-B `VPEND` trailer at all (MEASURED: the ESC run's
  file is 2,048 + 91 x 114,688 B exactly), which `tools/vp_trace.py` then refuses to
  read as a trace.  This finalization writes the trailer and closes the file when the
  program exits by any OTHER path.  It makes no SDL call, writes nothing but the
  trailer and does not exit: the exit procedures are already running. }
initialization
  { the original's own window: 20x10 tiles of 16 px.  HalUpdateMapRows raises (and lowers) it
    per present when --overscan is on, so this is the value every non-overscan run uses. }
  HalMapRows := 10;
  HalMapCols := 20;
  { the mod's addressing OFF: the original's page stride, no HUD layer, the HUD text at the
    original's own row 10*16+12 = $AC (docs/EXTVIEW.md) }
  HalPageBytes := HAL_PAGE_BYTES;
  HalHudLayerOn := False;
  HalHudTarget := False;
  HalHudTextRow := 10 * 16 + 12;
  { QUEUE G1/G2 (round g1): the panel's own x offset (0 = the original's own band) and the name of
    the routine that owns the picture (empty until a claim names one -- the front-end screens that
    only clear HalBanner name themselves through HalOwnerClaim). }
  HalHudXOff := 0;
  HalScreenOwner := '';
finalization
  if HalTraceArmed then
  begin
    HalTraceArmed := False;
    for i := 0 to 63 do TrHdr[i] := 32;
    TrHdr[0] := Ord('V'); TrHdr[1] := Ord('P'); TrHdr[2] := Ord('E');
    TrHdr[3] := Ord('N'); TrHdr[4] := Ord('D'); TrHdr[5] := Ord(' ');
    BlockWrite(TrF, TrHdr, 64);
    CloseFile(TrF);
    Writeln('vp_trace: wrote ', HalTraceWrote, ' record(s) + VPEND (program exit)');
    HalScrReport;
    Flush(Output);
  end;

end.

