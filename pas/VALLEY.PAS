program VALLEY;
{$S+,X+,I+}
{$M $4E20,0,655360}
{ G1 wave (P01-P25): program owns code only, zero globals (manifest harness rule).
  p99 (A13 item 3): the memory directive is now the MEASURED target value.
  p79 mprobe: sp = param 1 exactly; minalloc = stack+heapmin+D;
  maxalloc = stack+heapmax+D.  Target header: sp 0x4E20, minalloc 0xF65,
  maxalloc 0xAF65 => stack 20,000, heapmin 0, heapmax 655,360
  (maxalloc-minalloc = 0xA000 paras = 655,360), D_target = 43,056 B.
  Before, the tree carried the link0 directive: param1 0x4000 and heapmin ==
  heapmax == 0x1000, which emitted sp 0x4000 and minalloc == maxalloc 0x1252,
  a shape the target cannot have (heapmin == heapmax).
  Uses order is load-bearing: fixes seg order + init reverse + DGROUP order.
  Bodies below VERBATIM from /tmp/pilots/g1/G1.PAS (frozen); only the listed
  rewire tokens differ. P25 far kept per pilot; all other procs near. }
uses Dos, Printer, hal_sdl, DRV, HLP, U6, U5, U4, U3, U2, U1;
(* PORT P4.1: the program itself now calls the HAL (INT 10h mode read, the
   BIOS key wait, the B800 text-buffer write) -- HLP/DRV already did. *)

(* A9/p94: the 4,000 B error-screen image is an ERRB.OBJ external segment
   (ERRB.OBJ, public ERRSCREENDATA) appended after the program body,
   exactly as probes/p73_main_segment_inventory/P1.EXE measured. *)
{$L ERRB.OBJ}
procedure ErrScreenData; external;

{ ---- G3 wave second half: program-level bank store for P76 (no U1 owner) ---- }
{ BankTab has no U1 owner (sole slot LevelSlot is 1K; manifest BankTab row }
{ deleted the absolute overlay). Standalone program var: program vars sit }
{ after all unit vars in DS, zero shift of U1..DRV bases. Contents OPEN. }
{ Coordinator: relocate to unit owner if DS-size-sensitive. }
{ ---- G3 wave second half: program-level bank store for P76 (no U1 owner) ---- }
{ p101: DELETED.  The target has NO program-level BSS: its lowest BSS address is
  0xA9C = U1's VecTab (measured), and the target's `81 C7 52 27` (add di,0x2752)
  in P06 is LevelSlot -- so the 32 KB store is U1's LevelSlot, not a program var.
  The four `BankTab[W4, 0]` call sites now name `LevelSlot[W4, 0]` (identical
  index shape; the emitted base imm becomes the target's own 0x2752).
  Keep this comment as the deletion record.
  (prog var BankTab: array[0..31,0..1023] of Byte -- DELETED p101) }

{ ---- G1U disposition (G1U.PAS NOT migrated) ----
  G1U.LevelNames NOT ported: U1.LevelNames (manifest idx0) is the single owner.
  G1U D-stubs become the program-local near shims below (identical names+arity)
  so P01-P25 call sites stay VERBATIM; each shim forwards to its DRV/U owner.
  PToS/AddPtr/GetW/PutW: unused by P01-P25, nothing ported. PByte resolves via HLP. }

{ G1U D0988 shim deleted: P03_ViewportInit calls DRV.D0988_BumpAlloc direct. }

{ p82: the program-local D0968_VideoCtx(A: Longint) split wrapper is DELETED.
  It sat at main+0x0000 (39 B, tree-only) and made P04's video-ctx site a 3-byte
  NEAR call (E8 12 FF) into it instead of the target's 5-byte far call
  (9A 68 09 71 37) to DRV:0968.  DRV.D0968_SetCtx now takes ONE 4-byte param,
  so P04 passes the U6 thunk result directly (52 50 9A...). }

function D1F11_MakeStr(V: Longint; W: Word): String;
var t: String;
begin
  { RETAINED-UNUSED 2026-10-12 1F11-FUNCTION-FIX: program-local near E8 kept }
  { for layout (deleting shifts P01+); all expression sites retargeted to }
  { DRV.Drv1F11_ResFormat FAR function (TRUE 9A, off 1F11/seg 3771). }
  Str(V:W, t);
  D1F11_MakeStr := t;
end;

{ G1U forwarding shims deleted (D06FF/D0887/D0BBD/D0D8A/D07B3/D026D/D19C0/D1962/
  D19EA/D1AD3/D0E78/D08CD_Long/D08CD_Glyph/D1E96): all sites call DRV direct. }

{ PORT P6.5: a 4-B seg:ofs pair -> the pointer it names.  The game's far pairs are
  DGROUP state (SprTab's 244 entries, HeapTab's 244 heap pairs, DRV's ScreenPtr)
  and the port keeps them as the pair the game stored, resolving them through the
  HAL's far registry at the point of use -- the same shape DRV's own call sites
  use (`ScreenWS.S, ScreenWS.O`).  A `Pointer absolute <pair>` overlay cannot be
  used: a Pointer is 8 B here and would read 6 bytes of its neighbour (P3.1). }
function PairPtr(P: TPtrWords): Pointer;
begin
  PairPtr := HalFarPtr(P.S, P.O);
end;

{ ================= PROC 1 img+0x0000 frame 2 ================= }
procedure P01_FillBag;
var i: Word;
begin
  for i := 0 to 100 do
    BagWords[i] := Random(2);
  BagIdx := 0;
end;

{ ================= PROC 2 img+0x0039 frame 8, C2 0002 ================ }
{ No n copy: Count feeds the hidden for-limit temp direct (mov [bp+4]->-8). }
{ Inc() emits mem-add (01 46 FA); plain := gives load-add-store. }
function P02_BagSum(Count: Integer): Word;
var i: Integer; acc: Word;
begin
  acc := 0;
  for i := 1 to Count do
  begin
    Inc(acc, BagWords[BagIdx]);
    Inc(BagIdx);
    if BagIdx > 100 then BagIdx := 0;
  end;
  P02_BagSum := acc;
end;

{ ================= PROC 3 img+0x0096 frame 0, C2 0006 ================ }
{ Nested inside P04 (see below): the 6 call sites push ds:di + bp-link; }
{ C2 0006 = ptr(4) + static link(2). No top-level P03. }

{ ================= PROC 4 img+0x00ae frame 4 ================= }
{ VERBATIM (P21 precedent): term-order lever EXHAUSTED both ways (oy-LEFT }
{ FRESH + ix-LEFT R11 both gave C330 AX-form+DX-park vs V320 DI-direct). }
{ Formulation-class M-probes deferred; oracle+method exist so direct }
{ transcription preferred, no probes written. Pascal loop scaffolding + }
{ decls/frame kept (ix=[bp-2] inner, oy=[bp-4] outer, frame 4). }
{ VALLEY per-iter: ix*4 in AX (8B46FE/D1E0/D1E0), oy*16 DIRECT in DI }
{ (8B7EFC/B104/D3E7), add DI,AX (03F8), base 81C7 (ADDR). FontTab site: }
{ DI-form direct (8B7EFC/D1E7/D1E7/81C7-DC14), cand was AX-form+8BF8. }
{ Order fix: three BF singles BEFORE FontTab loop per image (was after). }
{ Singles/Moves stay Pascal (BF/B8/9A shapes match; bases E8/BF ADDR). }
{ Mnemonics where oracle-proven; db-pins for 81C7 bases + E8 near disps }
{ (near calls have no far seg; far-call rule N/A here, Moves keep 9A). }
procedure P04_InitSpriteTables;
var ix, oy: Word;
  procedure P03_ViewportInit(P: PByte);
  begin
    (* p82: the target's nested P03 body is C4 7E 06 06 57 9A <DRV:0988> =
       les di,[bp+6]; push es; push di.  TP6 emits that 5-byte form for the
       ADDRESS of a pointer-deref actual, not for a by-value pointer param
       (which emits FF 76 08 FF 76 06 = 6 B).  Shape probe PN: the three forms
       `BumpV(P^)` (var param), `BumpU(P^)` (untyped var), `BumpP(Addr(P^))`
       all emit C4 7E 06 06 57; Addr(P^) keeps DRV.D0988_BumpAlloc's own
       by-value Pointer signature (and therefore DRV's bytes) untouched. *)
    DRV.D0988_BumpAlloc(Addr(P^));
  end;
begin
  DRV.D0968_SetCtx(Longint(U6_DataPtr));
  for oy := 0 to 29 do
    for ix := 0 to 3 do
      (* VERBATIM sprite loop 1: V bytes 8B46FE D1E0 D1E0 8B7EFC B104 *)
      (* D3E7 03F8 81C79C0E 1E 57 55 E8FFA0. BP slots pilot-exact. *)
      (* R16 FIX: add di,ax db-pinned 03F8 (P21 method); TPC mnemonic *)
      (* emits 01C7, V is 03F8. Same semantics, 2B, length holds. *)
      (* PORT P4.1: the target's nested call -- `mov ax,ix / shl ax,1 x2` = ix*4,
         `mov di,oy / mov cl,4 / shl di,cl` = oy*16, `add di,ax` then
         `add di,0E9C` (SprTab, U1.PAS:73), and `push ds / push di / push bp` is
         the nested call's static link.  SprTab is a Word array, so byte offset
         oy*16 + ix*4 IS word index oy*8 + ix*2. *)
      P03_ViewportInit(Addr(SprTab[oy * 8 + ix * 2]));
  for oy := 30 to 57 do
    for ix := 0 to 3 do
      (* VERBATIM sprite loop 2: same shape, disp E8FF66. *)
      (* R16 FIX: same 03F8 db-pin (loop-2 +0x76). *)
      (* PORT P4.1: sprite loop 2, same shape (`dw $FF66` is only its call disp). *)
      P03_ViewportInit(Addr(SprTab[oy * 8 + ix * 2]));
  P03_ViewportInit(Addr(FontBase0));
  P03_ViewportInit(Addr(GlyphPtrA));
  P03_ViewportInit(Addr(GlyphPtrB));
  for oy := 0 to 9 do
    (* VERBATIM FontTab site: V bytes 8B7EFC D1E7 D1E7 81C7DC14 *)
    (* 1E 57 55 E8FF24. DI-direct, no AX park. *)
    (* PORT P4.1: `mov di,oy / shl di,1 x2` = oy*4, `add di,14DC` (FontTab,
       U1.PAS:81) -- SprTab's Word-array rule again: word index oy*2. *)
    P03_ViewportInit(Addr(FontTab[oy * 2]));
  { p149: the target's own callee at these six sites is the PLAIN copy
    System:0x09F6 (measured: Move routes to the overlap-safe 0x1128), and its
    operands are SprTab rows 8,2,0,0,4,3 -> RowBackup rows 0..5. }
  RowBackupRow[0] := SprTabRow[8];
  RowBackupRow[1] := SprTabRow[2];
  RowBackupRow[2] := SprTabRow[0];
  RowBackupRow[3] := SprTabRow[0];
  RowBackupRow[4] := SprTabRow[4];
  RowBackupRow[5] := SprTabRow[3];
end;

{ ================= PROC 5 img+0x01ee frame 0 ================= }
procedure P05_SnapshotLevel;
begin
  Move(U4_DataPtr^, LevelSlot, $8000);
end;

{ ================= PROC 6 img+0x0213 frame 4 ================= }
{ Scan verdict: the 2 apparent E8 bytes at 0x224/0x304 sit inside }
{ A3/C7 moffs to A9E8 (false positives). Zero true near calls. }
{ FRESH: same-shape (261 fr4) div+0x44 is 81 C7 LevStore base 2752 vs }
{ 0143-class, pure ADDR mask-gap (81 C7 not in compare.py MASK_SHAPES). }
{ With 81C7 masked P06 is EXT-MATCH (58 masked). Accept; do NOT reorder }
{ program block (unit globals precede program globals by DS rule). }
{ Mask-gap confirm: extend compare.py with 81C7 (+ selftest), never edit }
{ source for this div. }
procedure P06_LoadLevel;
var y, x: Word;
begin
  FlagE8 := 0; DeathFlag := 0; Prozent := 99;
  TntFlag := ConstA; BombeFlag := ConstB;
  AnimCode := $0E; LiveX := 0; LiveY := 0;
  ZahlenGrid := LevelSlotGrid[Level];
  for y := 0 to 31 do
    for x := 0 to 31 do
    begin DisplayMap[y, x] := 0; TrailMap[y, x] := 0; end;
  CheckpointY := 1; CheckpointX := 1;
  Freeze := 0;
  for y := 0 to 31 do
    for x := 0 to 31 do
      case Zahlen[x, y] of
        $09: begin CheckpointY := x; CheckpointX := y; end;
        $01: begin Checkpoint2X := x; Checkpoint2Y := y; FlagE8 := 1; end;
      end;
end;

{ ================= PROC 7 img+0x045e frame 6, INT 10/16 ============== }
{ Frame 6 = Ok(1, BP-1) + Mode(1, BP-2) + Src(4, BP-6..-3), bytes
  packed, no hidden temps. CAND 8 was 4+1+1 +1 Boolean-conv temp BP-1
  +1 align pad BP-8; tail proof 8A FE / 88 FF / 8A FF vs image single
  8A FF. Killed at source: Ok retyped Byte-to-Boolean, tail plain
  := Ok with no Boolean() temp; 7-odd pad vanishes, 6-even exact.
  Src stores: Pointer+Ptr folded to C7-imm pair; image B8/BA+89 reg
  pair is Longint const-assign shape. Fix keeps Src:Pointer for Move
  deref, adds zero-frame SrcL:Longint absolute Src overlay, single
  SrcL assign with 8-digit const forces BA 0000 not xor. Dst stays
  Ptr inline, BF/B8 form both sides. Mode compare stays CASE with
  8A/3C02/3C03 AL form. BP offs reconverge after temp drops. }
{ R12 FIX: Ok Boolean retype plus plain tail, SrcL overlay plus 8-digit }
{ const, CASE kept. Predict B8 0006, B8/BA+89 stores, single-load tail. }
{ Coordinator to verify by rebuild; residual should be ADDR + literals. }
function P07_CheckVideo: Boolean;
var Mode: Byte; Src: Pointer;
begin
  (* PORT P4.1: `mov ax,$0F00 / int $10 / mov Mode,al` -- INT 10h AH=0Fh, the
     same query H002D_GetMode makes, so the same HAL call (the model holds the
     target's own $03 here, which is why the original shows the ERRB screen). *)
  Mode := Lo(HalVideoGetMode);
  case Mode of
    2, 3:
    begin
      (* Src := @ErrScreenData -- pointer to the 4,000 B error-screen
         image linked from ERRB.OBJ.  Measured emission (P1.EXE):
         b8 <ofs> ba <seg> 89 46 fa 89 56 fc, the target's own shape. *)
      Src := @ErrScreenData;
      (* PORT P4.1: `Move(Src^, Ptr($B800,0)^, $0FA0)` writes the 4,000 B
         error-screen image (ERRSCREENDATA, the {$L ERRB.OBJ} segment) into the
         CGA/MDA TEXT buffer at B800:0 -- text-mode memory, NOT the EGA planes
         the recorder dumps, so this side channel is not observable in the
         oracle trace; the HAL models the buffer so the write still has its
         target. *)
      HalTextScreenWrite(Src, $0FA0);
      (* PORT P4.1: `mov ax,0 / int 16h / cmp al,0 / jne +5 / mov ax,0 /
         int 16h` -- the BIOS read-a-key pause, where an EXTENDED key hands out
         AL = 0 first and the second read discards the scancode half; the same
         shape H0859_KeyPause keeps (HLP.PAS:793). *)
      if HalBiosKeyRead = 0 then HalBiosKeyRead;
      P07_CheckVideo := True;
    end;
  else
  begin
    Writeln('Unzul�ssiger Videomodus (', Mode:0,
      ')! Das Programm ben�tigt eine Grafikkarte');
    Writeln('EGA oder VGA, die im Farbmodus betrieben wird.');
    Writeln('Mit dem DOS-Befehl MODE kann eine EGA bzw. VGA-Karte auch in');
    Writeln('den Farbmodus umgeschaltet werden, wenn ein monochromer Monitor');
    Writeln('angeschlossen ist. Geben Sie ein: MODE CO80 [ENTER] und starten');
    Writeln('Sie das Spiel erneut.');
    P07_CheckVideo := False;
  end;
  end;
end;

{ ================= PROC 8 img+0x0587 frame 518, C2 0004 ============== }
{ String function: caller pushes result-ptr + Src; C2 pops Src only. }
{ No L var: Length feeds hidden for-limit temp direct. Split decl puts }
{ i,acc between strings (buf,i,acc,coded layout). Inc/Dec = mem-forms. }
function P08_Encode(var Src: String): String;
var buf: String; i, acc: Integer; coded: String;
begin
  buf := Src; coded[0] := buf[0];
  for i := 1 to Length(buf) do
  begin
    acc := Ord(buf[i]);
    Inc(acc, i);
    if acc > $39 then Dec(acc, 10);
    coded[i] := Chr(acc);
  end;
  P08_Encode := coded;
end;

{ ================= PROC 9 img+0x0621 frame 518, C2 0004 ============== }
function P09_Decode(var Src: String): String;
var buf: String; i, acc: Integer; plain: String;
begin
  buf := Src; plain[0] := buf[0];
  for i := 1 to Length(buf) do
  begin
    acc := Ord(buf[i]);
    Dec(acc, i);
    if acc < $30 then Inc(acc, 10);
    plain[i] := Chr(acc);
  end;
  P09_Decode := plain;
end;

{ ================= PROC 10 img+0x06bb frame 3074, C2 0004 ============ }
{ String function (A,B:words; C2 pops A+B, result-ptr borrowed at +8). }
{ v is Integer (cwtd extend); no C param (v := 100*B + A). Chr-terms, }
{ no Copy (Copy needs frame temps). Picks in IMAGE order (verified vs }
{ P11 reads: R1=top2 of v, R2=bot2 of v, t1/t2 halves of 10000-v). }
function P10_MakeCodeword(B, A: Word): String;
var v: Integer; s1, s2: String;
begin
  v := 100 * B + A;
  s2 := DRV.Drv1F11_ResFormat(v, 4);
  s1 := DRV.Drv1F11_ResFormat(10000 - v, 4);
  s1 := s1[1] + s1[2] + s2[4] + s2[2]
        + s1[3] + s2[1] + s1[4] + s2[3]
        + s2[2] + s2[1];
  P10_MakeCodeword := P08_Encode(s1);
end;

{ ================= PROC 11 img+0x0820 frame 516, C2 000C ============== }
{ d1/d2 folded into var-param stores (R1^/R2^) + t1/t2 temps; check is }
{ (100*R1 + R2) + 100*t1 + t2 vs 10000: R2 groups LEFT with 100*R1. }
{ Right-first gives CX = 100*t1 early, then AX = 100*R1 + R2, add CX. }
{ Prior grouping put R2 RIGHT and saved CX late, giving div+0xC8. }
{ P09F nested-function call form. }
procedure P11_CheckCodeword(var S: String; var R1, R2: Integer);
var buf: String; t1, t2: Integer;
begin
  buf := S; buf := P09_Decode(buf);
  R1 := (Ord(buf[6]) - $30) * 10 + (Ord(buf[4]) - $30);
  R2 := (Ord(buf[8]) - $30) * 10 + (Ord(buf[3]) - $30);
  t1 := (Ord(buf[1]) - $30) * 10 + (Ord(buf[2]) - $30);
  t2 := (Ord(buf[5]) - $30) * 10 + (Ord(buf[7]) - $30);
  if (100 * R1 + R2) + 100 * t1 + t2 <> 10000 then begin R1 := 0; R2 := 3; end;
end;

{ Procs 12-13 live nested in P14 below (image nests them there: P12 is a }
{ string function feeding Copy direct, P13 takes no params; callers push }
{ the static link, hence C2 0006 and C2 0002. Emission order unchanged. }
{ FRESH: P13 Byte-param fix HELD (D06FF C:Byte, D026D 2-word via G1U, }
{ unit-first compile). Only residual div+0x153 is F7 26 SubLevel moff }
{ (CEA9 vs 004C) plus 81 C7 LevelNames base (0002 vs 9ECA): BOTH ADDR }
{ mask-gaps (F7 absent from compare.py _MODRM_OPS; 81 C7 unlisted). With }
{ 81C7+F726 masked P13 is EXT-MATCH (186 masked). Do NOT chase; extend }
{ compare.py masks + selftest instead. }

{ ================= PROC 14 img+0x0c97 frame 1286 ==================== }
{ Image lays words first: idx BP-2, Aux2 BP-4 unreferenced, aux BP-6. }
{ Aux2 is frame filler: image never reads BP-4, both EditFields use aux. }
{ P12 nested string function: result temp feeds Copy direct, so the loop }
{ is one nested statement and needs no num var (3 named + 2 hidden). }
{ P13 nested with no params: callers push bp link only, C2 stays 0002. }
{ Lock line is one inline concat (hidden acc temp), no tmp assignment. }
{ D026D takes ScreenWS.S, ScreenWS.O: all image sites push the pair first. }
{ Only the idx loop is conditional: je skips the loop alone, lock block }
{ plus ReadLine plus SubLevel cap run straight-line after it. }
{ FRESH: P14 div+0xE9 is same 81 C7 base shift 0002 vs 9ECA (LevelNames }
{ variable-index site), mask-gap. With 81C7 masked P14 is EXT-MATCH (252 }
{ masked). Base $44-class persists per DS-rule prediction (unit-first }
{ globals): ACCEPT as ADDR artifact, do NOT chase, do NOT reorder. }
procedure P14_LevelDepotDialog;
var idx, Aux2, aux: Word;
    edit, work, tmp: String;
  function P12_Upper(var Src: String): String;
  var buf: String; i: Integer;
  begin
    buf := Src;
    for i := 1 to Length(buf) do
      buf[i] := UpCase(buf[i]);
    P12_Upper := buf;
  end;
  procedure P13_Preferences;
  var j, i, y: Word;
  begin
    DRV.D06FF_PlaneFill(ScreenWS, 0);
    y := 0;
    for j := 0 to 19 do
    begin
      DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, y, 0, SprTab[$43], SprTab[$42]);
      DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, y, $B0, SprTab[$43], SprTab[$42]);
      for i := 1 to 10 do
        DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, y, i * 16, SprTab[$3B], SprTab[$3A]);
      Inc(y, 2);
    end;
    DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, 7, $14, SprTab[$4B], SprTab[$4A]);
    DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, $1F, $14, SprTab[$93], SprTab[$92]);
    DRV.D0BBD_MaskBuild($0F, 6);
    DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, $1A, $0E, 'PREFERENCES');
    DRV.D07B3_RowFill(ScreenPtr, $0A, $32, $14, $46, 6);
    DRV.D0BBD_MaskBuild($0E, 6);
    DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, $3C, $0C, 'LEVEL  :' + LevelNames[SubLevel]);
    DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, $50, $0C, 'TNT    :' + DRV.Drv1F11_ResFormat(SavedA, 2));
    DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, $64, $0C, 'BOMBS  :' + DRV.Drv1F11_ResFormat(SavedB, 2));
    DRV.D026D_VgaInit(ScreenPtr);
  end;
begin
  DRV.Drv19C0_KbdRemove;
  edit := '          '; work := edit;
  P13_Preferences;
  DRV.D0BBD_MaskBuild($0F, 6);
  DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, $91, 5, 'ENTER NAME OF LEVEL:');
  DRV.D026D_VgaInit(ScreenPtr);
  DRV.D0E78_EditField(ScreenWS.S, ScreenWS.O, $91, $19, @edit, @aux);
  if edit <> '          ' then
    for idx := 0 to 31 do
      if Copy(P12_Upper(edit), 1, Length(LevelNames[idx])) = LevelNames[idx] then
        SubLevel := idx;
  DRV.D07B3_RowFill(ScreenPtr, 1, $28, $26, $82, $0C);
  DRV.D0BBD_MaskBuild($0E, $0C);
  DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, $32, 2, 'Sie haben das richtige Codewort f�r');
  DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, $46, 2, 'Level ' + DRV.Drv1F11_ResFormat(SubLevel, 2) + ' eingebeben.');
  DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, $5A, 2, 'Doch leider stolpern Sie jetzt �ber');
  DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, $6E, 2, 'die Einschr�nkung der Pr�fversion');
  DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, $82, 2, 'und m�ssen sich wieder ab Level 03');
  DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, $96, 2, 'hocharbeiten.');
  DRV.D026D_VgaInit(ScreenPtr);
  DRV.Drv1AD3_LineReader(tmp);
  if SubLevel > 3 then SubLevel := 3;
  DRV.D0BBD_MaskBuild($0E, 6);
  P13_Preferences;
  DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, $91, 5, 'ENTER NAME OF DEPOT:');
  DRV.D026D_VgaInit(ScreenPtr);
  DRV.D0E78_EditField(ScreenWS.S, ScreenWS.O, $91, $19, @work, @aux);
  if work <> '          ' then
    P11_CheckCodeword(work, SavedB, SavedA);
  P13_Preferences;
  DRV.Drv1AD3_LineReader(edit);
  DRV.Drv1962_KbdInstall;
end;

{ ================= PROC 15 img+0x0f4a frame 0 ======================= }
procedure P15_ResetGame;
begin
  TogA82A := 0;
  Score := 0; Level := SubLevel;
  ConstA := SavedA; ConstB := SavedB;
end;

{ ================= PROC 16 img+0x0f75 frame 260, C2 0008 ============= }
{ C2 0008 fits (word + word + ptr). S last to match image offsets. }
{ Image uses signed for-loop with jg, DI font index, direct View globals. }
{ Limit is Length(S) direct, no L var, one hidden temp is the rule. }
{ S is VALUE (not const): prologue copies it via 0ADC to the single }
{ frame string, used direct with no buf. P17 passes Str-temp address. }
{ Glyph pair is one long read, single index eval, hi word first. }
procedure P16_DrawGlyphString(X: Word; Y: Word; S: String);
var i: Integer;
begin
  for i := 1 to Length(S) do
  begin
    (* PORT (2026-10-17, --overscan, QUEUE M2): THE SPEC'S OWN CALL, verbatim - the destination is
       the game's screen buffer, which is what the upload carries to the display page.  (The
       overscan round had rerouted this through a page-writing GlyphBlitWin, which put the HUD text
       in ONE page and skipped the upload: that also departed from the spec, and is undone here.)
       The only ported deviation is the ROW, which P17 passes (HalHudTextRow = $AC plain).
       QUEUE G1 (round g1): THE X OFFSET IS THE PANEL'S OWN.  The four fields P17 draws are columns
       OF THE HUD PANEL the band blits (byte columns 4/$13/$1B/$23 of the record), so when the panel
       is drawn CENTRED in the mod's wider composed screen (`HalHudXOff`) the text has to move with
       it -- same value, same source (the record's own W), so the digits can never land outside the
       panel's own fields.  0 in the plain path, where the panel starts at byte column 0. *)
    DRV.D08CD_GlyphBlit(ScreenPtr, X + HalHudXOff, Y, Pointer(FontLong[(Ord(S[i]) - $30)]));
    Inc(X, 2);
  end;
end;

{ ================= PROC 17 img+0x0ff7 frame 256 ===================== }
{ Frame is one reused hidden Str-function temp slot, no named string. }
{ Image hoists P16 X/Y above the Str call and shares one hidden temp: }
{ nested Str-function form reuses a single hidden slot, frame stays 256. }
procedure P17_DrawHUD;
begin
  (* PORT (2026-10-16, --overscan, docs/EXTVIEW.md): the HUD is DECOUPLED from the view.  Its row
     is HalHudTextRow — the original's own $AC = 10*16+12 when the mod is off, and row 12 of the
     HUD's own layer when it is on — and with the layer on these four writes are redirected into
     that layer by HalHudTarget, so the HUD is no longer "the rows after the map" that the view
     has to leave room for: the view's height is decided by the scale and the screen, the HUD by
     the layout.  HalHudTextRow = $AC and the target False keep the original path identical. *)
  HalHudTarget := False;
  P16_DrawGlyphString(4, HalHudTextRow, DRV.Drv1F11_ResFormat(Score, 5));
  P16_DrawGlyphString($13, HalHudTextRow, DRV.Drv1F11_ResFormat(Prozent, 2));
  P16_DrawGlyphString($1B, HalHudTextRow, DRV.Drv1F11_ResFormat(TntFlag, 2));
  P16_DrawGlyphString($23, HalHudTextRow, DRV.Drv1F11_ResFormat(BombeFlag, 2));
end;

{ ================= PROC 18 img+0x108c frame 0, C2 0004 ============== }
procedure P18_PollKeys(P: Pointer);
begin
  PWord(P)^ := 0;
  if DRV.Drv19EA_KeyHeldOrLatched($4B) <> 0 then Inc(PWord(P)^);
  if DRV.Drv19EA_KeyHeldOrLatched($48) <> 0 then Inc(PWord(P)^, 2);
  if DRV.Drv19EA_KeyHeldOrLatched($4D) <> 0 then Inc(PWord(P)^, 4);
  if DRV.Drv19EA_KeyHeldOrLatched($50) <> 0 then Inc(PWord(P)^, 8);
  if DRV.Drv19EA_KeyHeldOrLatched($39) <> 0 then Inc(PWord(P)^, $10);
  if Freeze = 1 then begin Freeze := 0; PWord(P)^ := 0; end;
end;

{ PORT (2026-10-29, --overscan): KEEP THE GAME'S RNG IN STEP WITH THE ORIGINAL.
  The original painter draws its 20x10 window at `clamp(CheckpointY-10,0,12)` /
  `clamp(CheckpointX-5,0,22)` and pulls one `Random($14)` for every `$10` tile it meets.  With
  the mod the visible window is the screen's own viewport and the camera is centred on the
  miner, so the mod paints a DIFFERENT set of cells; if it consumed Random for those cells the
  seed (and with it the whole game) would drift.  This replays the original window's Random
  calls, in the original order, and stores the results: the painter reuses them for cells that
  were in the original window and uses a deterministic sprinkle for the rest.  The plain path
  never reaches it (`HalExtArmed` is off). }
var
  HalOrigTwX0, HalOrigTwY0: Integer;
  HalOrigTw: array[0..199] of Boolean;

function HalOrigTwinkleAt(mapX, mapY: Integer): Boolean;
var ix, iy: Integer;
begin
  HalOrigTwinkleAt := False;
  ix := mapX - HalOrigTwX0;
  iy := mapY - HalOrigTwY0;
  if (ix >= 0) and (ix < 20) and (iy >= 0) and (iy < 10) then
    HalOrigTwinkleAt := HalOrigTw[iy * 20 + ix];
end;

procedure HalPreserveOriginalPaintRng(anchorCol, anchorRow: Integer);
var ox, oy, x, y: Integer;
begin
  if not HalExtArmed then Exit;
  ox := anchorCol - 10; if ox < 0 then ox := 0; if ox > 12 then ox := 12;
  oy := anchorRow - 5; if oy < 0 then oy := 0; if oy > 22 then oy := 22;
  HalOrigTwX0 := ox;
  HalOrigTwY0 := oy;
  for y := 0 to 9 do
    for x := 0 to 19 do
      if Zahlen[x + ox, y + oy] = $10 then
        HalOrigTw[y * 20 + x] := Random($14) > $11
      else
        HalOrigTw[y * 20 + x] := False;
end;

{ ================= PROC 19 img+0x1119 frame 10, C2 0006 ============= }
{ Image zeroes py once BEFORE caps, px per row, uses Inc add forms. }
{ TP6 right-first: source lists x-term LEFT ((x+X0)*32+(y+Y0)) so the }
{ y-term emits first into DX and the shifted x-term follows in DI }
{ (V: 8B 46 FA/03 46 06/8B D0 then 8B 46 F8/03 46 08/shl DI,5). }
{ Branch table args list tile-term LEFT (tile*8+FBase*2) so FBase*2 }
{ emits first into AX (shl,shl) and tile*8 follows in DI (shl cl,4); }
{ the +1 word slot rides the push disp (0E9E/0E9C), no INC. }
{ $07 branch omits FBase in image (no [bp+4] load): tile*8+mod*2 only. }
{ Selector is CASE (single mov ax,tile load, cmp-ax chains, AX reused }
{ for the $07 test; P06 byte-case shows the same TP6 idiom). tile stays }
{ Integer (case selector form is sign-agnostic). }
{ FRESH: NO-SHAPE (V355 fr10 vs C452 fr10, +97). Map div+0x78: image }
{ shifts in DI (8B F8 / B1 05 / D3 E7 / 03 FA), cand shifts in AX (D3 E0 }
{ / 03 C2 / 8B F8). $10-branch: image FBase double-shl (D1 E0 / D1 E0, }
{ *4 byte-off in AX) + tile in DI (B1 04 / D3 E7) + disp pushes (no INC); }
{ cand FBase single-shl (*2 in DX) + tile in AX + INC + shl-DI. LEADS: }
{ (a) force DI-shift map form (M-probe: y-LEFT vs x-LEFT, shl-5 vs *32, }
{ 2-D Zahlen[,] vs flat); (b) force FBase*4 pre-scale (M-probe: FBase*4 }
{ source, Word-scale folding); (c) force disp +1 (no INC) push form. }
{ R11 probe: map flat-to-2-D Zahlen[x+X0, y+Y0] (P25 precedent: scaled }
{ first index in DI, second in AX first). Tables untouched: map div }
{ (+0x78) gates table signal; FBase*4/disp+1 sequenced after (MemW }
{ seg-ofs M-probe first; byte-local rejected, kills frame). }
procedure P19_PaintViewportA(X0, Y0, FBase: Integer);
var px, py, y, x, tile: Integer;
begin
  { PORT (2026-10-29, --overscan): the view follows the MOD's viewport, not the original's
    20x10 window.  HalCameraCol/Row keep the miner centred when an axis must scroll, and return
    0 on an axis whose viewport already covers the whole map (1x both axes, 2x horizontal). }
  HalPreserveOriginalPaintRng(X0, Y0);
  X0 := HalCameraCol(X0);
  Y0 := HalCameraRow(Y0);
  py := 0;
  for y := 0 to HalMapRowsFor(Y0) - 1 do
  begin
    px := 0;
    { QUEUE M6 (the COLUMN extension): HalMapColsFor(X0) is the original's 20 without the mod and
      the screen's own column count with it, trimmed so the map reads stay inside the 32x32 map
      (the same rule HalMapRowsFor applies vertically).  The painter's ORIGIN is untouched, so the
      first 20 columns are the original's own picture (A2) and the extra ones are the map's own
      columns past them (A6/M6). }
    for x := 0 to HalMapColsFor(X0) - 1 do
    begin
      tile := Zahlen[x + X0, y + Y0];
      case tile of
        $10: begin
          (* PORT (2026-10-17, --overscan): THE EXTRA TILE ROWS MUST NOT CONSUME THE GAME'S RNG.
             Painting one more row of tiles used to pull one Random per $10 tile, which shifted
             RandSeed and with it the whole game: MEASURED with the trace, the ONLY DGROUP byte
             that diverges from the original is DS:0x0A96 (= RandSeed, the pinned 4-B seed), from
             the very tick the level starts.  Rows 0..9 are the original's own window and keep
             Random() verbatim; rows >= 10 (which exist only with the mod) pick the same kind of
             sprinkle deterministically, from the cell's own coordinates.
             QUEUE M6: the SAME rule applies to the ADDED COLUMNS (x >= 20), for the same reason —
             a column outside the original's 20-column window must not consume a Random either. *)
          if HalExtArmed then
          begin
            { the RNG was already advanced by HalPreserveOriginalPaintRng.  Cells that were in
              the ORIGINAL's own 20x10 window reuse the result that replay stored, so the picture
              there keeps the game's own twinkle; cells outside it use the deterministic
              sprinkle.  Moving the camera therefore cannot shift RandSeed. }
            if HalOrigTwinkleAt(x + X0, y + Y0) then tile := $2C
            else if ((x * 7 + y * 13) mod 20) > 17 then tile := $2C;
          end
          else if Random($14) > $11 then tile := $2C;
          (* R15 VERBATIM per-site asm (H00A1 precedent): table-only +
             double-push untranscribable in Pascal. BP slots pilot-exact;
             DS moffs + far target db-pinned (all ADDR-masked); mnemonics
             where oracle-proven, db where DIV/masked. *)
          (* PORT P4.1: `push [AA04]/[AA02]` = ScreenPtr (the port's ScreenWS word
             pair), `push px / push py` = the blit's Col/Row, `ax = FBase*4`,
             `di = tile*16`, `add di,ax`, `push [di+0E9E]/[di+0E9C]` = SprTab's
             two words (byte offset / 2 = word index). *)
          DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, px, py,
            SprTab[tile * 8 + FBase * 2 + 1], SprTab[tile * 8 + FBase * 2]);
        end;
        $07:
          (* R15 VERBATIM per-site asm (H00A1 precedent): $07 mod-term +
             double-push, no FBase, untranscribable in Pascal. BP slots
             pilot-exact; DS moffs + far target db-pinned (all ADDR-
             masked); mnemonics where oracle-proven, db where DIV/masked. *)
          (* PORT P4.1: the $07 arm -- `mov ax,x / cwd / idiv 2 / xchg / mov bx`
             = x mod 2 and `mov ax,y / ... ` = y mod 2, `add ax,bx` then
             `shl ax,1 x2` (*4) replaces FBase*4, so the table term is
             tile*8 + ((x mod 2) + (y mod 2))*2 words. *)
          DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, px, py,
            SprTab[tile * 8 + ((x mod 2) + (y mod 2)) * 2 + 1],
            SprTab[tile * 8 + ((x mod 2) + (y mod 2)) * 2])
      else
        (* R15 VERBATIM per-site asm (H00A1 precedent): table-only +
           double-push untranscribable in Pascal. BP slots pilot-exact;
           DS moffs + far target db-pinned (all ADDR-masked); mnemonics
           where oracle-proven, db where DIV/masked. *)
        (* PORT P4.1: the default arm, same call as the $10 arm. *)
        DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, px, py,
          SprTab[tile * 8 + FBase * 2 + 1], SprTab[tile * 8 + FBase * 2]);
      end;
      Inc(px, 2);
    end;
    Inc(py, $10);
  end;
end;

{ ================= PROC 20 img+0x127c frame 14, C2 0006 ============= }
{ Image keeps a,b at BP-2/-4, so declare first. Same Inc idioms. }
{ Image zeroes py BEFORE caps in both passes. Second pass is 4-col strip. }
{ First pass forces X0 zero after caps: full-width byte pass from col 0. }
{ Map index lists x-term LEFT ((x+X0)*32+(y+Y0)): y-term emits first }
{ into DX, shifted x-term into DI (V div+0x7D was y-first AX-form). }
{ Table args list tile-term LEFT (tile*8+FBase*2): FBase*2 emits first }
{ (shl,shl), tile*8 follows (shl cl,4); +1 rides push disp (1514/1512). }
{ $07 branches omit FBase (no [bp+4] load in image). Selector is CASE }
{ (single mov ax,tile load, cmp-ax chains), both passes. }
{ FRESH: NO-SHAPE (V706 fr14 vs C900 fr14, +194). Same DI-vs-AX map lead }
{ as P19 (div+0x89: image D3 E7 in DI, cand D3 E0 in AX). a,b-first and }
{ py-before-caps verified; do NOT touch. NEXT: P19 M-probes. }
{ R11: map sites flat-to-2-D same as P19 (both passes); tables kept. }
procedure P20_PaintViewportB(X0, Y0, FBase: Integer);
var a, b: Integer; px, py, y, x, tile: Integer;
begin
  a := X0; b := Y0;
  X0 := X0 - 20; if X0 < 0 then X0 := 0;
  Y0 := Y0 - 10; if Y0 < 0 then Y0 := 0;
  py := 0;
  if X0 > 12 then X0 := 12; if Y0 > 12 then Y0 := 12;
  X0 := 0;
  for y := 0 to 19 do
  begin
    px := 0;
    for x := 0 to 31 do
    begin
      tile := Zahlen[x + X0, y + Y0];
      case tile of
        $10: begin
          (* PORT (2026-10-17, --overscan): THE EXTRA TILE ROWS MUST NOT CONSUME THE GAME'S RNG.
             Painting one more row of tiles used to pull one Random per $10 tile, which shifted
             RandSeed and with it the whole game: MEASURED with the trace, the ONLY DGROUP byte
             that diverges from the original is DS:0x0A96 (= RandSeed, the pinned 4-B seed), from
             the very tick the level starts.  Rows 0..9 are the original's own window and keep
             Random() verbatim; rows >= 10 (which exist only with the mod) pick the same kind of
             sprinkle deterministically, from the cell's own coordinates. *)
          if (y >= 10) then
          begin
            if ((x * 7 + y * 13) mod 20) > 17 then tile := $2C;
          end
          else if Random($14) > $11 then tile := $2C;
          (* R15 VERBATIM per-site asm (H00A1 precedent): table-only +
             double-push untranscribable in Pascal. BP slots pilot-exact;
             DS moffs + far target db-pinned (all ADDR-masked); mnemonics
             where oracle-proven, db where DIV/masked. *)
          (* PORT P4.1: ByteTab (U1.PAS:87, DS:0x1512) is the $1514/$1512 pair
             of this block; the same tile*16 + FBase*4 index into it, and the
             8-row blitter D08AA_BlitB. *)
          DRV.D08AA_BlitB(ScreenWS.S, ScreenWS.O, px, py,
            ByteTab[tile * 8 + FBase * 2 + 1], ByteTab[tile * 8 + FBase * 2]);
        end;
        $07:
          (* R15 VERBATIM per-site asm (H00A1 precedent): $07 mod-term +
             double-push, no FBase, untranscribable in Pascal. BP slots
             pilot-exact; DS moffs + far target db-pinned (all ADDR-
             masked); mnemonics where oracle-proven, db where DIV/masked. *)
          (* PORT P4.1: the $07 arm over ByteTab. *)
          DRV.D08AA_BlitB(ScreenWS.S, ScreenWS.O, px, py,
            ByteTab[tile * 8 + ((x mod 2) + (y mod 2)) * 2 + 1],
            ByteTab[tile * 8 + ((x mod 2) + (y mod 2)) * 2])
      else
        (* R15 VERBATIM per-site asm (H00A1 precedent): table-only +
           double-push untranscribable in Pascal. BP slots pilot-exact;
           DS moffs + far target db-pinned (all ADDR-masked); mnemonics
           where oracle-proven, db where DIV/masked. *)
        (* PORT P4.1: the default arm over ByteTab. *)
        DRV.D08AA_BlitB(ScreenWS.S, ScreenWS.O, px, py,
          ByteTab[tile * 8 + FBase * 2 + 1], ByteTab[tile * 8 + FBase * 2]);
      end;
      Inc(px);
    end;
    Inc(py, 8);
  end;
  X0 := a - 10; if X0 < 0 then X0 := 0;
  Y0 := b - 5; if Y0 < 0 then Y0 := 0;
  py := 0;
  if X0 > 12 then X0 := 12; if Y0 > 22 then Y0 := 22;
  for y := 0 to HalMapRowsFor(Y0) - 1 do
  begin
    px := $20;
    for x := $10 to $13 do
    begin
      tile := Zahlen[x + X0, y + Y0];
      case tile of
        $10: begin
          (* PORT (2026-10-17, --overscan): THE EXTRA TILE ROWS MUST NOT CONSUME THE GAME'S RNG.
             Painting one more row of tiles used to pull one Random per $10 tile, which shifted
             RandSeed and with it the whole game: MEASURED with the trace, the ONLY DGROUP byte
             that diverges from the original is DS:0x0A96 (= RandSeed, the pinned 4-B seed), from
             the very tick the level starts.  Rows 0..9 are the original's own window and keep
             Random() verbatim; rows >= 10 (which exist only with the mod) pick the same kind of
             sprinkle deterministically, from the cell's own coordinates. *)
          if (y >= 10) then
          begin
            if ((x * 7 + y * 13) mod 20) > 17 then tile := $2C;
          end
          else if Random($14) > $11 then tile := $2C;
          (* R15 VERBATIM per-site asm (H00A1 precedent): table-only +
             double-push untranscribable in Pascal. BP slots pilot-exact;
             DS moffs + far target db-pinned (all ADDR-masked); mnemonics
             where oracle-proven, db where DIV/masked. *)
          (* PORT P4.1: the 4-column strip pass, which indexes SprTab
             (DW:0E9E/0E9C this time). *)
          DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, px, py,
            SprTab[tile * 8 + FBase * 2 + 1], SprTab[tile * 8 + FBase * 2]);
        end;
        $07:
          (* R15 VERBATIM per-site asm (H00A1 precedent): $07 mod-term +
             double-push, no FBase, untranscribable in Pascal. BP slots
             pilot-exact; DS moffs + far target db-pinned (all ADDR-
             masked); mnemonics where oracle-proven, db where DIV/masked. *)
          (* PORT P4.1: the strip pass's $07 arm. *)
          DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, px, py,
            SprTab[tile * 8 + ((x mod 2) + (y mod 2)) * 2 + 1],
            SprTab[tile * 8 + ((x mod 2) + (y mod 2)) * 2])
      else
        (* R15 VERBATIM per-site asm (H00A1 precedent): table-only +
           double-push untranscribable in Pascal. BP slots pilot-exact;
           DS moffs + far target db-pinned (all ADDR-masked); mnemonics
           where oracle-proven, db where DIV/masked. *)
        (* PORT P4.1: the strip pass's default arm. *)
        DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, px, py,
          SprTab[tile * 8 + FBase * 2 + 1], SprTab[tile * 8 + FBase * 2]);
      end;
      Inc(px, 2);
    end;
    Inc(py, $10);
  end;
end;

{ ================= PROC 21 img+0x153e frame 10, C2 0006 ============= }
{ Same px per row and Inc forms as P19, plain blit, no variants at all. }
{ Image zeroes py BEFORE caps. Index terms list shifted/map term LEFT: }
{ FBase*2 is the RIGHT addend of the map product (FBase*4 parks in BX }
{ across the map computation), y-term emits before x-term inside the }
{ map index (V div+0x7A was mapterm-first AX-form). tile var stays for }
{ frame only (image never touches BP-10). }
{ FRESH: NO-SHAPE (V204 fr10 vs C256 fr10, +52). Div+0x7D: image FBase }
{ double-shl (D1 E0 / D1 E0, *4 in BX) + DI-shift map (D3 E7 / 03 FA); }
{ cand single-shl (D1 E0, *2 in BX) + AX-shift (D3 E0 / 03 C2). LEADS: }
{ M-probe FBase*4 source + DI-shift index form (see P19). }
{ R11: inline map exprs flat-to-2-D same as P19; tables kept. }
procedure P21_PaintViewportPlain(X0, Y0, FBase: Integer);
var px, py, y, x, tile: Integer;
begin
  { PORT (2026-10-29, --overscan): the view follows the MOD's viewport, not the original's
    20x10 window.  HalCameraCol/Row keep the miner centred when an axis must scroll, and return
    0 on an axis whose viewport already covers the whole map (1x both axes, 2x horizontal).
    P21 consumes NO Random (its tiles are not variant-selected), so the RNG replay belongs to
    P19 only. }
  X0 := HalCameraCol(X0);
  Y0 := HalCameraRow(Y0);
  py := 0;
  for y := 0 to HalMapRowsFor(Y0) - 1 do
  begin
    px := 0;
    { QUEUE M6: the same column count as P19 (see its note).  P21's tile source is the same
      `Zahlen[x + X0, y + Y0]`, drawn with the plain 16x16 blit and no variants at all. }
    for x := 0 to HalMapColsFor(X0) - 1 do
    begin
      (* R15 VERBATIM per-site asm (H00A1 precedent): single-eval map +
         table + double-push untranscribable in Pascal (13 rounds). BP
         slots pilot-exact; DS moffs + far target db-pinned (all ADDR-
         masked); mnemonics where oracle-proven, db where DIV/masked. *)
       (* PORT P4.1: one call per tile -- `mov ax,FBase / shl ax,1 x2` (= FBase*4),
          `di = (x+X0)*32 + (y+Y0)` (the map index: `mov ax,y / add ax,Y0 /
          mov dx,ax` then `mov ax,x / add ax,X0 / mov di,ax / shl di,5`),
          `mov al,[di+1B52]` = Zahlen[x+X0, y+Y0] zero-extended, then
          `di = tile*16 + FBase*4` and the SprTab word pair. *)
      tile := Zahlen[x + X0, y + Y0];
       DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, px, py,
         SprTab[tile * 8 + FBase * 2 + 1], SprTab[tile * 8 + FBase * 2]);
      Inc(px, 2);
    end;
    Inc(py, $10);
  end;
end;

{ ================= PROC 22 img+0x160a frame 14, C2 0006 ============= }
{ Same a,b first layout as P20, plain split, no variants at all. }
{ Image zeroes py BEFORE caps in both passes. Second pass is 4-col strip. }
{ First pass forces X0 zero after caps: full-width byte pass from col 0. }
{ Same term order as P21 in both passes: shifted/map term LEFT, y-term }
{ before x-term inside the map index (V div+0x8B was AX-form 2-D). }
{ FRESH: NO-SHAPE (V404 fr14 vs C508 fr14, +104). Same BX double-shl + }
{ DI-vs-AX leads as P21 (div+0x8E). Both passes share the fix; probe P21 }
{ first, then mirror to P22. }
{ R11: inline map exprs flat-to-2-D same as P19 (both passes). }
procedure P22_PaintViewportSplit(X0, Y0, FBase: Integer);
var a, b: Integer; px, py, y, x, tile: Integer;
begin
  a := X0; b := Y0;
  X0 := X0 - 20; if X0 < 0 then X0 := 0;
  Y0 := Y0 - 10; if Y0 < 0 then Y0 := 0;
  py := 0;
  if X0 > 12 then X0 := 12; if Y0 > 12 then Y0 := 12;
  X0 := 0;
  for y := 0 to 19 do
  begin
    px := 0;
    for x := 0 to 31 do
    begin
      (* R15 VERBATIM per-site asm (H00A1 precedent): single-eval map +
         table + double-push untranscribable in Pascal. BP slots
         pilot-exact; DS moffs + far target db-pinned (all ADDR-masked);
         mnemonics where oracle-proven, db where DIV/masked. *)
       (* PORT P4.1: P22's first pass, 8-row tiles over ByteTab (DW:1514/1512). *)
      tile := Zahlen[x + X0, y + Y0];
       DRV.D08AA_BlitB(ScreenWS.S, ScreenWS.O, px, py,
         ByteTab[tile * 8 + FBase * 2 + 1], ByteTab[tile * 8 + FBase * 2]);
      Inc(px);
    end;
    Inc(py, 8);
  end;
  X0 := a - 10; if X0 < 0 then X0 := 0;
  Y0 := b - 5; if Y0 < 0 then Y0 := 0;
  py := 0;
  if X0 > 12 then X0 := 12; if Y0 > 22 then Y0 := 22;
  for y := 0 to HalMapRowsFor(Y0) - 1 do
  begin
    px := $20;
    for x := $10 to $13 do
    begin
      (* R15 VERBATIM per-site asm (H00A1 precedent): single-eval map +
         table + double-push untranscribable in Pascal. BP slots
         pilot-exact; DS moffs + far target db-pinned (all ADDR-masked);
         mnemonics where oracle-proven, db where DIV/masked. *)
       (* PORT P4.1: P22's second pass, 16-row tiles over SprTab. *)
      tile := Zahlen[x + X0, y + Y0];
       DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, px, py,
         SprTab[tile * 8 + FBase * 2 + 1], SprTab[tile * 8 + FBase * 2]);
      Inc(px, 2);
    end;
    Inc(py, $10);
  end;
end;

{ ================= PROC 23 img+0x179e frame 0, C2 0006 ============== }
{ Image tests globals direct with cmpb. }
procedure P23_PaintDispatch(X0, Y0, FBase: Integer);
begin
  if FastFlag <> 0 then
    if TogA82A <> 0 then P22_PaintViewportSplit(X0, Y0, FBase)
    else P21_PaintViewportPlain(X0, Y0, FBase)
  else
    if TogA82A <> 0 then P20_PaintViewportB(X0, Y0, FBase)
    else P19_PaintViewportA(X0, Y0, FBase);
end;

{ ================= PROC 24 img+0x17f7 frame 0 ======================= }
{ Image pushes View and Font globals direct. }
procedure P24_DrawStatusGlyph;
begin
  (* PORT P4.1: `push [AA04]/[AA02]` = the Dst pointer (ScreenPtr), `xor ax,ax /
     push ax` + `mov ax,$A0 / push ax` = XOff 0 / W_A $A0, and `push FontBase1 /
     push FontBase0` = the Src far pointer's two words, in the (seg, ofs) push
     order D0988_BumpAlloc wrote them (seg at 0x1506, ofs at 0x1504 -- DRV.PAS:1079),
     resolved through HalFarPtr exactly as D0988_BumpAlloc reads U6 itself. *)
  DRV.D08CD_GlyphBlit(ScreenPtr, 0, $A0, HalFarPtr(FontBase1, FontBase0));
end;

{ ================= PROC 25 img+0x181f frame 0, FAR ================== }
{ Image value CursorY*32+CursorX via 2-D Map[CursorY, CursorX], X first in AX }
{ and the scaled Y term in DI. Diagonals short-circuit compare by compare. }
{ Test is <= with sound page as fallthrough and east page as ja target. }
procedure P25_TileTickA; far;
begin
  if DisplayMap[CursorY, CursorX] = 0 then
    DisplayMap[CursorY, CursorX] := P02_BagSum($13) + $46;
  Dec(DisplayMap[CursorY, CursorX]);
  if DisplayMap[CursorY, CursorX] <= $28 then
  begin
    if SoundFlag <> 0 then DRV.Drv1E96_SoundSet(2, 10000, 5000, 1);
    Zahlen[CursorY, CursorX] := $1C;
  end
  else
  begin
    if Zahlen[CursorY, CursorX + 1] = $0F then
    begin
      Zahlen[CursorY, CursorX + 1] := $1B;
      DisplayMap[CursorY, CursorX + 1]
      := DisplayMap[CursorY, CursorX];
      Zahlen[CursorY, CursorX] := $0F;
    end
    else if (Zahlen[CursorY - 1, CursorX + 1] = $0F)
      and (Zahlen[CursorY - 1, CursorX] = $0F) then
    begin
      Zahlen[CursorY - 1, CursorX + 1] := $1B;
      DisplayMap[CursorY - 1, CursorX + 1]
      := DisplayMap[CursorY, CursorX];
      Zahlen[CursorY, CursorX] := $0F;
    end
    else if (Zahlen[CursorY + 1, CursorX + 1] = $0F)
      and (Zahlen[CursorY + 1, CursorX] = $0F) then
    begin
      Zahlen[CursorY + 1, CursorX + 1] := $1B;
      DisplayMap[CursorY + 1, CursorX + 1]
      := DisplayMap[CursorY, CursorX];
      Zahlen[CursorY, CursorX] := $0F;
    end;
  end;
end;

{ ================= G2 wave first half P26-P38 VERBATIM from /tmp/pilots/g2/G2.PAS ================ }
{ Rewire-only: G2 globals -> U1 exact spelling per /tmp/link_manifest.md + U1.PAS decls; }
{ G2U.Drv1E96_Sound -> existing local D1E96_Sound shim (forwards to DRV.Drv1E96_SoundSet); }
{ Ext0039_BagSum -> existing P02_BagSum. No new shims. No invented symbols. }

{ ================= PROC 26 G2 0x1A15 frame 0, FAR ================= }
procedure P26_TileTickB; far;
begin
  Dec(DisplayMap[CursorY, CursorX]);
  if DisplayMap[CursorY, CursorX] <= $18 then
    if (Tick and 3) = 3 then
    begin
      Zahlen[CursorY, CursorX] := $1D;
      if SoundFlag <> 0 then
        DRV.Drv1E96_SoundSet(5, 10000, 5000, 1);
    end;
end;

{ ================= PROC 27 G2 0x1A7F frame 0, FAR ================= }
procedure P27_TileTickC; far;
begin
  Dec(DisplayMap[CursorY, CursorX]);
  if (Tick and 3) = 3 then
  begin
    Zahlen[CursorY, CursorX] := $03;
    if SoundFlag <> 0 then
      DRV.Drv1E96_SoundSet(10, 10000, 5000, 1);
  end;
end;

{ ================= PROC 28 G2 0x1AD5 frame 0, FAR ================= }
procedure P28_TileTickD; far;
begin
  if (Tick and 1) = 0 then
    if Zahlen[CursorY - 1, CursorX] = $0F then
      Zahlen[CursorY - 1, CursorX] := $10;
end;

{ ================= PROC 29 G2 0x1B17 frame 0, FAR ================= }
procedure P29_RollLeft; far;
begin
  if TrailMap[CursorY, CursorX - 1] <> 0 then Exit;
  if Zahlen[CursorY + 1, CursorX - 1] <> $0F then Exit;
  if ((CursorX - 1) = CheckpointX) and (CursorY = CheckpointY) then
    Inc(CheckpointY);
  Zahlen[CursorY + 1, CursorX - 1] :=
    Zahlen[CursorY, CursorX - 1];
  DisplayMap[CursorY + 1, CursorX - 1] :=
    DisplayMap[CursorY, CursorX - 1];
  Zahlen[CursorY, CursorX - 1] := $0F;
  TrailMap[CursorY + 1, CursorX - 1] := 1;
end;

{ ================= PROC 30 G2 0x1BE8 frame 0, FAR ================= }
procedure P30_ConvertWest; far;
begin
  if TileFlag[Zahlen[CursorY, CursorX - 1]] <> 0 then
  begin
    Zahlen[CursorY, CursorX - 1] := $18;
    DisplayMap[CursorY, CursorX - 1] := $02;
  end;
  if ((CursorX - 1) = CheckpointX) and (CheckpointY = CursorY) then
    DeathFlag := 1;
end;

{ ================= PROC 31 G2 0x1C50 frame 0, FAR ================= }
procedure P31_ConvertWest_b; far;
begin
  if TileFlag[Zahlen[CursorY, CursorX - 1]] <> 0 then
  begin
    Zahlen[CursorY, CursorX - 1] := $18;
    DisplayMap[CursorY, CursorX - 1] := $02;
  end;
  if ((CursorX - 1) = CheckpointX) and (CheckpointY = CursorY) then
    DeathFlag := 1;
end;

{ ================= PROC 32 G2 0x1CB8 frame 0, FAR ================= }
procedure P32_ConvertWest_c; far;
begin
  if TileFlag[Zahlen[CursorY, CursorX - 1]] <> 0 then
  begin
    Zahlen[CursorY, CursorX - 1] := $18;
    DisplayMap[CursorY, CursorX - 1] := $02;
  end;
  if ((CursorX - 1) = CheckpointX) and (CheckpointY = CursorY) then
    DeathFlag := 1;
end;

{ ================= PROC 33 G2 0x1D20 frame 0, FAR ================= }
procedure P33_ConvertWest_d; far;
begin
  if TileFlag[Zahlen[CursorY, CursorX - 1]] <> 0 then
  begin
    Zahlen[CursorY, CursorX - 1] := $18;
    DisplayMap[CursorY, CursorX - 1] := $02;
  end;
  if ((CursorX - 1) = CheckpointX) and (CheckpointY = CursorY) then
    DeathFlag := 1;
end;

{ ================= PROC 34 G2 0x1D88 frame 0, FAR ================= }
procedure P34_ConvertWest_e; far;
begin
  if TileFlag[Zahlen[CursorY, CursorX - 1]] <> 0 then
  begin
    Zahlen[CursorY, CursorX - 1] := $18;
    DisplayMap[CursorY, CursorX - 1] := $02;
  end;
  if ((CursorX - 1) = CheckpointX) and (CheckpointY = CursorY) then
    DeathFlag := 1;
end;

{ ================= PROC 35 G2 0x1DF0 frame 0, FAR ================= }
procedure P35_ConvertWest_f; far;
begin
  if TileFlag[Zahlen[CursorY, CursorX - 1]] <> 0 then
  begin
    Zahlen[CursorY, CursorX - 1] := $18;
    DisplayMap[CursorY, CursorX - 1] := $02;
  end;
  if ((CursorX - 1) = CheckpointX) and (CheckpointY = CursorY) then
    DeathFlag := 1;
end;

{ ================= PROC 36 G2 0x1E58 frame 0, FAR ================= }
procedure P36_TileTickE; far;
begin
  if SoundFlag <> 0 then
    DRV.Drv1E96_SoundSet(5, 1000, $FFCE, 1);
  if Zahlen[CursorY - 1, CursorX + 1] = $0F then
  begin
    Zahlen[CursorY, CursorX] := $29;
    Zahlen[CursorY - 1, CursorX + 1] := $10;
  end
  else if Zahlen[CursorY + 1, CursorX + 1] = $0F then
  begin
    Zahlen[CursorY, CursorX] := $29;
    Zahlen[CursorY + 1, CursorX + 1] := $10;
  end;
end;

{ ================= PROC 37 G2 0x1F06 frame 16, FAR ================= }
procedure P37_BombFuseTick; far;
var YY, XX, Y0, Y1, X0, X1 : Integer;
begin
  if DisplayMap[CursorY, CursorX] = 0 then
    DisplayMap[CursorY, CursorX] := P02_BagSum($31) + 10;
  Dec(DisplayMap[CursorY, CursorX]);
  if SoundFlag <> 0 then
    DRV.Drv1E96_SoundSet(1, 30000, 1, 1);
  if DisplayMap[CursorY, CursorX] = 0 then
  begin
    Y0 := CursorY - 1 - 1;
    if Y0 < 1 then Y0 := 1;
    Y1 := CursorY + 1 + 1;
    if Y1 > 30 then Y1 := 30;
    X0 := CursorX - 1 - 1;
    if X0 < 1 then X0 := 1;
    X1 := CursorX + 1 + 1;
    if X1 > 30 then X1 := 30;
    for YY := Y0 to Y1 do
      for XX := X0 to X1 do
      begin
        Zahlen[YY, XX] := $18;
        DisplayMap[YY, XX] := $04;
      end;
    for YY := CursorY - 1 to CursorY + 1 do
      for XX := CursorX - 1 to CursorX + 1 do
      begin
        Inc(DisplayMap[YY, XX], 3);
      end;
    if (CheckpointY >= Y0) and (CheckpointY <= Y1) and
       (CheckpointX >= X0) and (CheckpointX <= X1) then
      DeathFlag := 1;
  end
  else
  begin
    if Zahlen[CursorY, CursorX + 1] = $0F then
    begin
      Zahlen[CursorY, CursorX + 1] := $22;
      DisplayMap[CursorY, CursorX + 1] :=
        DisplayMap[CursorY, CursorX];
      Zahlen[CursorY, CursorX] := $0F;
    end
    else if (Zahlen[CursorY - 1, CursorX + 1] = $0F) and
            (Zahlen[CursorY - 1, CursorX] = $0F) then
    begin
      Zahlen[CursorY - 1, CursorX + 1] := $22;
      DisplayMap[CursorY - 1, CursorX + 1] :=
        DisplayMap[CursorY, CursorX];
      Zahlen[CursorY, CursorX] := $0F;
    end
    else if (Zahlen[CursorY + 1, CursorX + 1] = $0F) and
            (Zahlen[CursorY + 1, CursorX] = $0F) then
    begin
      Zahlen[CursorY + 1, CursorX + 1] := $22;
      DisplayMap[CursorY + 1, CursorX + 1] :=
        DisplayMap[CursorY, CursorX];
      Zahlen[CursorY, CursorX] := $0F;
    end;
  end;
end;

{ ---- p84: census 0x2214 (113 B, far, no callers = VecTab slot $18) BODY
  PORTED.  Measured from the target: `decb 0x1F52(%di)` (DisplayMap, U1 idx12),
  `cmpb $1,0x1F52(%di)` + jae = `DisplayMap[..] < 1`, `movb $0xF,0x1B52(%di)`
  (Zahlen, idx11), `movb $0,0x1F52(%di)`, `cmpb $0,0xA75C` (SoundFlag, idx21),
  lcall 3771:1E96 with pushes 3/0x7D00/2/0xFC18.  Index idiom is the same
  2-D form the p38 sibling uses (CursorY shl 5 + CursorX). ---- }
procedure Tile18_2214; far;
begin
  Dec(DisplayMap[CursorY, CursorX]);
  if DisplayMap[CursorY, CursorX] < 1 then
  begin
    Zahlen[CursorY, CursorX] := $0F;
    DisplayMap[CursorY, CursorX] := 0;
    if SoundFlag <> 0 then
      DRV.Drv1E96_SoundSet(3, $7D00, 2, $FC18);
  end;
end;

{ ================= PROC 39 G2 0x2285 frame 8, FAR ================= }
procedure P39_PickupScan; far;
var XX, YY : Integer;
begin
  if DisplayMap[CursorY, CursorX] = 0 then
    DisplayMap[CursorY, CursorX] := P02_BagSum(3) + 10;
  Dec(DisplayMap[CursorY, CursorX]);
  if SoundFlag <> 0 then
    DRV.Drv1E96_SoundSet(1, 30000, 1, 1);
  if DisplayMap[CursorY, CursorX] <> $04 then Exit;
  Zahlen[CursorY, CursorX] := $18;
  for YY := CursorY - 1 to CursorY + 1 do
    for XX := CursorX - 1 to CursorX + 1 do
    begin
      if YY <> 0 then
        if YY <> $1F then
          if XX <> 0 then
            if XX <> $1F then
            begin
              if (YY = CheckpointY) and (XX = CheckpointX) then
                DeathFlag := 1;
              case Zahlen[YY, XX] of
                $11:
                begin
                  DisplayMap[YY, XX] := $05;
                  Zahlen[YY, XX] := $17;
                end;
                $17:
                begin
                  if DisplayMap[YY, XX] > $05 then
                    DisplayMap[YY, XX] := $05;
                end;
                else
                begin
                  Zahlen[YY, XX] := $18;
                  DisplayMap[YY, XX] := $04;
                end;
              end;
            end;
    end;
end;

{ ================= PROC 40 G2 0x242A frame 0, FAR ================= }
procedure P40_RollRight; far;
begin
  if Zahlen[CursorY, CursorX + 1] = $0F then
  begin
    Zahlen[CursorY, CursorX + 1] := $10;
    Zahlen[CursorY, CursorX] := $0F;
  end
  else if (Zahlen[CursorY - 1, CursorX + 1] = $0F) and
          (Zahlen[CursorY - 1, CursorX] = $0F) then
  begin
    Zahlen[CursorY - 1, CursorX + 1] := $10;
    Zahlen[CursorY, CursorX] := $0F;
  end
  else if (Zahlen[CursorY + 1, CursorX + 1] = $0F) and
          (Zahlen[CursorY + 1, CursorX] = $0F) then
  begin
    Zahlen[CursorY + 1, CursorX + 1] := $10;
    Zahlen[CursorY, CursorX] := $0F;
  end
  else if Zahlen[CursorY - 1, CursorX + 1] = $29 then
  begin
    Zahlen[CursorY, CursorX] := $0F;
    Zahlen[CursorY - 1, CursorX + 1] := $2B;
  end
  else if Zahlen[CursorY + 1, CursorX + 1] = $29 then
  begin
    Zahlen[CursorY, CursorX] := $0F;
    Zahlen[CursorY + 1, CursorX + 1] := $2B;
  end;
end;

{ ================= PROC 41 G2 0x25B1 frame 0, FAR ================= }
procedure P41_RollRight_b; far;
begin
  if Zahlen[CursorY, CursorX + 1] = $0F then
  begin
    Zahlen[CursorY, CursorX + 1] := $41;
    Zahlen[CursorY, CursorX] := $0F;
  end
  else if (Zahlen[CursorY - 1, CursorX + 1] = $0F) and
          (Zahlen[CursorY - 1, CursorX] = $0F) then
  begin
    Zahlen[CursorY - 1, CursorX + 1] := $41;
    Zahlen[CursorY, CursorX] := $0F;
  end
  else if (Zahlen[CursorY + 1, CursorX + 1] = $0F) and
          (Zahlen[CursorY + 1, CursorX] = $0F) then
  begin
    Zahlen[CursorY + 1, CursorX + 1] := $41;
    Zahlen[CursorY, CursorX] := $0F;
  end;
end;

{ ================= PROC 42 G2 0x26AE frame 0, FAR ================= }
procedure P42_RollRightCost; far;
begin
  TmpAA00 := Zahlen[CursorY, CursorX + 1];
  if ((CursorY = CheckpointY) and (CursorX + 1 = CheckpointX)) or (TileCost[TmpAA00] <> 0) then
  begin
    Zahlen[CursorY, CursorX + 1] := $41;
    Zahlen[CursorY, CursorX] := $0F;
    if (CursorY = CheckpointY) and (CursorX + 1 = CheckpointX) then
      DeathFlag := 1;
    Exit;
  end;
  TmpAA00 := Zahlen[CursorY - 1, CursorX + 1];
  if (TileCost[TmpAA00] <> 0) and (Zahlen[CursorY - 1, CursorX] = $0F) then
  begin
    Zahlen[CursorY - 1, CursorX + 1] := $41;
    Zahlen[CursorY, CursorX] := $0F;
    if (CursorY - 1 = CheckpointY) and (CursorX + 1 = CheckpointX) then
      DeathFlag := 1;
    Exit;
  end;
  TmpAA00 := Zahlen[CursorY + 1, CursorX + 1];
  if (TileCost[TmpAA00] <> 0) and (Zahlen[CursorY + 1, CursorX] = $0F) then
  begin
    Zahlen[CursorY + 1, CursorX + 1] := $41;
    Zahlen[CursorY, CursorX] := $0F;
    if (CursorY + 1 = CheckpointY) and (CursorX + 1 = CheckpointX) then
      DeathFlag := 1;
    Exit;
  end;
  if SoundFlag <> 0 then
    DRV.Drv1E96_SoundSet(5, 10000, $FE0C, 1);
  Zahlen[CursorY, CursorX] := $08;
end;

{ ================= PROC 43 G2 0x2866 frame 0, FAR ================= }
procedure P43_TileStep_A; far;
begin
  if ((CursorY = CheckpointY) and (CursorX + 1 = CheckpointX)) or
     (TileCost[Zahlen[CursorY, CursorX + 1]] <> 0) then
  begin
    Zahlen[CursorY, CursorX + 1] := $02;
    Zahlen[CursorY, CursorX] := $0F;
    if (CursorY = CheckpointY) and (CursorX + 1 = CheckpointX) then
      DeathFlag := 1;
    Exit;
  end;
  if (Zahlen[CursorY - 1, CursorX] = $0F) and
     (Zahlen[CursorY - 1, CursorX + 1] = $0F) then
  begin
    Zahlen[CursorY - 1, CursorX + 1] := $02;
    Zahlen[CursorY, CursorX] := $0F;
    Exit;
  end;
  if (Zahlen[CursorY + 1, CursorX] = $0F) and
     (Zahlen[CursorY + 1, CursorX + 1] = $0F) then
  begin
    Zahlen[CursorY + 1, CursorX + 1] := $02;
    Zahlen[CursorY, CursorX] := $0F;
    Exit;
  end;
  if ((CursorY - 1 = CheckpointY) and (CursorX = CheckpointX)) or
     (TileCost[Zahlen[CursorY - 1, CursorX]] <> 0) then
  begin
    Zahlen[CursorY - 1, CursorX] := $02;
    Zahlen[CursorY, CursorX] := $0F;
    if (CursorY - 1 = CheckpointY) and (CursorX = CheckpointX) then
      DeathFlag := 1;
    Exit;
  end;
  if ((CursorY + 1 = CheckpointY) and (CursorX = CheckpointX)) or
     (TileCost[Zahlen[CursorY + 1, CursorX]] <> 0) then
  begin
    Zahlen[CursorY + 1, CursorX] := $42;
    Zahlen[CursorY, CursorX] := $0F;
    if (CursorY + 1 = CheckpointY) and (CursorX = CheckpointX) then
      DeathFlag := 1;
  end;
end;

{ ================= PROC 44 G2 0x2A81 frame 0, FAR ================= }
procedure P44_TilePut_02; far;
begin
  Zahlen[CursorY, CursorX] := $02;
end;

{ ================= PROC 45 G2 0x2A9F frame 0, FAR ================= }
procedure P45_TileRule_44_43; far;
begin
  if (Zahlen[CursorY + 1, CursorX] = $0F) or
     (((CursorY + 1) = CheckpointY) and (CursorX = CheckpointX)) then
  begin
    Zahlen[CursorY + 1, CursorX] := $44;
    Zahlen[CursorY, CursorX] := $0F;
    if ((CursorY + 1) = CheckpointY) and (CursorX = CheckpointX) then
      DeathFlag := 1;
  end
  else
    Zahlen[CursorY, CursorX] := $43;
end;

{ ================= PROC 46 G2 0x2B29 frame 0, FAR ================= }
procedure P46_TileRule_43_00; far;
begin
  if (Zahlen[CursorY - 1, CursorX] = $0F) or
     (((CursorY - 1) = CheckpointY) and (CursorX = CheckpointX)) then
  begin
    Zahlen[CursorY - 1, CursorX] := $43;
    Zahlen[CursorY, CursorX] := $0F;
    if ((CursorY - 1) = CheckpointY) and (CursorX = CheckpointX) then
      DeathFlag := 1;
  end
  else
    Zahlen[CursorY, CursorX] := $00;
end;

{ ================= PROC 47 G2 0x2BB3 frame 0, FAR ================= }
procedure P47_TilePut_00; far;
begin
  Zahlen[CursorY, CursorX] := $00;
end;

{ ================= PROC 48 G2 0x2BD1 frame 4, FAR ================= }
procedure P48_InputStep; far;
var LY, LX : Integer;
begin
  TrailMap[CursorY, CursorX] := 1;
  LY := CursorY;
  LX := CursorX;
  { FRAG-EXACT 2026-10-12 P48: G2 Ext0039 returns Integer (signed JLE 7E);
    tree P02 returns Word (unsigned JBE 76, wire div+0x35). Integer() cast is
    same-size no-op, forces signed >0 (09 C0 7E) = G2 bytes, ADDR-masked.
    TrailMap/Checkpoint/P02 verified same-shape (32x32B DI / Integer cmp /
    near E8, moffs+disp ADDR-masked). No functional change (BagSum 0/1). }
  if Integer(P02_BagSum(1)) > 0 then
  begin
    if Integer(P02_BagSum(1)) > 0 then
    begin
      if LY < $1F then Inc(LY);
    end
    else
      if LY > 0 then Dec(LY);
  end
  else
  begin
    if Integer(P02_BagSum(1)) > 0 then
    begin
      if LX < $1F then Inc(LX);
    end
    else
      if LX > 0 then Dec(LX);
  end;
  if Zahlen[LY, LX] = $0F then
  begin
    Zahlen[LY, LX] := $30;
    Zahlen[CursorY, CursorX] := $0F;
    TrailMap[LY, LX] := 1;
  end;
  if (LY = CheckpointY) and (LX = CheckpointX) then
  begin
    Dec(Prozent, 2);
    if Prozent < 0 then
    begin
      Prozent := 0;
      DeathFlag := 1;
    end;
  end;
end;

{ ================= PROC 49 G2 0x2CBC frame 0, FAR ================= }
procedure P49_TileRule_04_45; far;
begin
  if (Zahlen[CursorY, CursorX - 1] = $0F) or
     ((CursorY = CheckpointY) and (CursorX - 1 = CheckpointX)) then
  begin
    TrailMap[CursorY, CursorX - 1] := 1;
    Zahlen[CursorY, CursorX - 1] := $04;
    Zahlen[CursorY, CursorX] := $0F;
    if (CursorY = CheckpointY) and (CursorX - 1 = CheckpointX) then
      DeathFlag := 1;
  end
  else
    Zahlen[CursorY, CursorX] := $45;
end;

{ ================= PROC 50 G2 0x2D55 frame 0, FAR ================= }
procedure P50_TileRule_45_04; far;
begin
  if (Zahlen[CursorY, CursorX + 1] = $0F) or
     ((CursorY = CheckpointY) and (CursorX + 1 = CheckpointX)) then
  begin
    TrailMap[CursorY, CursorX + 1] := 1;
    Zahlen[CursorY, CursorX + 1] := $45;
    Zahlen[CursorY, CursorX] := $0F;
    if (CursorY = CheckpointY) and (CursorX + 1 = CheckpointX) then
      DeathFlag := 1;
  end
  else
    Zahlen[CursorY, CursorX] := $04;
end;
{ ================= G3 wave first half P51-P67 VERBATIM from /tmp/pilots/g3/G3.PAS ================ }
{ Rewire-only: G3 globals -> U1 exact spelling per /tmp/link_manifest.md + U1.PAS decls: }
{ Shadow->DisplayMap, Workmap->TrailMap, CurX/Y->CursorX/Y, ChkRow/Col->CheckpointY/X, }
{ LevelIdx->Level, TntCnt->TntFlag, BombeCnt->BombeFlag, SpareFlag->Freeze, MoveCnt->Tick, }
{ SoundOn->SoundFlag, FlagA8F8/FlagA95E/LevelNames/VecTab/Zahlen/Score(HW)/Prozent/DeathFlag/ }
{ StatusBits/AnimCode/AuxA9F6/StashB/LiveX/Y/HiscoreOfs/Seg/ScreenPtr/ScreenWS unchanged (shared); }
{ BlitWE/WF->W0F22/W0F20 uniform (per-site pair selection OPEN, moffs ADDR-masked); }
{ asm dw LevelIdx/TntCnt/BombeCnt/ChkRow/ChkCol/MoveCnt->$AA/Level/TntFlag/BombeFlag/Checkpoint/Tick; }
{ asm $19E4/$19E2->$AA04/$AA02 (VALLEY ScreenWS DS). }
{ G3U.Drv1E96_Sound->D1E96_Sound; Drv06FF_Clear->D06FF_SplitBlit; Drv0887_Blit->D0887_WordBlit; }
{ Drv0BBD_Attr->D0BBD_Mask; Drv0D8A_Text->D0D8A_TextDraw; Drv026D_Show->D026D_VgaTweak; }
{ Drv1F11_Pad->D1F11_MakeStr; Drv07B3_Box->D07B3_SpriteBlit; Drv19EA_Key->D19EA_Key; }
{ Rnd39->P02_BagSum (same 0039 slot). P08/P09 verified present (P08_Encode/P09_Decode), }
{ reused by shape (not called in P51-P67, no dupes). New program-local shims below. }

{ (Tile24_1B17..Tile45_2D55 stubs deleted, see note above) }

{ ---- G3U Drv* shims deleted (all sites call DRV direct) ---- }

{ ---- G3U Drv* shims deleted (Unit0E04/Unit0631 -> U2/U1 DataPtr direct) ---- }

{ ---- p84: the three G3 `Ext*` STAND-IN shims are DELETED (dead-strip trap).
  Ext06BB/Ext179E/Ext108C were stand-ins for real procs this tree already
  declares (P10_MakeCodeword = census 0x06BB, P23_PaintDispatch = 0x179E,
  P18_PollKeys = 0x108C). Every G3 call site was measured in the TARGET:
  the near-call target of each site is the real proc, and the call byte
  shape (E8+disp16, or the pushes that precede it) is identical, so naming
  the real proc restores the target's call graph and un-dead-strips the
  bodies. Sites rewired: P66_GameOverSummary asm `call Ext06BB`,
  P67_TimedSequence asm `call Ext179E`/`call Ext108C`,
  P70_MainLoop `Ext179E(...)`/`Ext108C(@StatusBits)`,
  P76_LevelRunner `Ext179E(...)`/`Ext108C(@W5)`. ---- }

{ ================= PROC 51 G3 0x2DEE frame 0, FAR ================= }
procedure P51_BigTileSweep; far;
label DecTail;
begin
  if DisplayMap[CursorY, CursorX] = 0 then
  begin
    AuxA9F6 := 0;
    if CursorY > CheckpointY then
    begin
      if (FlagA8F8[Zahlen[CursorY - 1, CursorX]] <> 0) or
         ((CursorY - 1 = CheckpointY) and (CursorX = CheckpointX)) then
      begin
        Zahlen[CursorY - 1, CursorX] := $03;
        DisplayMap[CursorY - 1, CursorX] := $02;
        Zahlen[CursorY, CursorX] := $0F;
        DisplayMap[CursorY, CursorX] := $00;
        AuxA9F6 := 1;
        if CursorY - 1 = CheckpointY then
          if CursorX = CheckpointX then DeathFlag := 1;
      end;
    end;
    if CursorY < CheckpointY then
    begin
      if (FlagA8F8[Zahlen[CursorY + 1, CursorX]] <> 0) or
         ((CursorY + 1 = CheckpointY) and (CursorX = CheckpointX)) then
      begin
        Zahlen[CursorY + 1, CursorX] := $46;
        DisplayMap[CursorY + 1, CursorX] := $02;
        Zahlen[CursorY, CursorX] := $0F;
        DisplayMap[CursorY, CursorX] := $00;
        AuxA9F6 := 3;
        if CursorY + 1 = CheckpointY then
          if CursorX = CheckpointX then DeathFlag := 1;
      end;
    end;
    if AuxA9F6 = 0 then
    begin
      if CursorX > CheckpointX then
      begin
        if (FlagA8F8[Zahlen[CursorY, CursorX - 1]] <> 0) or
           ((CursorY = CheckpointY) and (CursorX - 1 = CheckpointX)) then
        begin
          Zahlen[CursorY, CursorX - 1] := $46;
          DisplayMap[CursorY, CursorX - 1] := $02;
          Zahlen[CursorY, CursorX] := $0F;
          DisplayMap[CursorY, CursorX] := $00;
          AuxA9F6 := 2;
          if CursorY = CheckpointY then
            if CursorX - 1 = CheckpointX then DeathFlag := 1;
        end;
      end;
      if CursorX < CheckpointX then
      begin
        if (FlagA8F8[Zahlen[CursorY, CursorX + 1]] <> 0) or
           ((CursorY = CheckpointY) and (CursorX + 1 = CheckpointX)) then
        begin
          Zahlen[CursorY, CursorX + 1] := $03;
          DisplayMap[CursorY, CursorX + 1] := $02;
          Zahlen[CursorY, CursorX] := $0F;
          DisplayMap[CursorY, CursorX] := $00;
          if CursorY = CheckpointY then
            if CursorX + 1 = CheckpointX then DeathFlag := 1;
        end;
      end;
    end;
    (* PORT P4.1: the target's `cmp word ptr [AuxA9F6],0 / jne @@P51T / @@P51T:`
       is a shape-only block -- both paths land on the same label, so it has no
       effect at all and the port drops it. *)
  end
  else
  DecTail:
    Dec(DisplayMap[CursorY, CursorX]);
end;

{ ================= PROC 52 G3 0x30D4 frame 0, FAR ================= }
procedure P52_TilePut_03; far;
begin
  Zahlen[CursorY, CursorX] := $03;
end;

{ ================= PROC 53 G3 0x30F2 frame 0, near ================= }
{ Types hoisted to locals (program decl section closed after G1 shims). }
{ TFarTile far via local $F region; TTileProc/TByteMap/PByteMap dropped }
{ (unused); P53Call dropped (declared-unused, VALLEY-never-had) — FLAGGED. }
procedure P53_ScanDispatch;
{$F+}
type
  TFarTile = procedure;
  PTileTab = ^TTileTab;
  TTileTab = array[0..255] of TFarTile;
{$F-}
begin
  for CursorX := $1F downto 1 do
    for CursorY := 1 to $1E do
      if TrailMap[CursorY, CursorX] = 0 then
        PTileTab(@VecTab)^[Zahlen[CursorY, CursorX]]();  (* PORT P4.1: TP6 call-through-table form; FPC needs the explicit () *)
  FillChar(TrailMap, $0400, Chr(0));
end;

{ ================= PROC 54 G3 0x3166 frame 0, FAR (stub) ================= }
procedure P54_Stub; far;
begin
end;

{ ================= PROC 55 G3 0x3172 frame 2, near ================= }
procedure P55_InitJumpTables;
var I: Word;
begin
  for I := 0 to $FF do VecTab[I] := @P54_Stub;
  VecTab[$1B] := @P25_TileTickA;
  VecTab[$1C] := @P26_TileTickB;
  VecTab[$1D] := @P27_TileTickC;
  VecTab[$1F] := @P28_TileTickD;
  VecTab[$22] := @P37_BombFuseTick;
  VecTab[$05] := @P30_ConvertWest;
  VecTab[$2D] := @P31_ConvertWest_b;
  VecTab[$2E] := @P32_ConvertWest_c;
  VecTab[$2F] := @P33_ConvertWest_d;
  VecTab[$34] := @P34_ConvertWest_e;
  VecTab[$35] := @P35_ConvertWest_f;
  VecTab[$2B] := @P36_TileTickE;
  VecTab[$18] := @Tile18_2214;
  VecTab[$24] := @P29_RollLeft;
  VecTab[$25] := @P29_RollLeft;
  VecTab[$26] := @P29_RollLeft;
  VecTab[$17] := @P39_PickupScan;
  VecTab[$10] := @P40_RollRight;
  VecTab[$08] := @P41_RollRight_b;
  VecTab[$41] := @P42_RollRightCost;
  VecTab[$02] := @P43_TileStep_A;
  VecTab[$42] := @P44_TilePut_02;
  VecTab[$00] := @P45_TileRule_44_43;
  VecTab[$43] := @P46_TileRule_43_00;
  VecTab[$44] := @P47_TilePut_00;
  VecTab[$30] := @P48_InputStep;
  VecTab[$04] := @P49_TileRule_04_45;
  VecTab[$45] := @P50_TileRule_45_04;
  VecTab[$03] := @P51_BigTileSweep;
  VecTab[$46] := @P52_TilePut_03;
end;

{ ================= PROC 56 G3 0x3330 frame 0, near ================= }
procedure P56_ClearLiveCell;
begin
  if LiveX <> 0 then
  begin
    if LiveY <> 0 then
    begin
      if Zahlen[LiveX, LiveY] = $0F then
      begin
        Zahlen[LiveX, LiveY] := StashB;
        DisplayMap[LiveX, LiveY] := $00;
        LiveX := 0;
        LiveY := 0;
      end;
    end;
  end;
end;

{ ================= PROC 57 G3 0x338F frame 6, near (2000B state machine) ================= }
procedure P57_GameStateMachine;
label RestorePath, FunnelA, FunnelB, ProcExit;
var SavedRow, SavedCol, State: Word;
    TileByte: Byte;   (* PORT P4.1: the dispatch chain's AL -- Zahlen[
                         CheckpointY, CheckpointX], read ONCE *)
begin
  if DeathFlag = 1 then goto ProcExit;
  SavedRow := CheckpointY;
  SavedCol := CheckpointX;
  if (StatusBits and $02) <> 0 then
  begin
    if SoundFlag <> 0 then DRV.Drv1E96_SoundSet(1, 3000, 3, 500);
    Dec(CheckpointX);
    State := 2;
  end
  else if (StatusBits and $08) <> 0 then
  begin
    if SoundFlag <> 0 then DRV.Drv1E96_SoundSet(1, 3000, 3, 500);
    Inc(CheckpointX);
    State := 4;
  end
  else if (StatusBits and $01) <> 0 then
  begin
    if SoundFlag <> 0 then DRV.Drv1E96_SoundSet(1, 3000, 3, 500);
    Dec(CheckpointY);
    State := 1;
  end
  else if (StatusBits and $04) <> 0 then
  begin
    if SoundFlag <> 0 then DRV.Drv1E96_SoundSet(1, 3000, 3, 500);
    Inc(CheckpointY);
    State := 3;
  end
  else State := 0;
  case State of
    1: AnimCode := $0B;
    2: AnimCode := $15;
    3: AnimCode := $14;
    4: AnimCode := $0C;
  else
  begin AnimCode := $0E; goto ProcExit; end;
  end;
  (* p150/A12: the target's own dispatch.  DLT-A (the eight dead
     `jmp <after_case>` epilogues TP 6.0 will not drop), DLT-B (the $07
     branch tests State as a `case`) and DLT-C (the empty $08 branch's
     inverted test) are ONE region: 18 db-pins + 3 jump forms, 259 B,
     byte-identical to target main 0x34BD..0x35C0 (probe PU150A). *)
  (* PORT P4.1: the target's own dispatch chain (main 0x34BD..0x35C0).  AL is
     Zahlen[CheckpointY, CheckpointX] (`mov di,CheckpointY / shl di,cl(5) /
     add di,ax(CheckpointX) / mov al,[di+0x1B52]`), read ONCE, and every arm
     ends in `jmp ProcExit` except $08, which falls through to the State case
     below.  The $10/$19 arms are the two SCORE pickups (Drv1E96_SoundSet(5,
     1000, 500, 1) + the 32-bit `add [Score],1 / adc [Score+2],0`);
     $03/$05/$00/$43/$02 all set DeathFlag; $07 re-uses State; `jmp RestorePath`
     is the only arm that reaches the label. *)
  TileByte := Zahlen[CheckpointY, CheckpointX];
  if TileByte = $0F then goto ProcExit;
  if TileByte = $07 then
  begin
    if State = 1 then AnimCode := $09
    else if State = 3 then AnimCode := $12;
    goto ProcExit;
  end;
  if (TileByte = $10) or (TileByte = $19) then
  begin
    if SoundFlag <> 0 then DRV.Drv1E96_SoundSet(5, 1000, 500, 1);
    Inc(Score);
    goto ProcExit;
  end;
  if TileByte = $11 then
  begin
    Inc(TntFlag);
    goto ProcExit;
  end;
  if TileByte = $23 then
  begin
    Inc(BombeFlag);
    goto ProcExit;
  end;
  if TileByte = $36 then
  begin
    if SoundFlag <> 0 then DRV.Drv1E96_SoundSet(5, 1000, 500, 1);
    Inc(Prozent, 10);
    if Prozent > 99 then Prozent := 99;
    goto ProcExit;
  end;
  if (TileByte = $03) or (TileByte = $05) or (TileByte = $00) or
     (TileByte = $43) or (TileByte = $02) then
  begin
    DeathFlag := 1;
    goto ProcExit;
  end;
  if TileByte <> $08 then goto RestorePath;
  case State of
    1:
  begin
    AnimCode := $0A;
    if Zahlen[CheckpointY - 1, CheckpointX] = $0F then
      Zahlen[CheckpointY - 1, CheckpointX] := $08
    else begin CheckpointY := SavedRow; CheckpointX := SavedCol; end;
  end;
    2:
  begin
    AnimCode := $16;
    if Zahlen[CheckpointY + 1, CheckpointX] = $0F then
      if (StatusBits and $04) <> 0 then
      begin
        Zahlen[CheckpointY + 1, CheckpointX] := $08;
        Zahlen[CheckpointY, CheckpointX] := $0F;
        Freeze := 1;
        goto FunnelA;
      end;
    if Zahlen[CheckpointY - 1, CheckpointX] = $0F then
      if (StatusBits and $01) <> 0 then
      begin
        Zahlen[CheckpointY - 1, CheckpointX] := $08;
        Zahlen[CheckpointY, CheckpointX] := $0F;
        Freeze := 1;
        goto FunnelA;
      end;
    CheckpointY := SavedRow; CheckpointX := SavedCol;
    if (StatusBits and $04) <> 0 then
    begin
      if FlagA95E[Zahlen[CheckpointY + 1, CheckpointX]] <> 0 then
      begin
        Inc(CheckpointY);
        if Zahlen[CheckpointY, CheckpointX] = $10 then
          Inc(Score);   (* PORT P4.1: the target's 32-bit `add word [Score],1 / adc word [Score+2],0`; Score is U1's Longint at 0xA9C4 *)
        AnimCode := $14;
        if Zahlen[CheckpointY, CheckpointX] = $07 then AnimCode := $12;
      end;
    end;
    if (StatusBits and $01) <> 0 then
    begin
      if FlagA95E[Zahlen[CheckpointY - 1, CheckpointX]] <> 0 then
      begin
        Dec(CheckpointY);
        if Zahlen[CheckpointY, CheckpointX] = $10 then
          Inc(Score);   (* PORT P4.1: the target's 32-bit `add word [Score],1 / adc word [Score+2],0`; Score is U1's Longint at 0xA9C4 *)
        AnimCode := $0B;
        if Zahlen[CheckpointY, CheckpointX] = $07 then AnimCode := $09;
      end;
    end;
    FunnelA: ;
  end;
    3:
  begin
    AnimCode := $13;
    if Zahlen[CheckpointY + 1, CheckpointX] = $0F then
      Zahlen[CheckpointY + 1, CheckpointX] := $08
    else begin CheckpointY := SavedRow; CheckpointX := SavedCol; end;
  end;
    4:
  begin
    AnimCode := $0D;
    if Zahlen[CheckpointY + 1, CheckpointX] = $0F then
      if (StatusBits and $04) <> 0 then
      begin
        Zahlen[CheckpointY + 1, CheckpointX] := $08;
        Zahlen[CheckpointY, CheckpointX] := $0F;
        Freeze := 1;
        goto FunnelB;
      end;
    if Zahlen[CheckpointY - 1, CheckpointX] = $0F then
      if (StatusBits and $01) <> 0 then
      begin
        Zahlen[CheckpointY - 1, CheckpointX] := $08;
        Zahlen[CheckpointY, CheckpointX] := $0F;
        Freeze := 1;
        goto FunnelB;
      end;
    CheckpointY := SavedRow; CheckpointX := SavedCol;
    if (StatusBits and $04) <> 0 then
    begin
      if FlagA95E[Zahlen[CheckpointY + 1, CheckpointX]] <> 0 then
      begin
        Inc(CheckpointY);
        if Zahlen[CheckpointY, CheckpointX] = $10 then
          Inc(Score);   (* PORT P4.1: the target's 32-bit `add word [Score],1 / adc word [Score+2],0`; Score is U1's Longint at 0xA9C4 *)
        AnimCode := $14;
        if Zahlen[CheckpointY, CheckpointX] = $07 then AnimCode := $12;
      end;
    end;
    if (StatusBits and $01) <> 0 then
    begin
      if FlagA95E[Zahlen[CheckpointY - 1, CheckpointX]] <> 0 then
      begin
        Dec(CheckpointY);
        if Zahlen[CheckpointY, CheckpointX] = $10 then
          Inc(Score);   (* PORT P4.1: the target's 32-bit `add word [Score],1 / adc word [Score+2],0`; Score is U1's Longint at 0xA9C4 *)
        AnimCode := $0B;
        if Zahlen[CheckpointY, CheckpointX] = $07 then AnimCode := $09;
      end;
    end;
  end;
  end;
FunnelB: ;
  goto ProcExit;
RestorePath:
  CheckpointY := SavedRow; CheckpointX := SavedCol;
  case State of
    1: ;
    2:
  begin
    if (StatusBits and $04) <> 0 then
    begin
      if FlagA95E[Zahlen[CheckpointY + 1, CheckpointX]] <> 0 then
      begin
        Inc(CheckpointY);
        if Zahlen[CheckpointY, CheckpointX] = $10 then
          Inc(Score);   (* PORT P4.1: the target's 32-bit `add word [Score],1 / adc word [Score+2],0`; Score is U1's Longint at 0xA9C4 *)
        AnimCode := $14;
        if Zahlen[CheckpointY, CheckpointX] = $07 then AnimCode := $12;
      end;
    end;
    if (StatusBits and $01) <> 0 then
    begin
      if FlagA95E[Zahlen[CheckpointY - 1, CheckpointX]] <> 0 then
      begin
        Dec(CheckpointY);
        if Zahlen[CheckpointY, CheckpointX] = $10 then
          Inc(Score);   (* PORT P4.1: the target's 32-bit `add word [Score],1 / adc word [Score+2],0`; Score is U1's Longint at 0xA9C4 *)
        AnimCode := $0B;
        if Zahlen[CheckpointY, CheckpointX] = $07 then AnimCode := $09;
      end;
    end;
  end;
    3: ;
    4:
  begin
    if (StatusBits and $04) <> 0 then
    begin
      if FlagA95E[Zahlen[CheckpointY + 1, CheckpointX]] <> 0 then
      begin
        Inc(CheckpointY);
        if Zahlen[CheckpointY, CheckpointX] = $10 then
          Inc(Score);   (* PORT P4.1: the target's 32-bit `add word [Score],1 / adc word [Score+2],0`; Score is U1's Longint at 0xA9C4 *)
        AnimCode := $14;
        if Zahlen[CheckpointY, CheckpointX] = $07 then AnimCode := $12;
      end;
    end;
    if (StatusBits and $01) <> 0 then
    begin
      if FlagA95E[Zahlen[CheckpointY - 1, CheckpointX]] <> 0 then
      begin
        Dec(CheckpointY);
        if Zahlen[CheckpointY, CheckpointX] = $10 then
          Inc(Score);   (* PORT P4.1: the target's 32-bit `add word [Score],1 / adc word [Score+2],0`; Score is U1's Longint at 0xA9C4 *)
        AnimCode := $0B;
        if Zahlen[CheckpointY, CheckpointX] = $07 then AnimCode := $09;
      end;
    end;
  end;
  end;
ProcExit:
end;

{ ================= PROC 58 G3 0x3B5F frame 4, near ================= }
procedure P58_Place1B;
var A,B: Word;
begin
  A := P02_BagSum($1E);
  B := P02_BagSum($1E);
  if Zahlen[A, B] = $0F then
  begin
    Zahlen[A, B] := $1B;
    DisplayMap[A, B] := $00;
  end;
end;

{ ================= PROC 59 G3 0x3BBA frame 2, ret C2 0004 ================= }
function P59_ScanFor16(P: Pointer): Word;
var I: Integer;   (* PORT P4.1: the scan index (the target holds it in CX) *)
begin
  (* PORT P4.1: `cld / les di,P / mov cx,$400 / mov al,$10 / repnz scasb` and
     its ZF/CX epilogue: CX > 0 on exit means the scan stopped on a MATCH; CX = 0
     (`jcxz @@Z`) means it ran out of the 0x400 bytes and the inherited ZF then
     reports whether the LAST byte matched -- both reduce to "is there a $10 in
     the 0x400 bytes".  The target stores into a hidden [bp-2] slot; the port
     assigns the function result. *)
  P59_ScanFor16 := 0;
  for I := 0 to $3FF do
    if PBytes(P)^[I] = $10 then
    begin
      P59_ScanFor16 := 1;
      Break;
    end;
end;

{ ================= PROC 60 G3 0x3C01 frame 6, near ================= }
procedure P60_ShowFamousMiners;
var A,B,C: Word;
begin
  (* PORT (QUEUE F2, named by QUEUE G2): the miners/hi-score TABLES (P61/P62) are front-end
     screens, not one of the level flow's announcement panels and not a BIG IMAGE: they stay
     SCALED like the menu (this is the shared painter both of them call first). *)
  HalBanner := False;
  HalOwnerClaim('P60_ShowFamousMiners');   { QUEUE G2: the class line names the owner }
  DRV.D06FF_PlaneFill(ScreenWS, 0);
  C := 0;
  for A := 0 to $13 do
  begin
    DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, C, 0, SprTab[$43], SprTab[$42]);
    DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, C, $B0, SprTab[$43], SprTab[$42]);
    for B := 1 to 10 do
      DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, C, B * 16, SprTab[$3B], SprTab[$3A]);
    Inc(C, 2);
  end;
  DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, 6, $14, SprTab[$D3], SprTab[$D2]);
  DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, $1F, $14, SprTab[$D3], SprTab[$D2]);
  DRV.D0BBD_MaskBuild($0F, $06);
  DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, 26, 13, 'FAMOUS MINERS');
  DRV.D0BBD_MaskBuild($0E, $06);
end;

{ ================= PROC 61 G3 0x3D11 frame 0, ret C2 0002 (+dummy per preds) ================= }
procedure P61_ShowList_WaitKey;
begin
  P60_ShowFamousMiners;
  DRV.D1535_MenuDraw(DRV.HiscorePtr, ScreenWS.S, ScreenWS.O);
  DRV.Drv1A94_WaitNoKey;
  DRV.Drv1A64_WaitAnyKey;
  DRV.Drv1A94_WaitNoKey;
end;

{ ================= PROC 62 G3 0x3D4F frame 0, ret C2 0002 (+dummy per preds) ================= }
procedure P62_HiscoreMaybeSave;
begin
  P60_ShowFamousMiners;
  if DRV.Drv1873_BoundsTest(DRV.HiscorePtr, ScoreHW.S, ScoreHW.O) then
  begin
    DRV.D1607_HiSearch(DRV.HiscorePtr, ScoreHW.S, ScoreHW.O, '',
      ScreenWS.S, ScreenWS.O);
    DRV.D14C0_HiSave(DRV.HiscorePtr, 'hival.dat');
  end;
  DRV.D1535_MenuDraw(DRV.HiscorePtr, ScreenWS.S, ScreenWS.O);
  DRV.Drv1A94_WaitNoKey;
  DRV.Drv1A64_WaitAnyKey;
  DRV.Drv1A94_WaitNoKey;
end;

{ ================= PROC 63 G3 0x3DFB frame 202, ret C2 0002 ================= }
procedure P63_LevelIntroCard(Unused: Word);
var I: Integer;
    Buf1: String[255];
begin
  (* PORT (QUEUE F2, round f2; RE-CLASSED BY QUEUE G2, round g1): THE LEVEL-INTRO CARD IS THE
     STAGE'S ANNOUNCEMENT.  Round f2 made it a BANNER (the splash's 1x treatment); the user played
     that build and corrected the split, binding: "when i said the banners should not be scalled, i
     was refering to the big images.  of course the stage's announcement must be scale as much as
     game over screen."  This screen is NOT a big image -- it paints a decorative frame plane by
     plane (D06FF_PlaneFill/D0887_BlitW) and writes "LEVEL: <name>" over it -- so it takes the FRONT
     END's own treatment: the ORIGINAL's addressing and the scale flags, exactly like the menu and
     the level.  Ownership is explicit and sticky, like HalInLevel: this routine claims the picture
     here, the level's play loop (P70) takes it back with HalInLevel := True. *)
  HalScaledClaim('P63_LevelIntroCard');   { QUEUE G2: the announcement CLAIMS the picture (see hal_sdl) }
  DRV.D06FF_PlaneFill(ScreenWS, 0);
  for I := 7 to 15 do
  begin
    DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, 2 * I + (-3), $48,
      SprTab[$41], SprTab[$40]);
    DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, 2 * I + (-3), $68,
      SprTab[$41], SprTab[$40]);
  end;
  for I := 6 to 8 do
  begin
    DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, $0B, 16 * I + (-24),
      SprTab[$41], SprTab[$40]);
    DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, $1B, 16 * I + (-24),
      SprTab[$41], SprTab[$40]);
  end;
  DRV.D0BBD_MaskBuild($0F, 0);
  DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, 88, 13, '    LEVEL:    ');
  Buf1 := LevelNames[Level];
  Buf1 := Copy('             ', 1, (14 - Length(Buf1)) div 2)
    + Buf1 + '              ';
  Buf1 := Copy(Buf1, 1, 14);
  DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, 96, 13, Buf1);
  DRV.D026D_VgaInit(ScreenPtr);
end;

{ ================= PROC 64 G3 0x3FBB frame 200, ret C2 0002 ================= }
procedure P64_WellDonePanel(Unused: Word);
var Line: String[255];
begin
  (* PORT (QUEUE F2, named by QUEUE G2): THE STAGE-CLEAR SCREEN IS A BIG IMAGE -- the first of the
     two the user's binding correction keeps at 1x.  Its picture is `Move(U2..., ScreenPtr^,
     $7D00)`, a WHOLE-SCREEN 320x200 artwork copied CONTIGUOUSLY into the screen buffer, so with the
     mod's buffer strides it landed across the plane slabs (the user: "the image of the stage clear
     are corrupted in the mode"). *)
  HalBannerClaim('P64_WellDonePanel');   { QUEUE G2: a BIG IMAGE -- 1x, original addressing }
  Move(U2.U2_DataPtr^, ScreenPtr^, $7D00);
  DRV.D0BBD_MaskBuild($0E, 0);
  Line := 'WELL DONE ! LEVEL ' + LevelNames[Level];
  DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, 185,
    (40 - Length(Line)) div 2, Line);
  DRV.D026D_VgaInit(ScreenPtr);
end;

{ ================= PROC 65 G3 0x4070 frame 200, ret C2 0002 ================= }
procedure P65_TryAgainPanel(Unused: Word);
var Line: String[255];
begin
  (* PORT (QUEUE F2, named by QUEUE G2): a BIG IMAGE, like P64 -- the same whole-screen contiguous
     `Move` of a 320x200 artwork (U1 here), so the same 1x class and the same reason. *)
  HalBannerClaim('P65_TryAgainPanel');   { QUEUE G2: a BIG IMAGE -- 1x, original addressing }
  Move(U1.U1_DataPtr^, ScreenPtr^, $7D00);
  DRV.D0BBD_MaskBuild($0E, 0);
  Line := 'TRY AGAIN ! LEVEL ' + LevelNames[Level];
  DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, 185,
    (40 - Length(Line)) div 2, Line);
  DRV.D026D_VgaInit(ScreenPtr);
end;

{ ================= PROC 66 G3 0x4140 frame 206, near ================= }
procedure P66_GameOverSummary;
var I, J, XCol: Word;
begin
  (* PORT (QUEUE F2, RE-CLASSED BY QUEUE G2): THE GAME OVER SCREEN IS SCALED.  The user's binding
     correction names it explicitly: "of course the stage's announcement must be scale as much as
     game over screen."  It is not a big image -- it paints a frame plane by plane out of SprTab
     tiles plus the "GAME OVER" text and the run's stats -- so it takes the FRONT END's own
     treatment: the ORIGINAL's addressing and the scale flags (the A6 ESC walk's own state). *)
  HalScaledClaim('P66_GameOverSummary');   { QUEUE G2: the game over CLAIMS the picture (see hal_sdl) }
  DRV.D06FF_PlaneFill(ScreenWS, 0);
  XCol := 0;
  for I := 0 to $13 do
  begin
    DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, XCol, 0, SprTab[$43], SprTab[$42]);
    DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, XCol, $B0, SprTab[$43], SprTab[$42]);
    for J := 1 to 10 do
      DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, XCol, J * 16,
        SprTab[$3B], SprTab[$3A]);
    Inc(XCol, 2);
  end;
  DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, 7, $14, SprTab[$4B], SprTab[$4A]);
  DRV.D0887_BlitW(ScreenWS.S, ScreenWS.O, $1F, $14, SprTab[$93], SprTab[$92]);
  DRV.D0BBD_MaskBuild($0F, $06);
  DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, $1A, $10, 'GAME OVER');
  DRV.D07B3_RowFill(ScreenPtr, $09, $32, $16, $5A, $06);
  DRV.D0BBD_MaskBuild($0E, $06);
  DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, 60, 11,
    'LEVEL  :' + LevelNames[Level]);
  DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, 80, 11,
    'TNT    :' + DRV.Drv1F11_ResFormat(TntFlag, 2));
  DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, 100, 11,
    'BOMBS  :' + DRV.Drv1F11_ResFormat(BombeFlag, 2));
  DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, 120, 11,
    'DEPOT  :' + P10_MakeCodeword(BombeFlag, TntFlag));
  DRV.D026D_VgaInit(ScreenPtr);
end;

{ ---- PORT P4.1: THE SHARED STATE BLOCK the target keeps in the PROGRAM's own
  frame.  `P71_BootSequence`'s `F: array[0..13] of Byte` is read/written by
  P70/P67 through a pushed frame pointer (`push bp` before the call, then
  `mov di,[bp+4]` and `ss:[di-xx]`).  The offsets are MEASURED from the target's
  own accesses: F[1] = the boot loop's exit flag (P70's `mov byte ptr
  ss:[di-0D],1` vs P71's `F[1] = 0` test), F[2..3] = the map byte P67 saves
  while painting (a WORD store, read back as a byte), F[4..5] = CheckpointX,
  F[6..7] = CheckpointY, F[8..9] = the paint window's second word, F[12..13] =
  P67's frame counter.  The port passes this record BY REFERENCE instead of
  aliasing a caller frame.  KNOWN OPEN (p18): nothing in the target ever WRITES
  F[8..9], yet P67 pushes it as P23_PaintDispatch's Y0 (`push ss:[di-$06]`) -- an
  uninitialised-frame read in the original.  The port's field has no producer
  either, so it reads 0; it is the FIRST SUSPECT if the death sequence's paint
  window ever diverges (queue P6.4). }
type
  TP71State = packed record
    F0:        Byte;   { F[0]    bp-0x0E  never addressed }
    ExitFlag:  Byte;   { F[1]    bp-0x0D  P70 sets it, P71's loop tests it }
    SavedTile: Word;   { F[2..3] bp-0x0C  Zahlen[Row,Col] saved while painting }
    Col:       Word;   { F[4..5] bp-0x0A  CheckpointX }
    Row:       Word;   { F[6..7] bp-0x08  CheckpointY }
    Y0:        Word;   { F[8..9] bp-0x06  the paint window's Y0 (see above) }
    W10:       Word;   { F[10..11] bp-0x04  never addressed }
    Counter:   Word;   { F[12..13] bp-0x02  P67's frame counter }
  end;
var
  P71Frame: TP71State;

{ ================= PROC 67 G3 0x4371 frame 0, ret C2 0002 ================= }
procedure P67_TimedSequence(var St: TP71State);
begin
  if SoundFlag <> 0 then DRV.Drv1E96_SoundSet(10, $2710, $1388, 1);
  (* PORT P4.1: the target's caller-frame contract.  `mov di,[bp+4]` is its
     CallerBP param = the GAME's own P71 frame (P70 forwards the same word), and
     ss:[di-2]/[-6]/[-8]/[-A]/[-C] are that frame's bytes F[12..13]/[8..9]/
     [6..7]/[4..5]/[2..3] -- ONE shared state block addressed through a pushed
     frame pointer.  The port makes it explicit: `St: TP71State`, packed, same
     14 bytes, same offsets.  Here: counter := 0 (`xor ax,ax / mov ss:[di-2],ax`),
     the tick reset, then `mov ax,[CheckpointY] -> ss:[di-8]` and
     `mov ax,[CheckpointX] -> ss:[di-A]`. *)
  St.Counter := 0;
  DRV.Drv1ECE_TickReset;
  St.Row := Word(CheckpointY);
  St.Col := Word(CheckpointX);
  CheckpointY := -1;
  CheckpointX := -1;
  (* PORT P4.1: the target's own frame loop.  `@Precheck: cmp [di-2],$012C / jl
     @Body / jmp @Done` = while St.Counter < 300.  The body: wait one game frame
     (`mov ax,2 / xor dx,dx / push dx / push ax` = Drv1EDF_WaitTicks(0,2)), save
     Zahlen[Row,Col] into the frame as a WORD (`mov ss:[di-0C],ax`, read back as
     a byte `mov dl,[di-0C]`), paint $1A, Inc(Tick), then P23_PaintDispatch with
     the frame's OWN two words pushed as (X0,Y0) (`push ss:[di-8]` then
     `push ss:[di-F6]` = [di-0x0A]; p47 MEASURED the bytes: `$F6` is disp8
     **-0x0A**, and the ORIGINAL's own compiled call site for the same call
     (main.bin 0x4627: `FF 36 DC A9` / `FF 36 DE A9` / `A1 D2 A9 25 03 00 50`)
     pushes CheckpointY then CheckpointX then Tick and 3 in the SAME order, so
     X0 = CheckpointY and Y0 = CheckpointX on both paths — there is NO
     uninitialised frame read here, contra QUEUE P6.4's original wording) and
     `and ax,3` as FBase; upload the screen, clear the key
     latch, restore the saved byte, reset the tick, run P53_ScanDispatch and
     P18_PollKeys(@StatusBits), `inc [di-2]`.  The exit test: @KeyTest is reached
     when StatusBits = 0 OR the counter is <= 5; a held/latched key from there
     (`Drv19EA(1)`) waits for its release (`Drv1A4A(1)`) and sets the counter to
     $3E7 = 999 > 300, which is what ends the loop; `jmp @LoopBack` is the back
     edge. *)
  while St.Counter < $012C do
  begin
    DRV.Drv1EDF_WaitTicks(0, 2);
    St.SavedTile := Zahlen[St.Row, St.Col];
    Zahlen[St.Row, St.Col] := $1A;
    Inc(Tick);
    P23_PaintDispatch(St.Row, St.Col, Tick and 3);
    HalStageTailClear;         { QUEUE F1: the same tail rule for the death sequence's own frames }
    DRV.D026D_VgaInit(ScreenPtr);
    DRV.Drv1945_ClearLatchBuf;
    Zahlen[St.Row, St.Col] := Byte(St.SavedTile);
    DRV.Drv1ECE_TickReset;
    P53_ScanDispatch;
    P18_PollKeys(@StatusBits);
    Inc(St.Counter);
    if (StatusBits = 0) or (St.Counter <= 5) then
      if DRV.Drv19EA_KeyHeldOrLatched(1) = 0 then Continue;
    DRV.Drv1A4A_WaitRelease(1);
    St.Counter := $03E7;
  end;
end;
{ ================= G3 wave second half P68-P83 VERBATIM from /tmp/pilots/g3/G3.PAS ================ }
{ Rewire-only: G3 globals -> U1 exact spelling (P51-P67 table + below):
  Shadow->DisplayMap, ChkRow->CheckpointY, ChkCol->CheckpointX,
  LevelIdx->Level, TntCnt->TntFlag, BombeCnt->BombeFlag, TickA9D2->Tick,
  SoundOn->SoundFlag, FlagA82C->TileFlag, FlagA892->TileCost,
  SaveTntA754->SavedA, SaveBombeA758->SavedB (U1 A754/A758 pairs, moffs masked);
  FlagA8F8/FlagA95E/LevelNames/VecTab/Zahlen/Score/Prozent/DeathFlag/
  StatusBits/AnimCode/AuxA9F6/AuxA9F2/StashB/LiveX/LiveY/FileIdxA9F4/
  TogA82A/AuxA9CE/AuxA756/AuxA75A/FastFlag/CheatFlag/HiscoreSeg/
  HiscoreOfs/ScreenPtr/ScreenWS/LevelSlot/SelTab0162/GlyphPtrA/
  GlyphPtrB/GlyphPtrTab/Fan0C/10/14/18/Lst/HeapTab unchanged (shared). }
{ Calls: Drv06FF_Clear->D06FF_SplitBlit; Drv0D8A_Text->D0D8A_TextDraw;
  Drv026D_Show->D026D_VgaTweak; Drv1F11_Pad->D1F11_MakeStr;
  Drv1E96_Sound->D1E96_Sound; Drv19EA_Key->D19EA_Key;
  Drv19C0_Off->D19C0_KbdRemove; Drv1962_On->D1962_KbdInstall;
  Drv1AD3_Read(@Line)->D1AD3_ReadLine(Line) (same addr push, SS lea);
  Drv1945_Clear/Drv1ECE_Reset/Drv1EDF_Wait/Drv1A4A_WaitRel/Drv1A64_WaitAny/
  Drv1A94_Flush/Ext179E/Ext108C reused verbatim (existing shims, no dupes);
  P62/P61 niladic G3 calls take dummy 0 (VALLEY C2 0002 frames);
  Rnd39/Drv0887_Blit/Drv0BBD_Attr/Drv07B3_Box unused in range (no sites). }

{ ---- p78 ENTRY WIRING: the nine G3U second-half fake shims are DELETED. Each
  one stood for a REAL proc this tree already declares; the target's own near
  call graph (main segment, E8+disp16) proves the real target of every call
  site, so the sites now name the real proc:
    Ext00AE -> P04_InitSpriteTables (target call img 0x5190 -> 0x00AE, in P82)
    Ext0000 -> P01_FillBag          (target call img 0x5219 -> 0x0000, in P82)
    Ext01EE -> P05_SnapshotLevel    (target call img 0x5213 -> 0x01EE, in P82)
    Ext0213 -> P06_LoadLevel        (4 sites img 0x4610/0x4715/0x4772 in the
                                     0x4513 proc + 0x478C in the 0x477B proc)
    Ext0C97 -> P14_LevelDepotDialog (target call img 0x4E74 -> 0x0C97, in 0x4E2C)
    Ext0F4A -> P15_ResetGame        (target call img 0x4789 -> 0x0F4A, in 0x477B)
    Ext17F7 -> P24_DrawStatusGlyph  (target call img 0x4560 -> 0x17F7, in 0x4513)
    Ext0FF7 -> P17_DrawHUD          (target call img 0x4639 -> 0x0FF7, in 0x4513)
    Ext045E -> P07_CheckVideo       (target call img 0x531E -> 0x045E, in P83)
  P04/P05 carry the U6/U4 bank thunks, so this wiring is what puts the
  71,200 B of U4+U6 payload into the link (the p75 A6 residual). }

{ ---- G3 second-half shims deleted (Drv09E4/Drv08CD/Drv1A27/Unit25AD/Unit15D7/
  Hlp0871/Drv200E/Drv140B -> DRV/HLP/U3/U5 direct; HeapAllocFn DELETED p89,
  see PROC 81) ---- }

{ ================= PROC 68 G3 0x44B4 frame 0, ret C2 0002 ================= }
procedure P68_SaveCheckpointA(W: Word);
begin
  if TntFlag > 0 then
  begin
    LiveX := CheckpointY;
    LiveY := CheckpointX;
    AuxA9F2 := $17;
    Dec(TntFlag);
  end;
end;

{ ================= PROC 69 G3 0x44DF frame 0, ret C2 0002 ================= }
procedure P69_SaveCheckpointB(W: Word);
begin
  if BombeFlag > 0 then
  begin
    LiveX := CheckpointY;
    LiveY := CheckpointX;
    AuxA9F2 := $22;
    Dec(BombeFlag);
  end;
end;

{ ================= PROC 70 G3 0x4513 frame 200, ret C2 0002, len 616 ================= }
procedure P70_MainLoop(var St: TP71State);
  (* PORT P4.1: was `(P: Word)` -- the target's pushed frame pointer, now
     the typed shared state block (see TP71State above). *)
label LExit, LLoop, LCheatSkip;
  (* p127 (A8, 2026-10-14): the frame guard `Pad` is GONE.  It existed only
   * while the file-dump concat expression was a full-asm db-pin (the Pascal
   * hidden string temps were absent, so a 512 B unreferenced array held the
   * frame at 0x200).  That expression is the real Pascal statement again, so
   * the compiler emits its own two 256 B hidden temps and the frame is 0x200
   * with NO declared locals - exactly the target's own head
   * `55 89 e5 b8 00 02 9a df 04 / 81 ec 00 02` (target main 0x4513) and its
   * temps at bp-0x200 / bp-0x100 (target site 0x45A9: `8d be 00 fe` /
   * `8d be 00 ff`).  p126's "the owner's frame is 0x206, so the pad must
   * become 6 B" was measured on the WRONG proc: 0x206 is main proc 65 at
   * 0x4140, a different proc; the FileDump site's owner is 0x4513. *)
begin
  P63_LevelIntroCard(Level);
  DRV.Drv1945_ClearLatchBuf;
  DRV.Drv1A94_WaitNoKey;
  DRV.Drv1A64_WaitAnyKey;
  if DRV.Drv19EA_KeyHeldOrLatched(1) <> 0 then
  begin
    St.ExitFlag := 1;   (* PORT P4.1: `mov di,[bp+4] / mov byte ptr ss:[di-0D],1` = P71's F[1], the flag that ends its boot loop *)
    goto LExit;
  end;
  DRV.D06FF_PlaneFill(ScreenWS, 0);
  P24_DrawStatusGlyph;
  DRV.Drv1ECE_TickReset;
  DRV.Drv1945_ClearLatchBuf;
LLoop:
  if DRV.Drv19EA_KeyHeldOrLatched(1) <> 0 then
  begin
    St.ExitFlag := 1;   (* PORT P4.1: `mov di,[bp+4] / mov byte ptr ss:[di-0D],1` = P71's F[1], the flag that ends its boot loop *)
    goto LExit;
  end;
  if CheatFlag = 0 then goto LCheatSkip;
  if DRV.Drv19EA_KeyHeldOrLatched($3B) <> 0 then
  begin
    DRV.Drv1A4A_WaitRelease($3B);
    Inc(FileIdxA9F4);
    (* p127 (A8, 2026-10-14): was a 65 B db-pinned asm block (VERBATIM
       0x45A9-0x45E9).  The target's own bytes ARE this Pascal statement -
       probe PU126 settled it (masked PASS, every differing byte an operand;
       the actual must be SIGNED so ResFmt widens with `99`): the compiler
       emits `FF36 AA04/AA02` (ScreenPtr push pair), the two hidden 256 B
       SS string temps (bp-0x200 / bp-0x100), the CS literals 'val'/'.vms'
       via BF+0E57, the RTL String-assign 0ADC, ResFmt 1F11 (far, Longint
       widen `A1 F4A9 99` + `B8 03 00`), Concat 0B4F x2 and the far FileDump
       09E4.  The old db-pin hard-coded the pilot segment 0x3771 (our DRV is
       0x376F) and 0x3980 (our System is 0x3964) and carried ZERO
       relocations where the target carries FIVE, and it kept D09E4 +
       S0AA2_Pixel dead-stripped. *)
    DRV.D09E4_FileDump(ScreenPtr, 'val' + DRV.Drv1F11_ResFormat(FileIdxA9F4, 3) + '.vms');
   end;
  if DRV.Drv19EA_KeyHeldOrLatched($1C) <> 0 then
  begin
    DRV.Drv1A4A_WaitRelease($1C);
    Inc(Level);
    if Integer(Level) > $1F then Level := 0;
    P06_LoadLevel;
    goto LExit;
  end;
LCheatSkip:
  Inc(Tick);
  if (Tick and $3FF) = 0 then P58_Place1B;
  (* PORT (2026-10-16, --overscan): THIS is the level's own PLAY loop (P71_BootSequence runs
     `while ExitFlag = 0 do P70_MainLoop(...)`), so every frame here declares the playfield on
     screen.  The display overscans only for this flag AND the level's mode: the ANNOUNCEMENT
     (P76_LevelRunner) clears it, and the splash/menu fail the mode test. *)
  HalInLevel := True;
  HalBanner := False;   { QUEUE F2: the PLAYFIELD owns the picture again, so the banner class
                          (and with it the splash's 1x treatment) is over }
  HalOwnerClaim('P70_MainLoop');   { QUEUE G2: the class table's LEVEL row names its owner }
  HalUpdateMapRows;   { --overscan: the mod's page stride + viewport are in place BEFORE this
                        level draws a single frame (docs/EXTVIEW.md) }
  P23_PaintDispatch(CheckpointY, CheckpointX, Tick and 3);
  { QUEUE F1: the painters' own coverage is now known (HalMapRowsFor recorded it), so the rows of
    the mod's map region that this frame's window does NOT reach are blanked here -- before the
    HUD text and before the frame's upload, so the page the player sees carries the cleared rows.
    No-op without the mod and whenever the window covers the whole region. }
  HalStageTailClear;
  P17_DrawHUD;
  { the frame's drawing is done: dump a COMPLETE frame if asked (the present can fall mid-frame,
    which is why present-time dumps caught half-painted screens even in the plain path) }
  HalFrameCompleteDump;
  DRV.D026D_VgaInit(ScreenPtr);
  DRV.Drv1945_ClearLatchBuf;
  (* VERBATIM wait idiom (P67 precedent): mov-ax-first B8/31D2/52/50. *)
  if FastFlag = 0 then
  (* PORT P4.1: `mov ax,2 / xor dx,dx / push dx / push ax` = Drv1EDF_WaitTicks(0,2),
     the game frame (2 BIOS ticks). *)
  DRV.Drv1EDF_WaitTicks(0, 2);
  DRV.Drv1ECE_TickReset;
  P53_ScanDispatch;
  Zahlen[CheckpointY, CheckpointX] := $0F;
  P18_PollKeys(@StatusBits);
  P57_GameStateMachine;
  Zahlen[CheckpointY, CheckpointX] := Lo(AnimCode);
  P56_ClearLiveCell;
  (* PORT P4.1: the target pushes its frame pointer here too, but
     P68_SaveCheckpointA/W and P69_SaveCheckpointB never read it (both
     frames are 0 with one unused word param) -- the port passes 0. *)
  if (StatusBits and $10) <> 0 then P68_SaveCheckpointA(0);
  if DRV.Drv19EA_KeyHeldOrLatched($30) <> 0 then P69_SaveCheckpointB(0);
  if DRV.Drv19EA_KeyHeldOrLatched($32) <> 0 then
    TogA82A := Ord(TogA82A = 0);
  if DeathFlag <> 0 then
  begin
    P67_TimedSequence(St);
    P65_TryAgainPanel(Level);
    DRV.Drv1945_ClearLatchBuf;
    DRV.Drv1A94_WaitNoKey;
    DRV.Drv1A64_WaitAnyKey;
    if DRV.Drv19EA_KeyHeldOrLatched(1) <> 0 then
    begin
    St.ExitFlag := 1;   (* PORT P4.1: `mov di,[bp+4] / mov byte ptr ss:[di-0D],1` = P71's F[1], the flag that ends its boot loop *)
      goto LExit;
    end;
    P06_LoadLevel;
    goto LExit;
  end;
  if P59_ScanFor16(@Zahlen) <> 0 then goto LLoop;
  P64_WellDonePanel(Level);
  DRV.Drv1945_ClearLatchBuf;
  DRV.Drv1A94_WaitNoKey;
  DRV.Drv1A64_WaitAnyKey;
  if DRV.Drv19EA_KeyHeldOrLatched(1) <> 0 then
  begin
    St.ExitFlag := 1;   (* PORT P4.1: `mov di,[bp+4] / mov byte ptr ss:[di-0D],1` = P71's F[1], the flag that ends its boot loop *)
    goto LExit;
  end;
  Inc(Level);
  if Integer(Level) > $1F then Level := 0;
  ConstA := TntFlag;
  ConstB := BombeFlag;
  P06_LoadLevel;
LExit:
  (* PORT (2026-10-16, --overscan): the play loop is over — ESC (key 1) lands here, as does
     every other exit — so the playfield is no longer on screen.  Without this the sticky flag
     stayed TRUE and the screens after a level (ESC, the panels, the menu) were overscanned
     too.  User: "if i press esc after entering a stage it doesn't recover the centered mode". *)
  HalInLevel := False;
  HalUpdateMapRows;   { --overscan: back to the original's addressing wherever the level is not
                        the screen that owns the picture (docs/EXTVIEW.md) }
end;

{ ================= PROC 71 G3 0x477B frame 0E, near ================= }
procedure P71_BootSequence;
(* PORT P4.1: the target's own `var F: array[0..13] of Byte` frame is now the
   program-level `P71Frame: TP71State` (see its declaration), because P70/P67
   reach it through a pushed frame pointer that Pascal cannot alias.  Comments
   here keep the target's own names: F[1] IS P71Frame.ExitFlag. *)
begin
  P15_ResetGame;
  P06_LoadLevel;
  P71Frame.ExitFlag := 0;
  while P71Frame.ExitFlag = 0 do
  begin
    (* VERBATIM push-bp link (P76 precedent): P is caller BP for P70 pokes. *)
    P70_MainLoop(P71Frame);   (* PORT P4.1: was `push bp / call P70_MainLoop` --
                                 the same pushed frame pointer, now typed *)
  end;
  P66_GameOverSummary;
  DRV.Drv1A94_WaitNoKey;
  DRV.Drv1A64_WaitAnyKey;
  P62_HiscoreMaybeSave;
end;

{ ================= PROC 72 G3 0x47C0 frame 80, near ================= }
procedure P72_SaveLevel;
var F: File;
begin
  Assign(F, 'dv_level.dat');
  Rewrite(F, 1);
  BlockWrite(F, LevelSlot, $8000);
  Close(F);
end;

{ ================= PROC 73 G3 0x4820 frame 40C, ret C2 0004 ================= }
{ p91 MEASURED (probe PB93.PAS form F1; all four A8 gates: masked compare,
  opcode stream, code-segment reloc-offset set, copy-callee BODY):
  (a) the copy is the PLAIN System:09F6 routine (rep movsb, no overlap test),
      so the source is an ARRAY ASSIGN -- Move routes to the overlap-safe
      1128 family (PB93 control F2 has the same 419 B length and the safe
      body, i.e. length alone cannot discriminate);
  (b) Buf must be 2-D (array[0..31,0..31]): the target index codegen is TP6's
      2-D form (mov dx,J / row into DI / shl di,cl / add di,dx) while a 1-D
      Buf[((0x1F-I)*32)+J] linearizes in AX and is 2 B shorter (PB92 = 417 B);
  (c) the five char writes are ONE 5-arg Write statement -- the file pointer is
      pushed ONCE, then five write-char calls, ONE per-statement I/O check pair
      -- and there is NO Flush call (no 05BB site in the target);
  (d) the DumpTab lookup sits in the J body BEFORE the K for-loop init, and the
      K-loop body is the four plane reads (or chain, then and-not chain). }
procedure P73_DumpBoard(P: Pointer);
type
  TGrid = array[0..31,0..31] of Byte;
  PGrid = ^TGrid;
  TBuffer = array[0..1023] of Byte;
  PBufT = ^TBuffer;
var Buf: TGrid;
    I, J, K: Word;
    Q: PBufT;
    T: Byte;
begin
  Buf := PGrid(P)^;
  for I := 0 to $1F do
  begin
    Write(Lst, Chr($1B), Chr($2A), Chr(0), Chr(0), Chr(1));
    for J := 0 to $1F do
    begin
      Q := PBufT(PairPtr(HeapTab[Buf[$1F - I, J], 1]));
         { PORT P6.5: the target's `mov ax,[pair] / mov dx,[pair+2] / mov Q,...`
            -- the pair IS the pointer, resolved through the HAL's far registry. }
      for K := 0 to 7 do
      begin
        T := Q^[K + 2] or Q^[K + $A] or Q^[K + $12] or Q^[K + $1A];
        T := T and not (Q^[K + 2] and Q^[K + $A] and Q^[K + $12]
                        and Q^[K + $1A]);
        Write(Lst, Chr(T));
      end;
    end;
    Writeln(Lst);
  end;
end;

{ ================= PROC 74 G3 0x49C3 frame 0, near ================= }
procedure P74_Blit55;
begin
  DRV.D06FF_PlaneFill(ScreenWS, $55);
end;

{ ================= PROC 75 G3 0x49E5 frame 4, ret C2 0002 ================= }
procedure P75_DrawPair(V: Word);
var A: Word;
    B: Integer;
begin
  for A := 1 to $11 do
  begin
    (* VERBATIM nested-link bytes via flat [bp+4] (P70-poke precedent). *)
    (* PORT P4.1: `mov ax,A / sub ax,9 / mov di,[bp+4] / add ax,ss:[di-$10] /
       mov B,ax`.  [bp+4] is the CALLER's frame (P76's `push bp`) and
       ss:[bp-0x10] there is P76's own W3 -- its 8th local (W6,W7,W8,W5,W4,W1,
       W2,W3 = bp-2,-4,-6,-8,-0A,-0C,-0E,-10).  The port passes W3 by value; the
       target's 16-bit sum cannot wrap (A is 1..$11, W3 is 0..$23). *)
    B := Integer(A) - 9 + Integer(V);
    if (B < 0) or (B > $23) then
      DRV.D08CD_GlyphBlit(ScreenPtr, A * 2 + 1, $AA, PairPtr(SrcTab[15, 0]))
    else
      DRV.D08CD_GlyphBlit(ScreenPtr, A * 2 + 1, $AA,
        PairPtr(SrcTab[SelTab0162[B], 0]));
  end;
  DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, $A2, $13, #$1F#$1F);
  DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, $BA, $13, #$1E#$1E);
end;

{ ================= PROC 76 G3 0x4AB2 frame 212, near, len 711 ================= }
procedure P76_LevelRunner;
label LExit, LLoop;
var W6,W7,W8,W5: Word;
    W4: Integer;
    W1,W2,W3: Word;
    W9: Byte;
begin
   W1 := 0; W2 := 0; W3 := 6; W4 := 0;
   ZahlenGrid := LevelSlotGrid[W4];
   P74_Blit55;
   DRV.Drv1ECE_TickReset;
LLoop:
   (* PORT (2026-10-16, --overscan): the ANNOUNCEMENT screen ("LEVEL : nnnn" over the map) is
      NOT the playfield, so it clears the flag and stays centred like every other screen.
      QUEUE F2 made it a BANNER; QUEUE G2 RE-CLASSES it with the STAGE ANNOUNCEMENT the user named
      ("of course the stage's announcement must be scale"): this routine IS the stage announcement
      of the EDITOR's runner, so it takes the front end's own treatment -- the ORIGINAL's
      screen-buffer addressing and the scale flags. *)
   HalScaledClaim('P76_LevelRunner');   { QUEUE G2: the ANNOUNCEMENT claims the picture:
                        HalInLevel := False + HalBanner := False + HalUpdateMapRows (hal_sdl), so the
                        mod's page stride, viewport AND screen-buffer strides are all given back
                        before it paints, and the scale flags apply }
   W9 := Zahlen[W1, W2];
  Zahlen[W1, W2] := $15;
   P23_PaintDispatch(W1, W2, 0);
   Zahlen[W1, W2] := W9;
  P75_DrawPair(W3);   (* PORT P4.1: was `push bp / call P75_DrawPair` -- P75 reads
                         only the caller frame's W3 (bp-0x10) through that
                         pointer, so the port passes the value *)
  DRV.D0D8A_DrawText(ScreenWS.S, ScreenWS.O, 162, 4,
    'LEVEL :' + DRV.Drv1F11_ResFormat(W4, 4));
  DRV.D026D_VgaInit(ScreenPtr);
  (* PORT P4.1: the same Drv1EDF_WaitTicks(0,2) frame wait as P70's. *)
  DRV.Drv1EDF_WaitTicks(0, 2);
  DRV.Drv1ECE_TickReset;
  if DRV.Drv1A27_KeyHeld($1C) <> 0 then
  begin
    LevelSlotGrid[W4] := ZahlenGrid;
    Inc(W4);
    if W4 > $1F then W4 := 0;
    ZahlenGrid := LevelSlotGrid[W4];
  end;
  if DRV.Drv1A27_KeyHeld(1) <> 0 then
  begin
    LevelSlotGrid[W4] := ZahlenGrid;
    goto LExit;
  end;
  if DRV.Drv1A27_KeyHeld($3B) <> 0 then
    if Integer(W3) > 0 then Dec(W3);
  if DRV.Drv1A27_KeyHeld($3C) <> 0 then
    if Integer(W3) < $23 then Inc(W3);
  if DRV.Drv1A27_KeyHeld($3D) <> 0 then P73_DumpBoard(@Zahlen);
  if DRV.Drv1A27_KeyHeld($32) <> 0 then
    TogA82A := Ord(TogA82A = 0);
  P18_PollKeys(@W5);
  if (W5 and 1) <> 0 then if Integer(W1) > 0 then Dec(W1);
  if (W5 and 2) <> 0 then if Integer(W2) > 0 then Dec(W2);
  if (W5 and 4) <> 0 then if Integer(W1) < $1F then Inc(W1);
  if (W5 and 8) <> 0 then if Integer(W2) < $1F then Inc(W2);
  if (W5 and $10) <> 0 then
  begin
  { FRAG-EXACT 2026-10-12 P76 tail VERIFIED vs G3 and valley disasm, no code change here. }
  { Wire 28C5 EB17 plus 28DE E9 funnel equals valley 4D59 EB17 plus 4D72 E9. }
  { W5 skip E99E00 and W3 detour E97E00 identical, W5 bit tests identical. }
  { Residual minus2 is title 1F11 near E8 vs valley far 9A at plus0xBD, not tail. }
  { No far Long Word to String callee exists in tree, see VALLEY 2621 note. }
  { Coordinator needs far stub or title db-pin, P76-only cannot fix compilably. }
  if W3 = $23 then
  begin
    W6 := 0;
    for W7 := 0 to $1F do
    begin
      for W8 := 0 to $1F do
      begin
        if Zahlen[W7, W8] = SelTab0162[W3] then Inc(W6);
      end;
    end;
    if W6 = 0 then Zahlen[W1, W2] := SelTab0162[W3]
    else if SoundFlag <> 0 then DRV.Drv1E96_SoundSet(5, 2000, 200, 100);
  end
  else
    Zahlen[W1, W2] := SelTab0162[W3];
  end;
  goto LLoop;
LExit:
end;

{ ================= PROC 77 G3 0x4D79 frame 0, near ================= }
procedure P77_Unit25AD_Wrap;
begin
  (* PORT (QUEUE F2): THE MENU SCREEN -- and the user's binding rule that it must STAY SCALED
     ("on 2. the menu must be scaled, it's the banners that shouldn't like the boot splash and
     the clear screen").  P79 draws this U5 image every pass of the menu loop, so claiming the
     front-end class here is what keeps the level flow's banner class from leaking into it. *)
  HalBanner := False;
  HalOwnerClaim('P77_Unit25AD_Wrap');   { QUEUE G2: the class line names the owner }
  Move(U5.U5_DataPtr^, ScreenPtr^, $7D00);
  if SoundFlag <> 0 then
    DRV.D08CD_GlyphBlit(ScreenPtr, $1B, $5E, HalFarPtr(GlyphPtrA.S, GlyphPtrA.O))
  else
    DRV.D08CD_GlyphBlit(ScreenPtr, $1B, $5E, HalFarPtr(GlyphPtrB.S, GlyphPtrB.O));
  DRV.D026D_VgaInit(ScreenPtr);
end;

{ ================= PROC 78 G3 0x4DEF frame 0, near ================= }
procedure P78_Unit15D7_Wrap;
begin
  (* PORT (QUEUE F2): the front end's own sound screen (reached with F5 in the menu) -- the
     front-end class, i.e. SCALED, like the menu it was entered from. *)
  HalBanner := False;
  HalOwnerClaim('P78_Unit15D7_Wrap');   { QUEUE G2: the class line names the owner }
  Move(U3.U3_DataPtr^, ScreenPtr^, $7D00);
  DRV.D026D_VgaInit(ScreenPtr);
  DRV.Drv1A94_WaitNoKey;
  DRV.Drv1A64_WaitAnyKey;
end;

{ ================= PROC 79 G3 0x4E2C frame 182, near ================= }
procedure P79_MenuDispatcher;
label LExit, LLoop;
var Line: String;
    Tail: array[0..129] of Byte;
begin
LLoop:
  P77_Unit25AD_Wrap;
  DRV.Drv19C0_KbdRemove;
  DRV.Drv1AD3_LineReader(Line);
  DRV.Drv1962_KbdInstall;
  if Line[1] = Chr($1B) then goto LExit;
  if Line[1] = Chr(0) then
  begin
    case Line[2] of
      #$3B: P71_BootSequence;
      #$3C: P14_LevelDepotDialog;
      #$3D: SoundFlag := Ord(SoundFlag = 0);
      #$3E: P78_Unit15D7_Wrap;
      #$3F: P61_ShowList_WaitKey;
    end;
  end;
  goto LLoop;
LExit:
end;

{ ================= PROC 80 G3 0x4EA2 frame 8, ret C2 0004 ================= }
{ p89 MEASURED: this is no longer a top-level function — it is the NESTED }
{ `Pow2` of PROC 81 (the target's Pow2 sits immediately BEFORE p80 @0x4EEA }
{ and both of its call sites push the STATIC LINK: `push <arg>; push bp; }
{ call`). Its RESULT TYPE must be **Integer**: the target's rel 0xF8 `cwtd` }
{ widens the CALL RESULT (Word -> `xor dx,dx`), probe-verified (PB89.PAS). }

{ ================= PROC 81 G3 0x4EEA frame 12, near ================= }
{ PHeapByte/TByteArr/PByteArr moved G3 program-top-level -> proc-local }
{ (codegen-neutral, P53 local-type precedent). p89 MEASURED (probe PB89.PAS, }
{ all four gates: masked compare, 201-insn opcode stream, code-segment reloc }
{ set (9,29,10E,188,19B,1AE,1C1,1D4,1E7), nested Pow2 == target 0x4EA2): }
{   (a) the allocation is TP6's 2-arg intrinsic on the INDEXED var, }
{   (b) SrcTab is a 2-D table (U1: array[0..60,0..3]), }
{   (c) the J-body is plain Pascal with Pow2 NESTED and returning Integer }
{       (the cwtd widens the call result; Word gives `xor dx,dx` = 1 B long). }
procedure P81_AllocBuild;
type
  PHeapByte = ^Byte;
  TByteArr = array[0..$0FFF] of Byte;
  PByteArr = ^TByteArr;
var W1,W2,W3,W4,J,W6,W7,WC: Word;
    AB: Byte;
    PadB: Byte;
  function Pow2(N: Word): Integer;
  var I, R, Q: Integer;
  begin
    R := 1;
    Q := N;
    (* VERBATIM for-shape without bound-temp (frame 8 held, no [-0A] freeze). *)
    (* PORT P4.1: `mov ax,1 / cmp ax,Q / jg Done` (so Q < 1 leaves R = 1) then
       `R := R shl 1` once per I = 1..Q -- a plain counted loop. *)
    for I := 1 to Q do R := R * 2;
    Pow2 := R;
  end;
begin
  for W1 := 0 to $3C do
  begin
    for W2 := 0 to 3 do
    begin
      HalPairAlloc(HeapTab[W1, W2], $28);   { PORT P6.5: the target's own
         `GetMem(HeapTab[W1,W2], $28)` -- the pair is written into ByteTab's
         bytes (U1.HeapTab is the target's own 61x4 view) and names the HAL
         heap arena, so HalFarPtr resolves it like the CPU resolved the DOS one. }
      PHeapByte(PairPtr(HeapTab[W1, W2]))^ := 1;
      PByteArr(PairPtr(HeapTab[W1, W2]))^[1] := 8;
      W6 := 2;
      W7 := 2;
      for W3 := 1 to 4 do
      begin
        for W4 := 1 to 8 do
        begin
            WC := (Word(PByteArr(PairPtr(SrcTab[W1, W2]))^[W6]) * 256) +
              PByteArr(PairPtr(SrcTab[W1, W2]))^[W6 + 1];
            AB := 0;
            for J := 0 to 7 do
            begin
              if ((Longint(WC) and Longint(Pow2(J * 2))) * 3) <> 0 then
                AB := AB + Pow2(J);
            end;
          PByteArr(PairPtr(HeapTab[W1, W2]))^[W7] := AB;
          Inc(W7);
          Inc(W6, 4);
        end;
      end;
    end;
  end;
      { p149: REFUTED guess (Zahlen/DisplayMap).  The target's own operands at
        these six sites are ByteTab rows 8,2,0,0,4,3 -> DumpTab records 1..6
        (0x1592/0x1532/0x1512/0x1512/0x1552/0x1542 -> 0x1922..0x1972), 16 B
        each, through the PLAIN copy System:0x09F6. }
      DumpTabRow[1] := ByteTabRow[8];
      DumpTabRow[2] := ByteTabRow[2];
      DumpTabRow[3] := ByteTabRow[0];
      DumpTabRow[4] := ByteTabRow[0];
      DumpTabRow[5] := ByteTabRow[4];
      DumpTabRow[6] := ByteTabRow[3];
end;

{ ================= PROC 82 G3 0x5153 frame 202, near ================= }
procedure P82_CopyrightAndCheatFlags;
var F: Word;
    S1: String[255];
begin
  S1 := '(C) Copyright 1987,1992 by d'#129'si computer software, Lorch Germany';
  S1 := 'Grafik: Tobias Schwinn, Programm: Thilo Schwinn';
  FileIdxA9F4 := 1;
  P04_InitSpriteTables; { p78 wire: target near call img 0x5190 -> 0x00AE }
  if ParamStr(1) = 'fast' then
  begin
    FastFlag := 1;
    FanTab[29] := FanTab[28];
    FanTab[30] := FanTab[28];
    FanTab[31] := FanTab[28];
  end
  else FastFlag := 0;
  if ParamStr(2) = 'cheat' then CheatFlag := 1 else CheatFlag := 0;
  P81_AllocBuild;
  SoundFlag := 1;
  P05_SnapshotLevel; { p78 wire: target near call img 0x5213 -> 0x01EE }
  P55_InitJumpTables;
  P01_FillBag; { p78 wire: target near call img 0x5219 -> 0x0000 }
  TogA82A := 0;
  SubLevel := 0;
  AuxA756 := 3;
  AuxA75A := 0;
  for F := 0 to $64 do
  begin
    TileFlag[F] := 0;
    TileCost[F] := 0;
    FlagA8F8[F] := 0;
    FlagA95E[F] := 0;
  end;
  FlagA8F8[$0F] := 1; FlagA8F8[$10] := 1;
  FlagA95E[$0F] := 1; FlagA95E[$10] := 1; FlagA95E[$07] := 1;
  TileFlag[$10] := 1; TileFlag[$03] := 1; TileFlag[$1B] := 1; TileFlag[$1C] := 1;
  TileFlag[$1D] := 1; TileFlag[$02] := 1; TileFlag[$08] := 1; TileFlag[$41] := 1;
  TileCost[$0F] := 1; TileCost[$00] := 1; TileCost[$43] := 1; TileCost[$03] := 1;
end;

{ ================= PROC 83 G3 0x5301 frame 100, halt tail ================= }
{ ---- PORT P4.2 (p25): the target's own bank prologue ---------------------
  Every U1..U6 bank SEGMENT begins with the unit's 36-B pointer thunk + 12 B of
  body-init, so the bank's payload — and every offset the game publishes for it —
  starts at 0x0030, while the buffer the thunk hands out is the payload itself.
  tools/make_banks.py builds the object with those 0x30 bytes in front and the
  spec's symbol on the payload, so `@U6Data` really is page:0x0030 and the far
  registry's base is the PAGE (this subtraction).  MEASURED (p24): the ORIGINAL's
  own SprTab pairs are 0x0030, 0x00B2, 0x0134, and the port's were 0x0000,
  0x0082, 0x0104 - off by exactly this. }
const BANK_PROLOGUE = $30;
{ ---- PORT P4.1: the machine layer's own startup -------------------------
  In DOS the loader placed U1..U6 + ERRB at their own segments and the unit
  thunks published them; the port links each bank as a 64 KB-aligned ELF object
  (tools/make_banks.py gates `base and $FFFF = 0` and the distinct segs), so
  `base shr 16` is the port's stand-in for the DOS segment word and
  `HalFarPtr(seg, ofs)` resolves the game's own seg:ofs data pointers.  SDL
  video/input/timer/audio are this same startup's other half: the DOS original
  got them from the CRT and the BIOS. }
procedure HalBootPort;
var I: LongInt;
begin
  HalVideoInit('Dot Valley', 3);
  HalInputInit;
  HalTimerInit;
  HalAudioInit;
  HalFarClear;
  HalBlkInit;     (* PORT P6.5: the game's own heap as a registered far segment
                     (HalPairAlloc writes its seg:ofs into the game's 4-B slots:
                     ScreenPtr @0xAA02, HeapTab's 244 blocks) *)
  HalFarRegister(Word(PtrUInt(U1_DataPtr) shr 16), PByte(PtrUInt(U1_DataPtr) - BANK_PROLOGUE), 32048);
  HalFarRegister(Word(PtrUInt(U2_DataPtr) shr 16), PByte(PtrUInt(U2_DataPtr) - BANK_PROLOGUE), 32048);
  HalFarRegister(Word(PtrUInt(U3_DataPtr) shr 16), PByte(PtrUInt(U3_DataPtr) - BANK_PROLOGUE), 32048);
  HalFarRegister(Word(PtrUInt(U4_DataPtr) shr 16), PByte(PtrUInt(U4_DataPtr) - BANK_PROLOGUE), 32816);
  HalFarRegister(Word(PtrUInt(U5_DataPtr) shr 16), PByte(PtrUInt(U5_DataPtr) - BANK_PROLOGUE), 32048);
  HalFarRegister(Word(PtrUInt(U6_DataPtr) shr 16), PByte(PtrUInt(U6_DataPtr) - BANK_PROLOGUE), 38384);
  HalFarRegister(Word(PtrUInt(@ErrScreenData) shr 16), PByte(@ErrScreenData), 4000);
  HalBootKeys;   (* PORT P4.1: VP_BOOT_KEYS -- scripted input for a headless run *)
end;

{$I vp_dgroup_pins.inc}

{ ===== PROGRAM MAIN BLOCK: target img 0x5301 (census idx82, frame 0x100,
  108 B, Halt-terminated, NO ret) ===================================== }
{ PORT P4.1: the program's first statement is `HalBootPort` (the machine startup
  above) - in DOS that half was the loader + the CRT, not game code. }
{ p85: FLATTENED from `procedure P83_Startup` + `begin P83_Startup; end.`
  into the program block itself.  The target's 0x5301 code is the PROGRAM'S
  OWN MAIN BLOCK, not a procedure: the nine unit-init `9A` calls at
  0x52D4..0x5301 fall THROUGH into the prologue at 0x5301, and there is no
  `ret` after the Halt tail at 0x5367 (the procedure form emits one and a
  `call` in front).  MEASURED (p85 build 1): the tail `89 EC 5D 31 C0 9A <Halt>`
  is TP6's OWN program-block exit epilogue — an explicit `Halt` plus
  `asm mov sp,bp / pop bp` made it appear TWICE (block 118 B vs the target's
  108); the source therefore ends with its last statement and the block's
  108 B fall out on the second build.  The frame 0x100 is exactly ONE String temp — the
  ParamStr result at SS:bp-0x100 (`8D BE 00 FF` = lea di,-0x100(%bp)) — so the
  source compares ParamStr(3) with the literal directly (target `9A 5F11:8039`
  = ParamStr into the temp, then `9A C70B:8039` = the string compare against
  CS:'edit') instead of the old `PS := ParamStr(3); if PS[1] = 'e'` form,
  which built a 0x200 frame (PS + a hidden 256 B temp), a 0xFF string assign
  and a char compare.  The two Pointer-param call sites keep their db-pinned
  CS offsets (see the pool note: 52BA TITELD.CVS / 52CA hival.dat are the
  target's pool addresses; a String-typed HLP/DRV param would emit the same
  shape symbolically — see LOG p85). }
begin
  HalBootPort;   (* PORT P4.1: HAL startup + the data-bank publication *)
  PortDgroupCheck;  (* PORT P4.3: the DGROUP pinning gate (vp_dgroup_pins.inc):
                       HalDgCheck proves every pinned global sits at the TARGET's
                       own DS offset, the typed constants land in the image, and
                       the ranges the port cannot reproduce are counted. *)
  HalTraceSetup;    (* PORT P4.3: --trace-out=FILE --frames=N --keys=FILE (or the
                       VP_TRACE_OUT/VP_TRACE_FRAMES/VP_TRACE_KEYS env vars) *)
  (* PORT (2026-10-16): THE BOOT SCREENS ARE NEVER SCALED.  `H0871` sets mode $12 and decodes
     the TITELD title art — that IS the initial splash — and the user wants it at the original's
     own size: "there is no need for any scaling modes to scale the initial splash screen.  it
     must be fixed at 1x for all modes".  The title waits for its key inside H0871, so the flag
     has to be up before the call; the ERRB notice and the copyright screen follow as boot
     screens and are 1:1 for the same reason. *)
  HalInSplash := True;
  HLP.H0871_FileOpenHelper('TITELD.CVS', 2);
  if P07_CheckVideo then
  begin
    DRV.Drv200E_Init;
    P82_CopyrightAndCheatFlags;
    HalInSplash := False;
    if ParamStr(3) = 'edit' then
    begin
      P76_LevelRunner;
      P72_SaveLevel;
    end;
    DRV.D140B_HiLoad(DRV.HiscorePtr, 'hival.dat');
    P79_MenuDispatcher;
  end;
end.
