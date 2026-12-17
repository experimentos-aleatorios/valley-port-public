unit U1;
{$S+,X+,I+}
{$F+}
{ U1 bank segment: target U1:0000 len 0x7d30 = 36 B pointer thunk + 12 B body-init
  + 32000 B payload (a BINOBJ external CODE segment appended after the unit code,
  p70 mechanism); the thunk materialises @U1Data. }

{ p101 (2026-10-13) BSS RE-LAYOUT: the var section below is now in the target's
  ADDRESS order with the target's own sizes, so every DS offset emitted by the
  compiler is the target's.  Measured anchors (host-side, target bytes):
    VecTab 0x0A9C (p3 add di,0E9C / mov di,0E9C) .. SprTab 0x0E9C (p3 DS:0E9C
    pushes) .. RowBackup 0x12AC (p3 DS:12AC/12FC) .. GlyphPtrTab 0x130C ..
    FontTab 0x14DC .. FontBase0/1+GlyphPtrA/B 0x1504..0x1510 (six words, one
    ref each) .. FastFlag/CheatFlag 0x1510/11 .. ByteTab 0x1512 (p80 push pairs)
    .. DumpTab 0x1912 (dst 1922/1932/1942/1952/1962/1972, stride 16) ..
    Zahlen 0x1B52 .. DisplayMap 0x1F52 .. TrailMap 0x2352 .. LevelSlot 0x2752
    (p5 `81 C7 52 27`, +0x8000 = Prozent 0x0A752) .. Prozent 0x0A752
    (`mov word [a752],0x63`) .. ConstA 0xA754 .. SavedA/AuxA756 0xA756
    (`mov word [a756],3`) .. ConstB 0xA758 .. SavedB/AuxA75A 0xA75A ..
    SoundFlag 0xA75C (`mov byte [a75c],1`) .. BagWords 0xA75E (P01 FillBag
    `mov [di-0x58a2],ax` with di=i*2, i=0..100) .. BagIdx 0xA828 (`cmp word
    [a828],0x64`) .. TogA82A 0xA82A .. TileFlag 0xA82C / TileCost 0xA892 /
    FlagA8F8 0xA8F8 / FlagA95E 0xA95E -- the four 102-byte tables are pinned by
    the TARGET's own clear loop at main 0x523b..0x5256 (`mov byte [di-0x57d4/
    -0x576e/-0x5708/-0x56a2],0` for i=0..0x64) -- .. Score 0xA9C4 (A9C4/A9C6
    long inc pair) .. Level 0xA9CC (`mul word [a9cc]`, `cmp word [a9cc],0x1f`)
    .. SubLevel 0xA9CE (cwtd @0EEB + `cmp word [a9ce],3`) .. Tick 0xA9D2 ..
    DeathFlag 0xA9D4 (24x `mov word [a9d4],1`) .. StatusBits 0xA9D6 ..
    Freeze 0xA9D8 (`cmp word [a9d8],1`) .. AnimCode 0xA9DA (28x C7) ..
    CheckpointX/Y 0xA9DC/DE .. Checkpoint2X/2Y 0xA9E0/E2 .. FlagE8 0xA9E8 ..
    TntFlag 0xA9EA (`inc word [a9ea]`) .. BombeFlag 0xA9EC .. LiveX/Y 0xA9EE/F0
    .. AuxA9F2 0xA9F2 (`mov word [a9f2],0x17`) .. FileIdxA9F4 0xA9F4 ..
    AuxA9F6 0xA9F6 (`mov word [a9f6],1/2/3`) .. CursorX/Y 0xA9FC/FE (240 refs,
    y*32+x shape) .. TmpAA00 0xAA00 + ScreenPtr 0xAA02/0xAA04 (`mov
    ds:0xaa00,al`, `les di,DWORD PTR ds:0xaa02`, `push [aa02]/[aa04]`) --
    p113: these three are DRV's OWN front (DRV refs @0xAA02 in its install and
    shutdown procs and only `uses Dos`), so they live in DRV.PAS; their
    addresses are unchanged because they were this unit's LAST vars.
  SEVEN unreferenced 2-byte slots sit between the named scalars (0xA9C8/0xA9CA,
  0xA9D0, 0xA9E4/0xA9E6, 0xA9F8/0xA9FA): an independent scan of the WHOLE image
  finds ZERO little-endian occurrences of those addresses while every named
  neighbour has 7..128 -- they are real zero-init storage (the ladder only
  closes with them) whose identifiers are not recovered; they are declared as
  Aux* placeholders so the following addresses land exactly.  OPEN. }
interface
uses DRV, hal_sdl;   { p81: TPtrWords + Hiscore* are DRV's (p80 item 4);
  P4.3: HalDgroup - every global below is pinned at the TARGET's DS offset }
const
  { DGROUP+0x02 (p72): a TYPED CONSTANT, not a var. }
  LevelNames: array[0..31] of String[10] = (
    'RESET','NOVICE','AMATEUR','PROF','MAGMA','GONSO','SOFTI','MAIN',
    'NIL','NEWYORK','CHESS','EINSTEIN','CASTLE','TUNNEL','NOPE','BONUS',
    'DUESI','ZZXX','ANALOG','SCRIMP','SKARAMANGA','BLACK','EASY','TOBI',
    'RADIO','SUPERIOR','REMS','INTERRUPT','PFLEUING','OBELI','NIRVA','PANTE'
    );
  SelTab0162: array[0..$23] of Byte = (
    $00,$01,$02,$03,$04,$2C,$06,$07,$08,$0F,$10,$19,$1A,$11,$1B,$1E,
    $1F,$20,$21,$23,$22,$24,$25,$26,$28,$2A,$29,$05,$2D,$2E,$2F,$34,
    $35,$30,$36,$09);
type
  { ---- PORT P6.5b (p50): the TARGET's own 16-B RECORD layout ----------------
    A DOS `Pointer` is a 4-byte seg:ofs pair, so both of these records are
    4 + 12 = 16 B and the ARRAY stride is the target's own 16 (TP6 emits a plain
    16-byte copy at P81_AllocBuild's six `DumpTabRow[n] := ByteTabRow[m]` sites
    -- System:0x09F6, the non-overlap-aware RTL copy).  FPC's default record
    alignment made `Pointer` 8 B and the stride 20, which is why both tables
    used to be published unmodelled (they could not hold the target's bytes).
    The pair halves are named O (offset) / S (segment) and every reader resolves
    them through `HalFarPtr`, exactly like `TPtrWords` elsewhere. }
  TGlyphSlot = packed record O, S: Word; R: array[0..5] of Word; end;
  TDumpRec = packed record O, S: Word; F: array[0..11] of Byte; end;
  { ---- p149 (2026-10-14): named row types for the plain-copy assignments.
    TP 6.0 routes a Move() call to the overlap-safe RTL copy (System:0x1128)
    but a STRUCTURED ASSIGNMENT to the plain one (System:0x09F6); the target
    uses the plain copy at all 17 contended sites, so the original source
    wrote assignments.  Each view is an `absolute` overlay: 0 DGROUP bytes. }
  T16 = array[0..15] of Byte;
  T1024 = array[0..1023] of Byte;
  TGrid = array[0..31,0..31] of Byte;
var
  { ---- BSS in target address order (p100/p101) ---- }
  VecTab: array[0..255] of Pointer;                 { 0x0A9C }
  SprTab: array[0..519] of Word absolute HalDgroup[$0E9C];                    { 0x0E9C .. 0x12AC }
  SprTabB: array[0..1039] of Byte absolute SprTab;  { idx3b byte view }
  WTab: array[0..63,0..7] of Word absolute SprTab;  { idx3a overlay }
  SrcTab: array[0..60,0..3] of TPtrWords absolute SprTab; { P6.5: the TARGET's own
     form restored -- 61x4 = 244 x 4-B seg:ofs pairs = 976 B of SprTab's 1040.
     (P4.3 had healed this into 8-B host storage because a Pointer is 8 bytes
     here; that made it 1952 B and un-comparable.  The pairs are now read
     through HalFarPtr, exactly as DRV's ScreenWS.S/.O call sites do, and the
     game's own producer fills them: P04_InitSpriteTables -> D0988_BumpAlloc
     writes the U6 bank's seg:ofs into each entry.) }
  RowBackup: array[0..95] of Byte absolute HalDgroup[$12AC];                  { 0x12AC ex-G1-Tmp12 }
  SprTabRow: array[0..64] of T16 absolute SprTab;   { p149: 65 x 16 == 1040 B }
  RowBackupRow: array[0..5] of T16 absolute RowBackup; { p149: 6 x 16 == 96 B }
  GlyphPtrTab: array[0..28] of TGlyphSlot absolute HalDgroup[$130C]; { 0x130C 29 x 16 B;
     PORT P6.5b: PINNED in the image.  MEASURED all-zero on the ORIGINAL for every
     frame of the p37 play reference (f100/f400/f800 + both endpoints) -- nothing in
     the game ever writes it -- so pinning it also makes it COMPARED, no mask. }
  FontTab: array[0..19] of Word absolute HalDgroup[$14DC];                    { 0x14DC 40 B }
  FontTabB: array[0..39] of Byte absolute FontTab;  { idx6a }
  FontLong: array[0..9] of Longint absolute FontTab; { idx6b }
  FontBase0: Word absolute HalDgroup[$1504];                       { 0x1504/06 }
  FontBase1: Word absolute HalDgroup[$1506];  { 0x1506 }
  GlyphPtrA: TPtrWords absolute HalDgroup[$1508];   { 0x1508/0A; PORT P6.5b: the
     target's own 4-B far pair.  FILLED by P04_InitSpriteTables' own
     `P03_ViewportInit(Addr(GlyphPtrA))` (D0988_BumpAlloc writes offset then
     segment) and READ by P77_Unit25AD_Wrap's `D08CD_GlyphBlit(..., GlyphPtrA)`
     through HalFarPtr. }
  GlyphPtrB: TPtrWords absolute HalDgroup[$150C];   { 0x150C/0E; PORT P6.5b: same,
     the second BumpAlloc of the U6 bank (the sound-off glyph blit). }
  FastFlag: Byte absolute HalDgroup[$1510];                        { 0x1510/11 }
  CheatFlag: Byte absolute HalDgroup[$1511];  { 0x1511 }
  ByteTab: array[0..511] of Word absolute HalDgroup[$1512];                   { 0x1512 }
  HeapTab: array[0..$3C,0..3] of TPtrWords absolute ByteTab; { P6.5: the TARGET's
     own form restored -- 244 x 4-B seg:ofs pairs = 976 B of ByteTab's 1024.
     P81_AllocBuild's `GetMem(HeapTab[W1,W2], $28)` is now HalPairAlloc (the HAL
     arena's seg:ofs, MEASURED shape: the offset advances by the requested $28
     per call, as the ORIGINAL's own DS:0x1512 does at f26) and every read
     through the pair goes through HalFarPtr. }
  ByteTabRow: array[0..63] of T16 absolute ByteTab; { p149: 64 x 16 == 1024 B }
  { ---- PORT P6.5b (p50) / QUEUE P7.7: DumpTab is THE MAP PAINTER'S TABLE -----
    `DumpTab` is pinned because the game reads it through an OUT-OF-RANGE index
    that is not a bug but the mechanism: both painters index their table with
    `tile*16 + FBase*4` and the tile VALUES of the moving entities are $40..$46,
    i.e. four to ten tiles PAST the end of the declared array.  For the 16x16
    painter (SprTab, 0x0E9C) those slots land in `RowBackup` (0x12AC), which is
    why P04_InitSpriteTables copies six SprTabRows there.  For the 8-row MAP
    painter the table is ByteTab (0x1512) and slot `tile>=64` lands HERE:

      tile $40 -> 0x1912 DumpTabRow[0]    all-zero on the ORIGINAL (no glyph)
      tile $41 -> 0x1922 DumpTabRow[1]  = copy of ByteTabRow[8]
      tile $42 -> 0x1932 DumpTabRow[2]  = copy of ByteTabRow[2]
      tile $43 -> 0x1942 DumpTabRow[3]  = copy of ByteTabRow[0]
      tile $44 -> 0x1952 DumpTabRow[4]  = copy of ByteTabRow[0]
      tile $45 -> 0x1962 DumpTabRow[5]  = copy of ByteTabRow[4]
      tile $46 -> 0x1972 DumpTabRow[6]  = copy of ByteTabRow[3]

    which is exactly P81_AllocBuild's six `DumpTabRow[n] := ByteTabRow[m]`
    copies.  MEASURED on the ORIGINAL (p37 play reference, DS:0x1922..0x1982):
    those six records carry live far pairs -- so the blinker while in flight
    ($03<->$46 of P51_BigTileSweep / P52_TilePut_03, and $02<->$42 of
    P43/P44) renders as tile 3 / tile 2 in MAP MODE.  The port left all 576
    bytes zero (FPC-aligned host storage, no image bytes), so MAP MODE blitted
    from a NULL far pair: the falling stone VANISHED until it settled into a
    tile the table does cover -- the user-reported P7.7 defect.  The bytes are
    MASK_ONLY (class dgroup.alloc): each record is a COPY of allocator pairs
    from ByteTab, whose values name the DOS heap on one side and the HAL arena
    on the other.  THE RENDERING they produce is what `make maparm` compares. }
  DumpTab: array[0..35] of TDumpRec absolute HalDgroup[$1912];  { 0x1912 36 x 16 B }
  DumpTabRow: array[0..35] of T16 absolute DumpTab; { p149: 36 x 16 == 576 B }
  Zahlen: array[0..31,0..31] of Byte absolute HalDgroup[$1B52];               { 0x1B52 }
  ZahlenFlat: array[0..1023] of Byte absolute Zahlen; { idx11a }
  ZahlenGrid: TGrid absolute Zahlen;                { p149: grid view of 0x1B52 }
  DisplayMap: array[0..31,0..31] of Byte absolute HalDgroup[$1F52];           { 0x1F52 }
  TrailMap: array[0..31,0..31] of Byte absolute HalDgroup[$2352];             { 0x2352 }
  LevelSlot: array[0..31,0..1023] of Byte absolute HalDgroup[$2752];          { 0x2752, 32 KB (p97) }
  LevelSlotGrid: array[0..31] of TGrid absolute LevelSlot; { p149: 32 x 1024 B }
  Prozent: Integer absolute HalDgroup[$A752];                                 { 0xA752 }
  ConstA: Integer absolute HalDgroup[$A754];                                  { 0xA754 }
  SavedA: Integer absolute HalDgroup[$A756];                                  { 0xA756 }
  AuxA756: Word absolute SavedA;                    { idx18 (same object) }
  ConstB: Integer absolute HalDgroup[$A758];                                  { 0xA758 }
  SavedB: Integer absolute HalDgroup[$A75A];                                  { 0xA75A }
  AuxA75A: Word absolute SavedB;                    { idx20 (same object) }
  SoundFlag: Byte absolute HalDgroup[$A75C];                                  { 0xA75C }
  BagWords: array[0..100] of Word absolute HalDgroup[$A75E];                  { 0xA75E, 202 B }
  BagIdx: Integer absolute HalDgroup[$A828];                                  { 0xA828 }
  TogA82A: Byte absolute HalDgroup[$A82A];                                    { 0xA82A }
  TileFlag: array[0..101] of Byte absolute HalDgroup[$A82C];                  { 0xA82C }
  TileCost: array[0..101] of Byte absolute HalDgroup[$A892];                  { 0xA892 }
  FlagA8F8: array[0..101] of Byte absolute HalDgroup[$A8F8];                  { 0xA8F8 }
  FlagA95E: array[0..101] of Byte absolute HalDgroup[$A95E];                  { 0xA95E }
  Score: Longint absolute HalDgroup[$A9C4];                                   { 0xA9C4 }
  ScoreHW: TPtrWords absolute Score;                { idx29a }
  AuxA9C8: Word absolute HalDgroup[$A9C8];                           { 0xA9C8/CA unreferenced }
  AuxA9CA: Word absolute HalDgroup[$A9CA];  { 0xA9CA }
  Level: Word absolute HalDgroup[$A9CC];                                      { 0xA9CC narrowed Int->Word }
  SubLevel: Integer absolute HalDgroup[$A9CE];                                { 0xA9CE p86 SIGNED }
  AuxA9D0: Word absolute HalDgroup[$A9D0];                                    { 0xA9D0 unreferenced }
  Tick: Word absolute HalDgroup[$A9D2];                                       { 0xA9D2 narrowed Int->Word }
  DeathFlag: Integer absolute HalDgroup[$A9D4];                               { 0xA9D4 }
  StatusBits: Word absolute HalDgroup[$A9D6];                                 { 0xA9D6 }
  Freeze: Integer absolute HalDgroup[$A9D8];                                  { 0xA9D8 }
  AnimCode: Word absolute HalDgroup[$A9DA];                                   { 0xA9DA }
  CheckpointY: Integer absolute HalDgroup[$A9DC];                { p148: 0xA9DC = Y(row), 0x9DE = X(col) }
  CheckpointX: Integer absolute HalDgroup[$A9DE];  { 0xA9DE }
  Checkpoint2X: Integer absolute HalDgroup[$A9E0];              { 0xA9E0/E2 }
  Checkpoint2Y: Integer absolute HalDgroup[$A9E2];  { 0xA9E2 }
  AuxA9E4: Word absolute HalDgroup[$A9E4];                           { 0xA9E4/E6 unreferenced }
  AuxA9E6: Word absolute HalDgroup[$A9E6];  { 0xA9E6 }
  FlagE8: Integer absolute HalDgroup[$A9E8];                                  { 0xA9E8 }
  TntFlag: Integer absolute HalDgroup[$A9EA];                                 { 0xA9EA }
  BombeFlag: Integer absolute HalDgroup[$A9EC];                               { 0xA9EC }
  LiveX: Integer absolute HalDgroup[$A9EE];                            { 0xA9EE/F0 }
  LiveY: Integer absolute HalDgroup[$A9F0];  { 0xA9F0 }
  AuxA9F2: Word absolute HalDgroup[$A9F2];                                    { 0xA9F2 }
  StashB: Byte absolute AuxA9F2;                    { idx43a }
  FileIdxA9F4: Integer absolute HalDgroup[$A9F4];                             { 0xA9F4 }
  AuxA9F6: Word absolute HalDgroup[$A9F6];                                    { 0xA9F6 }
  AuxA9F8: Word absolute HalDgroup[$A9F8];                           { 0xA9F8/FA unreferenced }
  AuxA9FA: Word absolute HalDgroup[$A9FA];  { 0xA9FA }
  CursorX: Integer absolute HalDgroup[$A9FC];                        { 0xA9FC/FE }
  CursorY: Integer absolute HalDgroup[$A9FE];  { 0xA9FE }
  { p113: TmpAA00 / ScreenPtr / ScreenWS moved to DRV.PAS (DRV's own front). }
  { ---- p103 (2026-10-13): the 13 former "tail" objects are VIEWS of SprTab,
    NOT storage (0 BSS bytes).  SprTab sits at 0x0E9C, word index = (addr -
    0x0E9C)/2; VALLEY.PAS now names each site as SprTab[$..] directly:
      0x0F10/0x0F12 = SprTab[$3A]/[$3B]    0x0F20/0x0F22 = [$42]/[$43]
      0x0F30/0x0F32 = SprTab[$4A]/[$4B]    0x0F1C/0x0F1E = [$40]/[$41]
      0x0FC0/0x0FC2 = SprTab[$92]/[$93]
    The four Longint views 0x0F0C/0x0F10/0x0F14/0x0F18 are ONE overlay at
    SprTab+0x70 (= Longint indices 28..31).  `PaintFlag` was `TogA82A`
    (0xA82A, byte-for-byte proven at the two code sites); `DumpText` was the
    Printer unit's own `Lst` (0xAF7C).  See probes/p103_a8_bss_tail/. ---- }
  FanTab: array[0..259] of Longint absolute SprTab; { views @+0x70 (0x0F0C..) }
function U1_DataPtr: Pointer;
implementation
{$L U1OBJ.OBJ}
procedure U1Data; external;
function U1_DataPtr: Pointer;
{ VALLEY U1:0000 len 36 frame 4 far CB StackCheck; returns DX:AX = U1:0030. }
begin
  U1_DataPtr := @U1Data;
end;
begin end.
