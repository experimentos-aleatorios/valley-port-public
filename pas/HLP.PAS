unit HLP;
{$S+,X+,I+}
{ HLP: init-LESS by design (no initialization section -> no init-table slot).
  14 helper procs (H0000..H0871, seg-off order) ported VERBATIM from
  /tmp/pilots/g5/G5.PAS helper seg 36DF (G5 lines 1088-2298).
  No vars (0 DGROUP, as the target). No uses in the target (System only) —
  helpers reference no U1/DRV globals (verified); consts/types are local here.
  No far/near keywords (playbook AGENT_WAVES.md s5); $F regions in impl only.
  No initialization section ever.
  PORT P3.0/P3.4/P3.5: this unit is now free of BOTH of the machine couple it
  had.  P3.0 removed the ONE non-asm diagnostic of the whole spec
  (`VBank ... absolute $A000:$0000`); P3.4 turned the 13 `Ptr($A000, …)`
  window sites into `HalWinPtr`; P3.5 retired `VBank` itself and replaced the
  remaining asm with HAL calls: the INT 10h video mode/VGA-detect/palette set
  (H0000/H002D/H0054/H0069/H0082/H03A8), the nested H00A1 RLE expander (real
  Pascal), the H0492 TITELD driver's static-link asm (real Pascal — the
  parent's own locals by name), the two 3CE/3CF GC prologues
  (HalVideoGcInit) and the two DAC block loads (HalPaletteSetDacBlock).
  The ONLY asm left is H0859_KeyPause's double `mov ah,7 / int $21` — the
  BIOS key wait, which is P3.2's (input) item. }
interface

uses
  hal_sdl;   (* PORT P3.0: the HAL owns the A000 window; no such uses in the target *)
const
  DSImgBase = $3AA0;
  TiteldHeapSize = $88B8;
  ImageHeapSize = $FA00;

type
  PByte = ^Byte;
  PWord = ^Word;
  PPointer = ^Pointer;
  PStr = ^String;
  PBytes = ^TBytes;
  TBytes = array[0..$7FFF] of Byte;
  PHeapRec = ^THeapRec;
  THeapRec = record P: Pointer; N: Word; end;

{ PORT P3.0/P3.5 — WHERE THE A000 WINDOW WENT.  The target declared
  `VBank: array[0..32767] of Byte absolute $A000:$0000` here — the ONE
  diagnostic FPC rejected outside an asm block, of 1,642 for the whole spec.
  P3.0 aliased it to the HAL's window buffer; P3.5 RETIRED it: the only two
  places that wrote through it (H03C3_RleToVram's run and single-byte stores)
  now write through `HalWinPtr`, which resolves the window offset into the
  plane the Sequencer Map Mask selected — the same addressing the target got
  from the hardware.  HLP therefore has NO DGROUP variables again, as the
  target has (`0 DGROUP`, see the header comment). }

{ p81: TiteldMagic DELETED - it is not in the target's DGROUP window (the
  target keeps those 19 bytes in HLP's CODE segment as H0492's string literal);
  a DGROUP copy here would shift every later unit's block by 20 B.
  p81: the three palette constants ARE the target's HLP DGROUP block
  [0x186,0x1A8) = 0x22 B (p80 item 4); they are made live by HPalA/HPalB. }
const
  IdxTabA: array[0..15] of Byte = (
    $00,$01,$02,$03,$04,$05,$06,$07,$08,$09,$0A,$0B,$0C,$0D,$0E,$0F);
  IdxTabB: array[0..15] of Byte = (
    $00,$01,$02,$03,$04,$05,$06,$07,$08,$09,$0A,$0B,$0C,$0D,$0E,$0F);
  Pad01A6: Word = $0000;

{ p138 NEAR/FAR RESTRUCTURE (probe-measured; probes/p138_hlp_nearfar/):
  only the two procs the target emits FAR (`5d ca 0c 00` at 0x7d1 / `5d ca 06 00`
  at 0x915) are declared here.  An interface declaration is FAR in TP 6.0 no
  matter what the F-directive says (p116), and the other TWELVE procs are
  IMPLEMENTATION-ONLY and therefore NEAR (`5d c3`/`5d c2`, probe PU138/NF) --
  which is the target's own form (3x near-no-arg ret + 9x near ret-imm + 2x
  far).  p137 measured our 14 procs ALL far. }
{ p138: the parameter order is (P, X, var F) -- NOT the tree's old
  (var F; A, B; P) -- because H07D5's call site pushes F, then a 4-BYTE zero
  argument, then P (target HLP 0x82a..0x83c), and TPC pushes right-to-left. }
procedure H0798_TiteldAlloc(var F: File; X: Longint; var P: Byte);
{ p138: PROCEDURE, not function -- the target's frame is 0x208 with no result
  slot and no `mov -0x1(%bp),%al` epilogue (ours was 0x20a + the load; probe
  PU138/NF measured function 0x20a vs procedure 0x208 for identical locals). }
procedure H0871_FileOpenHelper(Name: String; Mode: Word);

implementation

{$F-}
function H0000_VgaDetect: Boolean;
var Sv: Byte;
begin
  (* TRACED 36DF:0000 len 45, near C3, frame 2, no params, VGA detect *)
  (* frame 2 is Sv at BP-2 plus result at BP-1 sharing one word, no extra *)
  (* Sv holds AL via 88 46 FE, cmpb 80 7E FE 1A, movb C6 46 FF, load 8A 46 FF *)
  (* PORT P3.5: `mov ax,$1A00 / int $10 / mov Byte Ptr Sv,al` is the BIOS
     display-combination query -> HalVideoDetect.  The value has no trace
     evidence; the observable is the branch (H0871 exits the load when this
     returns False, and the title art IS on screen in the oracle's frame 0),
     so the HAL returns the value that takes the target's branch. *)
  Sv := HalVideoDetect;
  if Sv = $1A then
    H0000_VgaDetect := True
  else
    H0000_VgaDetect := False;
end;

{$F-}
procedure H002D_GetMode(OutP: Pointer);
var Rsv: Word;
begin
  (* TRACED 36DF:002D len 39, near C2 04, frame 2, one far ptr param *)
  (* AX is 0F00 INT 10 get video mode, AL byte store at BP-1 plus reload *)
  (* plus xor AH AH, LES DI at BP+4 via db, word store to ES DI *)
  (* near BP+4 shape, far fallback would read BP+6 delta 2 plus CA *)
  (* Rsv keeps frame 2 EXACT, body uses db so bytes match valley *)
  (* PORT P3.5: `mov ax,$0F00 / int $10` -> HalVideoGetMode, and the far
     pointer store (`les di,[bp+4] / mov es:[di],ax`) is the caller's own
     `var OutP: Pointer` written through PWord — the mode word is what the
     target stores (its body zeroes AH before the store). *)
  Rsv := HalVideoGetMode;
  PWord(OutP)^ := Rsv;
end;

{$F-}
procedure H0054_SetMode(Mode: Word);
begin
  (* TRACED 36DF:0054 len 21, near C2 02, frame 0, AH 00 INT 10 set mode *)
  (* AX from BP+4 via db so near offset holds even when linked far *)
  (* far fallback reads BP+6 delta 2 plus CA at ret, body stays EXACT *)
  (* PORT P3.5: `mov ax,[bp+4] / mov ah,0 / int $10` -> INT 10h AH=00h;
     only AL (the low byte of Mode) reaches the BIOS, and that is what the
     HAL's mode register takes. *)
  HalVideoSetMode(Byte(Mode));
end;

{$F-}
procedure H0069_PaletteA;
begin
  (* TRACED 36DF:0069 len 25, near C3, frame 0, AX 1002 palette block *)
  (* ES is image DGROUP $3AA0 and DX is $0186, immediates are ADDR, see preds *)
  (* PORT P3.5: `mov ax,$1002 / ES:DX = IdxTabA / int $10` -> the HAL's
     attribute-palette block.  The BIOS reads 17 bytes (16 registers plus the
     overscan); IdxTabA is the 16 the target owns, and the 17th is IdxTabB[0]
     (= 0) next to it in the target's DGROUP. *)
  HalPaletteSetIdx(PByte(@IdxTabA[0]), 16);
end;

{$F-}
procedure H0082_SetDac(P10, P8, P6, P4: Word);
begin
  (* TRACED 36DF:0082 len 31, near C2 08, frame 0, AX 1010 single DAC *)
  (* PARAM ORDER image-first: P10 at BP+$0A to BX, P8 at BP+8 to DH *)
  (* P6 at BP+6 to CH, P4 at BP+4 to CL, RGB order UNCERTAIN *)
  (* byte loads use db so bytes are EXACT and the source still compiles *)
  (* mov bx P10 now reads 8B 5E 0A EXACT after reorder, db trio kept *)
  (* BX load is db 8B 5E 0A to force near BP+0A: Pascal mov bx,P10 emits *)
  (* 8B 5E 0C under far link (+2 shift, div+0xF), db pins near shape *)
  (* near BP+4 6 8 shape with db 8A 4E 04 trio, far fallback shifts *)
  (* each disp by 2 and ret reads CA 08 vs C2 08 delta 1 *)
  (* PORT P3.5: `mov ax,$1010 / int $10` is INT 10h AH=10h AL=10h — set ONE
     DAC register: BX = colour number, DH = red, CH = green, CL = blue.  The
     asm's register roles name the parameters (P10 = BX = colour, P8 = DH =
     red, P6 = CH = green, P4 = CL = blue), so the call keeps that order. *)
  HalPaletteSetDac(P10, P8, P6, P4);
end;

{$F-}
procedure H018F_LoadImage640(Name, FlagP: Pointer);
var
  S: String[255];
  F: File;
  St: Word;
  Row: Integer;
  Pln, Off, Mask, Tmp, Dummy: Word;
  Buf: array[0..$26B] of Byte;
  HeapP: Pointer;
  Hdr: array[0..47] of Byte;
  {$F-}
  procedure H00A1_RleExpand;   (* p144: NESTED in H018F *)
  var B, B2: Byte; OutP: Integer;
  begin
    (* TRACED 36DF:00A1 len 238, near C2 02, frame 4, one word param *)
    (* LINKSPEC-b 2026-10-11 r7: moved impl-only forward (VALLEY near); *)
    (* H018F caller now near E8, ret C2 predicted; numeric bp+4 pins are *)
    (* now TRUE param base (were fiction under far link); G5M direct *)
    (* force-link removed, linkage via H0871-to-H018F static chain; *)
    (* VERBATIM ASM 2026-10-11: VALLEY byte stream at img 0x36E91 *)
    (* transcribed to TP6 inline asm, prologue plus epilogue stay *)
    (* compiler generated (frame 4 plus S plus, 1 word param, CAND EXE *)
    (* prologue 55 89 E5 B8 04 00 9A seg off 83 EC 04 EXACT but seg *)
    (* ADDR, epilogue 89 EC 5D plus ret class open per forwards plan) *)
    (* slots: B byte at BP-1, B2 byte at BP-2, OutP Integer at BP-4, *)
    (* all three named in asm so no local strips and frame stays 4 *)
    (* p144 2026-10-14: this proc is NESTED in H018F, so the value at *)
      (* [bp+4] is the STATIC LINK the compiler pushes -- same 8B 7E 04 *)
    (* bytes as the old FramePtr word param, now compiler-generated. *)
    (* pins near shape, G3 P67 P75 precedent for mov di bracket bp+4) *)
    (* SS forms follow G3 build proven precedent (mov word ptr ss, add *)
    (* ax word ptr ss); LES plus INC-mem plus ADD-mem plus push-ss SS *)
    (* forms are predicted exact with no pilot precedent, build decides *)
    (* lcall sites are db pins (no symbol for 1128 114B intrinsics, seg *)
    (* ADDR, offs per disasm KNOWN_CALLS), EB 00 quirk is db pin *)
    (* ENC PINS 2026-10-11 FRESH r6: TPC add di ax emits 01 C7, valley *)
    (* is 03 F8 at all 5 sites, db pinned; TPC mov dx ax emits 89 C2 *)
    (* valley is 8B D0 at 2 sites, db pinned; TPC sub ax dx emits 29 D0 *)
    (* valley is 2B C2 at 2 sites, db pinned; all same len, frame kept; *)
    (* ret C2 predicted after r7 impl-only move, rebuild decides *)
    (* PORT P3.5: this is REAL PASCAL now.  The three asm blocks were the loop
       frame (OutP < $140), the stream fetch through the STATIC LINK to H018F's
       own locals (`mov di,[bp+4]` = the parent's BP, then `ss:[di-$18E]` =
       Dummy and `les di,ss:[di-$3FE]` = HeapP), and the two length updates.
       In Pascal the parent's locals are reachable BY NAME, which is exactly
       what the frame walks read, so the ports to Buf/HeapP/Dummy are the same
       bytes at the same offsets.  The stream grammar (target-disassembled):
         B < $80  literal run of B+1 bytes          (`Move`, Dummy += B+1)
         B = $80  nothing (the byte is consumed)
         B > $80  the next byte repeated $101-B times (`FillChar`), OutP += $101-B
       and one row of the 640-wide image is $140 = 320 output bytes. *)
    OutP := 0;
    while OutP < $140 do
    begin
      B := PBytes(HeapP)^[Dummy];
      Inc(Dummy);
      if B < $80 then
      begin
        Move(PBytes(HeapP)^[Dummy], Buf[OutP], B + 1);
        Inc(Dummy, B + 1);
        Inc(OutP, B + 1);
      end
      else if B > $80 then
      begin
        B2 := PBytes(HeapP)^[Dummy];
        Inc(Dummy);
        FillChar(Buf[OutP], $101 - B, B2);
        Inc(OutP, $101 - B);
      end;
    end;
  end;
begin
  (* TRACED 36DF:018F len 537, near C2 08, frame $42E, two far ptr params *)
  (* frame $42E is 1070 decimal DECL PROVEN 2026-10-12: S256 plus F128 *)
  (* plus 7 words 14 plus Buf620 plus HeapP4 plus Hdr48 = 1070 *)
  (* (256+128=384, +14=398, +620=1018, +4=1022, +48=1070) *)
  (* SLOT BASES vs VALLEY LEA disps: S-100 at 1A3, F-180 at 1E7 1F8 207 *)
  (* 220 247, St-182 store 1E3, Row-184 init 2B0, Pln-186 init 2D1, *)
  (* Off-188 init 2C7 lea 2EF, Mask-18A init 2CB load 2E3, Tmp-18C init *)
  (* 263 push 26D, Dummy-18E zero 286, Buf-3FA lea 2EF, HeapP-3FE store *)
  (* 1D6 les 226 push 331, Hdr-42E lea 20D index 35C 371 386, ALL MATCH *)
  (* ROW SIGNED kept: Row Integer emits cmp 10 jl 7C at 2BE, Word would *)
  (* emit jb 72 div; Integer same 2 byte frame so slot math unchanged *)
  (* PARAM ORDER image-first: Name at BP+8 FlagP at BP+4, C2 08 EXACT *)
  (* ORDER 2026-10-11: valley is StrCopy Name, Flag 0, MemAvail gate, *)
  (* GetMem FA00, IOResult to St, Assign Reset, BlockRead 30 header, *)
  (* FileSize minus 30 BlockRead to heap, Close IOResult gate, H0069, *)
  (* 16 DAC, OUT triple, row loop, FreeMem, DAC loop, flag 1; pilot old *)
  (* order and missing FilePos second read Close gate FreeMem were bugs *)
  (* ROW LOOP 2026-10-12: valley outer for Row 0 to 1DF calls H00A1 *)
  (* with push BP 55 plus near E8 each row, planes 1 to 4 only when Row *)
  (* ge 10 (cmp 10 jl skip), plane select OUT 3C4 2 plus OUT 3C5 Mask *)
  (* with Mask doubling 1 2 4 8 and Off striding 50, MemMove 4A bytes *)
  (* from Buf Off to A000 colon (Row-8)*50+3; rowbuf src is Buf Off *)
  (* PUSH-BP 2026-10-12: SavedBP slot dropped, db 55 pins push bp byte *)
  (* (H0798 asm push bp did NOT emit 55), call H00A1 near E8 rides *)
  (* r7 linkspec-b forwards, far prefix n/a near to near *)
  (* DAC LOOPS 2026-10-12: loop1 is H0082 Tmp 0 0 0, loop2 is H0082 Tmp *)
  (* plus Hdr RGB shr 2 (6 bit DAC); Dummy word at -18E zeroed after *)
  (* loop1 per 284 xor plus mov, Pascal Dummy assign 0 keeps shape *)
  (* MASK OUT 2026-10-11: valley al-first order (B0 02 BA C4 03 EE) kept *)
  (* H018F LAYOUT PROVEN 2026-10-12: FSize SavedBP Pad decls dropped; *)
  (* BlockRead header plus DAC loop2 retargeted Pad to Hdr; Move src *)
  (* retargeted Pad Off to Buf Off; all LEA disps verified above *)
  S := PStr(Name)^;
  PByte(FlagP)^ := 0;
  (* p138: the target's H018F calls System:0x2B8 = MaxAvail, not MemAvail
     (0x29C).  Probe PU138/R2 measured both offsets in one link (MaxAvail =
     0x2B8, MemAvail = 0x29C), and our own System segment -- byte-identical to
     the target's -- carries the MaxAvail entry at 0x2B8. *)
  if MaxAvail < ImageHeapSize then Exit;
  GetMem(HeapP, ImageHeapSize);
  St := IOResult;
  (* PORT P4.8: in DOS this name was necessarily in the process's own directory;
     `HalDataFile` resolves it there and also next to the binary / --data-dir. *)
  Assign(F, HalDataFile(S));
{$I-}
  Reset(F, 1);
  BlockRead(F, Hdr, $30);
  (* FILESIZE 2026-10-11 FULL TRACE: valley evaluates second BlockRead *)
  (* as BlockRead(F, HeapP, FileSize(F) minus $30) in ONE statement with *)
  (* nested FileSize call 3980 colon 10B3 (push F push HeapP push F call *)
  (* sub 30 sbb), FilePos would read 0 bytes since pos is $30 already *)
  (* which is logic bug, FSize decl dropped 2026-10-12 frame kept $42E *)
  BlockRead(F, PByte(HeapP)^, FileSize(F) - $30);
  Close(F);
{$I+}
  if IOResult <> 0 then Exit;
  H0069_PaletteA;
  for Tmp := 0 to 15 do
  begin
    (* PUSH0 2026-10-12r3: loop1 was an asm pin of the target's own call site
       (`push Tmp` + 3 x `B0 00 50` + `call H0082_SetDac`).
       PORT P3.5: it is REAL PASCAL again, in the target's own argument order —
       TP pushes arguments in DECLARATION order, so the first pushed (Tmp) is
       H0082's first declared parameter, and the asm's register roles name them
       (P10 = colour, P8 = red, P6 = green, P4 = blue).  loop1 = colour Tmp to
       black. *)
    H0082_SetDac(Tmp, 0, 0, 0);
  end;
  Dummy := 0;
  (* PORT P3.5: the six `out 3CE/3CF` pairs are the Graphics Controller
     prologue (index 1 = Enable Set/Reset <- 0, index 0 = Set/Reset <- $0F,
     index 5 = Mode <- 0 = write mode 0); H018F and H0492 write the same
     three registers, and H0492's second copy closes the plane decode. *)
  HalVideoGcInit;
  for Row := 0 to $1DF do
  begin
    H00A1_RleExpand;
    if Row >= $10 then
    begin
      Off := 0;
      Mask := 1;
      for Pln := 1 to 4 do
      begin
        (* PORT P3.4: the sequencer Map Mask (out 3C4/3C5 idx 2) is a HAL call,
           so the Move below lands in the plane the target selected. *)
        HalSeqMapMask(Mask);
        (* MOVE 2026-10-12 FRESH 545 vs 537 audit: cand dest was AX-form *)
        (* 05 03 00 8B F8 (add ax,3 mov di,ax, 5) vs valley DI-form 8B F8 *)
        (* 81 C7 03 00 (mov di,ax add di,3, 6); cand 1 SHORT so jl at +0x135 *)
        (* is 63 vs 64 shadow; VBank push order B8 00 A0 50 57 LANDED, only *)
        (* plus-3 computation missed; db-pin valley 42B Move per P21 verbatim *)
        (* precedent (FAR seg colon off ADDR masked, dead in pilot Mode 0 *)
        (* path so link seg safe); frame-slots kept *)
        (* PORT P3.4: `Ptr($A000, $0003)` -> HalWinPtr($0003): the window
           offset is unchanged ($0003 = the target's own +3), the PLANE now
           comes from the mask set above instead of absolute segment $A000. *)
        Move(Buf[Off], PBytes(HalWinPtr($0003))^[(Row - 8) * $50], $4A);
        Inc(Mask, Mask);
        Inc(Off, $50);
        (* ADDACC 2026-10-12: load-op-store gave 03 86+89 8B+05+89; Inc *)
        (* predicts 01 86 76 FE add-mem plus 83 86 78 FE 50 addw-imm, *)
        (* minus 10 len total, frame kept, rebuild decides *)
      end;
    end;
  end;
  FreeMem(HeapP, ImageHeapSize);
  for Tmp := 0 to 15 do
  begin
    (* DAC2 2026-10-12 FRESH 545 audit: the block below used to be the target's
       own call site pinned (`push Tmp`, then 3 x [mov di,Tmp*3; mov al,
       Hdr[di+k]; shr ax,1 twice; push ax], `call H0082_SetDac`).
       PORT P3.5: REAL PASCAL, same argument order as the pushes —
         P10 = Tmp (colour), P8 = Hdr[3Tmp]   (red),
         P6 = Hdr[3Tmp+1] (green),  P4 = Hdr[3Tmp+2] (blue),
       each >> 2 because the file carries 8-bit values and the DAC is 6-bit
       (`30 E4 D1 E8 D1 E8` = zero-extend then shift right twice). *)
    H0082_SetDac(Tmp, Hdr[Tmp * 3] shr 2, Hdr[Tmp * 3 + 1] shr 2,
                 Hdr[Tmp * 3 + 2] shr 2);
  end;
  PByte(FlagP)^ := 1;
end;

{$F-}
procedure H03A8_PaletteB(Ignored: Word);
begin
  (* TRACED 36DF:03A8 len 27, near C2 02, frame 0, param ignored in body *)
  (* AX 1002 ES DGROUP DX $0196 palette block variant B, called from 0492 *)
  (* PORT P3.5: same INT 10h AX=1002 as H0069, with IdxTabB -> HAL call.  The
     parameter really is ignored in the target's body (C2 02 just pops it). *)
  HalPaletteSetIdx(PByte(@IdxTabB[0]), 16);
end;

{$F-}
procedure H03C3_RleToVram(Src: Pointer; N: Word);
var
  OutP, Pos, Cnt: Word;
  B: Byte;
begin
  (* TRACED 36DF:03C3 len 187 (0xBB) to 0x3726E, near C2 06, frame 8 *)
  (* gap 0x3726E-0x37282 is 20 byte TITELD magic data, not code, kept as *)
  (* TiteldMagic const; ranges hi 0x3726E is correct, old len 207 wrongly *)
  (* counted the gap, fixed per procscan bound at next prologue 0492 *)
  (* VAR SHAPE 2026-10-11: valley OutP at BP-2 Pos at BP-4 Cnt word at *)
  (* BP-6 B byte at BP-7 single byte reused for value, no B2 no Pad, *)
  (* frame 8 EXACT with decl OutP Pos Cnt Words plus B Byte *)
  (* PARAM ORDER image-first kept: Src at BP+6 LES, N at BP+4, C2 06 EXACT *)
  (* DOUBLE DEREF 2026-10-11: valley Src is address of caller heap ptr *)
  (* (les BP+6 then les es DI plus Pos), single deref read pointer bytes *)
  (* as data which is logic bug, PBytes of PPointer deref plus Pos index *)
  (* matches les add shapes, record cast for bound below emits les *)
  (* plus cmp es DI plus 4 EXACT per BOUND THREAD note *)
  (* A000 DEST 2026-10-11r3 FULL TRACE: valley single bytes go to A000 *)
  (* colon OutP AND FillChar dest both via direct seg colon ofs loads *)
  (* (mov OutP to di, mov A000 to ax, push ax push di; mov B to al, mov *)
  (* OutP to di, mov A000 to si, mov si to es, store), pilot old Ptr *)
  (* deref materialized the pointer then re-split (mov OutP to ax, mov *)
  (* A000 to dx, mov ax to di, mov dx to es, plus 4 plus 1 bytes, len *)
  (* 194 vs 187); Mem seg colon ofs form keeps push A000 push OutP *)
  (* shapes with value-first single store *)
  (* R4 2026-10-11 FRESH plus 7 AUDIT: 194 minus 187 is plus 7, not plus 5; *)
  (* old plus 4 plus 1 note undercounted by 2; full split is plus 1 shl *)
  (* (B9 08 00 mov cx 3 vs B1 08 mov cl 2), plus 4 FillChar dest (mov ax *)
  (* plus mov dx plus mov di plus mov es 12 vs mov di plus mov ax 8), *)
  (* plus 2 single store (mov cl plus mov ax plus mov dx 16 vs mov al *)
  (* plus mov di plus mov si 14); shl count Byte vs Word open, VRAM dest *)
  (* Ptr vs Mem idiom open, coordinator probes; len and frame kept *)
  (* COUNT SHAPE 2026-10-11: valley count is le word of next two stream *)
  (* COUNT SHAPE 2026-10-11: valley count is le word of next two stream *)
  (* bytes (load shl 8 add, 4 stream bytes per escape), pilot old byte *)
  (* count was logic bug, Pos accounting plus 1 plus 1 plus 2 kept *)
  (* BOUND THREAD 2026-10-11 FULL TRACE: valley loop test never reads N *)
  (* param, it compares Pos against word at ES colon DI plus 4 where DI *)
  (* is Src deref (26 3B 45 04 jb), that slot is H0492 caller bound at *)
  (* HeapP plus 4 refreshed per plane; record cast emits les plus cmp *)
  (* es DI plus 4 EXACT, N param kept unused for C2 06, old Pos less N *)
  (* read BP+4 which is logic bug plus first-div shape bug *)
  (* FULL TRACE 2026-10-11: sections are xor OutP xor Pos, bound jb end, *)
  (* double deref fetch B inc Pos, cmpb 81 jne single else fetch B inc *)
  (* fetch le count word plus 2 FillChar A000 OutP add OutP, single mov *)
  (* A000 OutP inc OutP, jmp bound; VRAM dest and le count verified *)
  OutP := 0;
  Pos := 0;
  while Pos < PHeapRec(Src)^.N do
  begin
    B := PBytes(PPointer(Src)^)^[Pos];
    Inc(Pos);
    if B = $81 then
    begin
      B := PBytes(PPointer(Src)^)^[Pos];
      Inc(Pos);
      Cnt := PBytes(PPointer(Src)^)^[Pos] +
        (PBytes(PPointer(Src)^)^[Pos + 1] * 256);
      (* R11 S_MUL256: *256 emits B1 08 + D3 E0; shl 8 gave B9. *)
      Inc(Pos, 2);
      (* PORT P3.5: `FillChar(VBank[OutP], Cnt, B)` was a write into the A000
         window; it is now `HalWinPtr(OutP)`, i.e. the same window offset in
         the plane the caller's Sequencer Map Mask selected (H0492 sets
         `1 shl (Plane-1)` before each call — the target's own `out 3C4/3C5`).
         The run can end exactly at the plane's 0x9600 extent: the four TITELD
         streams expand to 38,400 bytes each, and HalWinPtr's window is that
         big. *)
      FillChar(HalWinPtr(OutP)^, Cnt, B);
      Inc(OutP, Cnt);
    end
    else
    begin
      HalWinPtr(OutP)^ := B;
      Inc(OutP);
    end;
  end;
end;


{$F+}
procedure H0798_TiteldAlloc(var F: File; X: Longint; var P: Byte);
var
  Pal: array[0..15, 0..2] of Byte;   (* DGROUP-free: -0x30..-0x01 *)
  N1: Word;                            (* -0x32, BlockRead result *)
  (* PORT P3.5: the target's N2 at -0x34 and HeapP at -0x38 are one HEAP
     RECORD — H03C3_RleToVram receives its caller's ADDRESS and reads the byte
     pointer at +0 and the bound at +4 (`les es:[di]` / `cmp es:[di+4]`).  A
     native `Pointer` is 8 bytes, so that adjacency is machine layout and
     cannot survive; the port makes the record explicit (THeapRec, declared in
     this unit's interface back when the routine was reconstructed) and passes
     @HeapRec, which H03C3 dereferences identically. *)
  HeapRec: THeapRec;                   (* the HeapP / bound pair *)
  {$F-}
    (* p142: NEAR, nested in H0798 -- the target's own structure (HLP 0x492,
       `ret 2` = the static link, `mov di,[bp+4]` + ss:[di+disp] frame walks). *)
    procedure H0492_TiteldCore;
  var
    Plane: Word;
    Buf4: array[0..3] of Byte;
    Counts: array[1..4] of Word;
    Seg, Ofs: Word;
    Magic: String[255];
    Scratch: Byte;
    (* FRAME 2026-10-12: 2+4+8+4+256+1 is 275 plus 1 pad is 276 is $114 *)
    (* EXACT vs VALLEY B8 14 01 plus 81 EC 14 01; order is BP-top-down *)
    (* so Plane-2 Buf4-6 Counts-E Seg-10 Ofs-12 Magic-112 Scratch-113 *)
    (* plus pad-114; caller heap-38-36 bound-34 result-32 palette-30 *)
    (* file+E long+C+A outflag+6; F Heap Pal N1 N2 Pad PadW overlays FF *)
    (* deleted, all fiction, every ref dies below *)
  begin
    (* TRACED 36DF:0492 len 774, near C2 02, frame $114, one word caller BP *)
    (* frame $114 is 276 decimal, 128 plus 32 plus 4 plus 4 plus 48 *)
    (* plus 60, Plane overlays Magic with absolute so it adds 0, PadW *)
    (* overlays Pad for header count words, Magic is dead after compare *)
    (* file var lives in caller frame via threading, pilot uses local F *)
    (* (Seek BlockRead addrs ADDR), heap record and outflag live in caller *)
    (* frame, heap value kept local (same GetMem sequence values), outflag *)
    (* stores threaded via db (CALLER slot, behavior critical, SSeg not *)
    (* used so no new intrinsic risk), GetMem caller overwrite skipped *)
    (* (leak fidelity nuance, documented, standalone leak free) *)
    (* MAGIC 2026-10-11: template at CS 047E is len 13 plus d 81 si dot *)
    (* CVS640x480x16 plus 1A (gap bytes, TiteldMagic const), pilot old *)
    (* dsi compare had 73 not 81 and len 16, fixed via const folded plus *)
    (* literal (CS push, StringCopy shape per R3); preload sets len 19 then *)
    (* BlockRead Magic 1 Length Magic then StrCompare, pilot old read 2 *)
    (* into Magic whole was shape bug *)
    (* SINGLE LITERAL 2026-10-11 FULL TRACE: gap 3726E holds 13 64 81 *)
    (* 73 69 2E 43 56 53 ... 1A (len 19) and valley emits ONE string load *)
    (* plus ONE StrCompare against CS 047E; adjacent quote plus hash parts *)
    (* form one lexical literal so no Concat temp calls, old plus form *)
    (* emitted extra calls which is shape plus length bug *)
    (* R3 CORRECTION 2026-10-11: the ONE load is StringCopy 0ADC with maxlen *)
    (* FF (push cs 047E, push Magic, push FF), NOT StrAssign 0AC2; build from *)
    (* same 19-char literal emits StringCopy too but with maxlen 1F *)
    (* (SizeOf Magic minus 1), so maxlen FF vs 1F plus dest lea minus 112 vs *)
    (* minus A0 stay open (dest-kind question, needs build probe, no edit); *)
    (* preload literal text itself verified EXACT including trailing 1A *)
    (* PRELOAD-HYBRID 2026-10-12 (preload site only): assign via MagicFF *)
    (* (String[255] absolute Magic, frame plus 0) so TPC emits VALLEY *)
    (* maxlen FF with pilot-true dest lea -0xA0; VALLEY -0x112 db-pin *)
    (* REJECTED (targets pilot Pad+2, not Magic, plus FF-wide smash); *)
    (* dest convergence rides the relayout ticket (re-audit all db disps) *)
    (* GETMEM THREAD 2026-10-11r3: valley stores GetMem DX colon AX direct *)
    (* to caller minus 38 minus 36 with no local store (first div plus 18 *)
    (* 8B vs 89); Seek loads file ptr from caller plus 0E and long from *)
    (* caller plus 0C plus 0A (A lo B hi, zeros from H07D5); both need *)
    (* caller-relative stores unexpressible in Pascal, residual for asm or *)
    (* forwards round, coordinator owns (System far-call segs link-specific) *)
    (* COUNTS 2026-10-11: valley BlockReads 2 bytes result to caller N1 *)
    (* checks 2, 8 bytes result to caller N2 checks 8, per plane 4 bytes *)
    (* checks 4, pilot old zeroed N1 N2 and single reads were logic bugs *)
    (* H03A8 ARG 2026-10-11: valley pushes CallerBP as ignored word param *)
    (* (push BP+4), pilot old 0 fixed *)
    (* PALETTE 2026-10-11: valley zeroes 16 RGB triples via i times 3 *)
    (* (shl add shape) then INT10 1012 then per color BlockRead 4 dist 3 *)
    (* with 2 0 1 byte mapping, pilot old single BlockRead 4 was bug *)
    (* PALETTE-REWRITE 2026-10-12: zero loop full asm to caller minus 30 *)
    (* (BP-2 loop var db-pinned, 3x i-times-3 plus add-di plus movb SS); *)
    (* dist stores caller-threaded D0 D2 D1 order, Pad-deep loads kept *)
    (* data-correct; INT10 lea-dx-Pal untouched per ticket; Pal decl kept *)
    (* for frame 276, all other Pal refs removed *)
    (* PLANE LOOP 2026-10-11: valley per plane BlockReads header count *)
    (* from 8 byte header into caller heap, 32 bit count check, near call *)
    (* H03C3 with heap record addr plus CallerBP, mask OUTs with 1 shl *)
    (* plane minus 1 (shl cl shape), pilot old BlockRead 2 plus fixed *)
    (* mask 2 plus value Heap N1 were bugs; pilot passes At Heap (local *)
    (* record addr, H03C3 double derefs to same stream bytes) *)
    (* INT10 ES DX 2026-10-11: valley points ES DX at caller palette, *)
    (* pilot asm missed ES DX (garbage table), fixed to SS colon Pal *)
    (* FAIL SHAPE 2026-10-11: valley fails store outflag byte 0 through *)
    (* caller plus 6 ptr (8B 7E 04 36 C4 7D 06 26 C6 05 00) then jmp shared *)
    (* end, TPC Exit emits jmp end (H07D5 candidate proof) so if plus db *)
    (* plus Exit matches with no goto, 5 sites *)
    (* CALL SHAPES 2026-10-11: H03A8 H03C3 near E8 in valley read push CS *)
    (* plus E8 far shape here (callees link far), open per forwards plan *)
    (* trailing N1 assign N2 dropped, valley ends with second INT10 *)
    (* FULL TRACE 2026-10-11: sections are GetMem caller-store Seek 0 *)
    (* StrAssign preload BlockRead Magic-1 StrCompare, counts 2 and 8 to *)
    (* caller N1 N2, H03A8 CallerBP, Pal 16x3 zero INT10, per-color 4-read *)
    (* dist 2-0-1, GRC OUTs, planes 1-4 header-count 32b-check H03C3 mask *)
    (* OUTs, final INT10 shared end; first-div caller-store documented *)
    (* p142 LANDED 2026-10-14 (probe PUA3, probes/p142_hlp_nested/): these are
       REAL PASCAL now.  The child's GetMem stores its result into the PARENT's
       HeapP by name, so TPC emits the static link + the parent-relative stores
       (`mov di,[bp+4]; mov ss:[di-0x38],ax; mov ss:[di-0x36],dx`) = the target's
       own HLP 0x4aa..0x4b4, and the System fixup at 0x4a8. *)
    GetMem(HeapRec.P, TiteldHeapSize);
    (* p142: Seek(F, X) -> F by name through the link
       (`mov di,[bp+4]; les di,ss:[di+0x0e]; push es; push di`), X as the parent's
       Longint (`push ss:[di+0xc]; push ss:[di+0xa]`); CheckIO is the compiler's
       own ($I+).  Fixups 0x4cc (Seek 0x106c) + 0x4d1 (CheckIO 0x04a9). *)
    Seek(F, X);
    (* PRELOAD p139 LANDED 2026-10-14: this block is now REAL PASCAL, so TPC 6.0
       emits the 20 B string-constant pool immediately BEFORE this proc (target
       HLP 0x47e..0x492 = 13 64 81 73 69 2e 43 56 53 36 34 30 78 34 38 30 78
       31 36 1a).  p138 measured our HLP 20 B SHORT of the target's 0x920 with
       this exact pool missing; with it the segment reaches 0x920 and every base
       after HLP lands on the target's own paragraph again.
       Probe PU139/Core1 (one DOSBox-X run) measured the statement's codegen as
       19 B IDENTICAL in shape to the old pin and to the target's own 0x4d3 site:
         bf <pool ofs> 0e 57 | 8d be ee fe 16 57 | b8 ff 00 50 | 9a <copy>
       i.e. mov di,<pool ofs>; push cs; push di; lea di,[bp-0x112]; push ss;
       push di; mov ax,$FF; push ax; lcall System:0x0ADC -- with maxlen 0xFF
       because Magic is String[255] and disp -0x112 because the declared local
       list is the target's.  The pool's offset is COMPILER-assigned (probe: pool
       at seg+0, proc at seg+0x14, imm == pool ofs), so it is not pinned here.
       The MCMP block below keeps its mov di,$047E pin: with the pool emitted at
       0x47e that pin now names the real pool (it was pointing INTO our own proc
       while the pool was absent). *)
    Magic := 'd'#129'si.CVS640x480x16'#26;
    (* p142: the 3-ARGUMENT BlockRead form -- TPC emits the nil Result far
       pointer itself (`xor ax,ax; push ax; push ax`), which is the target's own
       31 C0 50 50 at 0x4fd (the same codegen appears in the target's H018F at
       HLP 0x217/0x23e, whose source IS `BlockRead(F, Hdr, $30)`).  Fixups 0x504
       (BlockRead 0x1004) + 0x509 (CheckIO). *)
    BlockRead(F, Magic[1], Ord(Magic[0]));
    (* p142: the compare is REAL PASCAL.  The fail block's `P := 0` writes the
       parent's `var P: Byte` through the link (target 0x51d/0x55b/0x59b) and
       `Exit` emits the target's `e9 67 02` to the shared epilogue at 0x792.
       Fixup 0x519 (StrCompare 0x0bc7). *)
    if Magic <> 'd'#129'si.CVS640x480x16'#26 then
    begin
      P := 0;
      Exit;
    end;
    (* p142: COUNT2 -- 4-arg BlockRead whose result is the PARENT's word N1
       (offset -0x32, addressed `mov di,[bp+4]; add di,0xffce; push ss; push di`),
       then the same fail shape.  Fixups 0x54a (BlockRead) + 0x54f (CheckIO). *)
    BlockRead(F, Scratch, 2, N1);
    if N1 <> 2 then
    begin
      P := 0;
      Exit;
    end;
    (* p142: COUNT8 -- into the child's own Counts array (-0x0e); same fail
       shape.  Fixups 0x587 (BlockRead) + 0x58c (CheckIO). *)
    BlockRead(F, Counts, 8, N1);
    if N1 <> 8 then
    begin
      P := 0;
      Exit;
    end;
    (* H03A8 ARG 2026-10-11: the target pushes the child's STATIC LINK as
       H03A8's ignored Word param -- target 0x5a6 `ff 76 04 e8 5f fc`.
       PORT P3.5: this is REAL PASCAL now.  The callee ignores the value
       entirely (its `C2 02` just pops it) and FPC resolves the nested scope
       itself, so the argument is 0 — the target's own "ignored". *)
    H03A8_PaletteB(0);
    (* ZERO-CALLER 2026-10-12: the target zeroes the caller's 16 RGB triples
       through the static link (`mov di,[bp+4]`, `add di,Plane*3`, then
       `mov ss:[di-0x30],0` / `-0x2E` / `-0x2F`).
       PORT P3.5: real Pascal — `Pal` is the PARENT's own array and reachable
       by name, and three stores per entry cover its 48 bytes exactly.  The
       store order is the target's own (0, 2, 1). *)
    for Plane := 0 to 15 do
    begin
      Pal[Plane][0] := 0;
      Pal[Plane][2] := 0;
      Pal[Plane][1] := 0;
    end;
    (* INT10-1 2026-10-12 VALLEY 160-187: `mov ax,$1012 / BX=0 / CX=$10 /
       ES:DX = the caller's palette` = INT 10h AH=10h AL=12h, set 16 DAC
       registers from that table.  PORT P3.5: HAL call on the same table.
       The entries are still zero here (the per-colour read below fills them
       and the tail calls this again with the file's colours). *)
    HalPaletteSetDacBlock(PByte(@Pal[0][0]), 16);
    (* P0-LOOP 2026-10-12 CUT6-part: the target's own manual loop Plane = 0..15
       (`31 C0 / mov [bp-2],ax / ... / cmp [bp-2],0F / jne top`).
       PORT P3.5: a Pascal `for` in the same order. *)
    for Plane := 0 to 15 do
    begin
      (* PER4-CALLER 2026-10-12: VALLEY file caller plus 0E, buf Buf4
         base -0x06 disp8, count 4, N-result caller -0x32 plus CUT2 *)
      BlockRead(F, Buf4, 4, N1);
      (* CUT2 2026-10-12: the per-colour read must return 4 bytes
         (`mov di,[bp+4]; cmp ss:[di-0x32],4; je @@P4Ok`) — that slot is the
         parent's own N1 — or the target stores out-flag 0 and leaves. *)
      if N1 <> 4 then
      begin
        P := 0;
        Exit;
      end;
      (* DIST-CALLER 2026-10-12 CUT4 CUT5: the target's stores read Buf4's
         bytes [bp-4], [bp-6], [bp-5] (`8A 56 FC / FA / FB`) into the caller's
         triple at +{0,2,1} — so the file's 4-byte entry is copied with a
         rotation: Pal[i][0] <- Buf4[2], Pal[i][2] <- Buf4[0],
         Pal[i][1] <- Buf4[1].  The census's palette note calls this the
         loader's R/B rotation; the port reproduces it instead of
         "correcting" it (see HalPaletteSetDacBlock). *)
      Pal[Plane][0] := Buf4[2];
      Pal[Plane][2] := Buf4[0];
      Pal[Plane][1] := Buf4[1];
    end;
    (* PORT P3.5: the second Graphics Controller prologue of the target (the
       same three 3CE/3CF registers H018F writes) -> HAL call. *)
    HalVideoGcInit;
    (* P1-LOOP 2026-10-12 CUT9-head: the target's own manual loop Plane = 1..4
       (`C7 46 FE 01 00 / ... / cmp [bp-2],4 / jne top`), i.e. the four
       planes.  PORT P3.5: a Pascal `for` in the same order. *)
    for Plane := 1 to 4 do
    begin
      (* PHDR-CALLER 2026-10-12 CUT9-push: VALLEY file caller plus 0E, buf
         heap caller minus 38 (the same GetMem value as H0798's own HeapP),
         count = Counts[Plane], N-result caller minus 32 (the parent's N1) *)
      BlockRead(F, HeapRec.P^, Counts[Plane], N1);
      (* CUT8 2026-10-12 VALLEY 272-28F: the plane read must return exactly
         Counts[Plane] bytes (`mov ax,ss:[di-0x32]` = the parent's N1,
         zero-extended and compared as a LONG against Counts[Plane]); the fail
         path stores out-flag 0 and leaves.  The target compares with `cwd`
         and two 16-bit halves (`3B D3 / 75 04 / 3B C1`), which for a 16-bit
         count is the same test as `<>`. *)
      if N1 <> Counts[Plane] then
      begin
        P := 0;
        Exit;
      end;
      (* BOUND-CALLER 2026-10-12 VALLEY 29D-2AB: the bound the RLE expansion
         stops at is stored into the CALLER's -0x34 slot, i.e. the N field of
         the heap record H03C3 gets by address.  This is the port's explicit
         version of that store (see the HeapRec note in H0798). *)
      HeapRec.N := Counts[Plane];
      (* CUT7 2026-10-12 maskOUT: `out 3C4,2` (select the Map Mask) then
         `mov ax,[bp-2]; dec ax; mov ax,1; shl ax,cl; out 3C5,al` — the plane
         mask 1/2/4/8 for Plane 1..4.  PORT P3.5: one HAL call, so H03C3's
         window writes land in this plane. *)
      HalSeqMapMask(Byte(1 shl (Plane - 1)));
      (* PLANE-REC 2026-10-12: valley pushes the caller's heap record
         (BP+4 minus $38, GetMem caller-store proven) plus the child's static
         link; the record is {pointer, bound} and H03C3 double-derefs it
         (`les es:[di]` for the bytes, `cmp es:[di+4]` for the bound).
         PORT P3.5: the record is HeapRec and its address is passed; the second
         parameter is unused in H03C3's body (the target's own bound test reads
         the record's N), so it carries 0 here. *)
      H03C3_RleToVram(@HeapRec, 0);
    end;
    (* FINAL10-CALLER 2026-10-12: the target points ES:DX at the caller's
       palette again (same bytes as the first 1012 at proc plus 163) and sets
       the 16 DAC registers — now with the colours the per-colour loop read out
       of the file.  PORT P3.5: the same HAL call the first one uses. *)
    HalPaletteSetDacBlock(PByte(@Pal[0][0]), 16);
  end;
begin
  (* TRACED 36DF:0798 len 61, far CA 0C, frame $38, 12 bytes params *)
  (* 52 plus 4 is 56 which is $38 EXACT, order is ADDR *)
  (* PACKING 2026-10-11r4: valley has NO SavedBP word (push bp reg 55 *)
  (* directly before near E8 call, 55 E8 D2 FC); pilot old SavedBP word *)
  (* plus mov ax bp mov SavedBP ax (89 E8 89 46 CC, 5 bytes) plus push *)
  (* mem FF 76 CC (3) vs push reg 55 (1) cost +7, far 0E E8 vs near E8 *)
  (* cost +1, total +8 (69 vs 61 EXACT delta); Loc $31 (50) plus SavedBP *)
  (* 2 plus HeapP 4 was 56, new Loc $33 (52) plus HeapP 4 keeps $38 *)
  (* EXACT with no SavedBP slot; asm push bp plus call keeps push-bp *)
  (* shape, near E8 rides the forwards plan (far fallback delta 1 open); *)
  (* TPC6 asm call to Pascal proc accepted per ISR call OldTVec proof, *)
  (* no far near keywords used, frame verified arithmetic above *)
  (* LOC KEEP 2026-10-11: Loc byte array is kept without use (only string *)
  (* locals strip), pilot old Loc[0]:=0 cost 4 bytes not in valley; drop *)
  (* it, frame stays $38, len 73 minus 4 toward 61, SavedBP plus far call *)
  (* shape vs valley push-BP near call stays open (needs forwards) *)
  (* R4 2026-10-11 FRESH: Loc $33 rewrite kept len 69 (not 61), div +0x24 *)
  (* 55 vs 89 persists; plus 8 split is plus 7 BP material plus 1 far *)
  (* prefix: valley is 55 plus E8 D2 FC (push bp 1 plus near call 3, 4 *)
  (* total) while build is 89 E8 plus 89 46 CC plus FF 76 CC plus 0E plus *)
  (* E8 (mov ax bp 2 plus mov slot 3 plus push mem 3 plus push cs 1 plus *)
  (* call 3, 12 total); asm push bp did not emit single 55, TPC routes *)
  (* CallerBP via Loc top slot plus far prefix while callee links far; *)
  (* needs forwards to near (drops 0E) plus push-bp acceptance probe by *)
  (* coordinator; frame $38 kept as guard, OPEN *)
  (* out flag set to 1, GetMem $88B8, PUSH BP plus near call 0492, FreeMem *)
  (* sole caller 07D5 uses push CS plus E8 manual far call, pattern TRACED *)
  P := 1;
  GetMem(HeapRec.P, TiteldHeapSize);
  (* p142: the child is a REAL NESTED procedure now, so this is a
     Pascal call: TPC pushes the static link itself (`55 e8 d2 fc`). *)
  H0492_TiteldCore;
  FreeMem(HeapRec.P, TiteldHeapSize);
end;

{$F-}
procedure H07D5_TiteldLoad(Name, OutP: Pointer);
var
  S: String[255];
  F: File;
  St: Word;
begin
  (* TRACED 36DF:07D5 len 132, near C2 08, frame $182, two far ptr params *)
  (* 256 plus 128 plus 2 is 386 which is $182 EXACT *)
  (* StrCopy Assign Reset IOResult, manual far call 0798, Close IOResult *)
  (* called from 0871 only when mode is 2, TITELD path, see preds *)
  (* FULL TRACE 2026-10-11: sections are StrCopy Name Assign Reset *)
  (* IOResult or nonzero store 0 via OutP plus jmp end else far call *)
  (* 0798 with xor-ax xor-dx push-dx push-ax shape 2B open vs ax ax, *)
  (* Close IOResult to St, shared end; frame and far call shape kept *)
  (* OUTP-LES 2026-10-12: VALLEY C4 7E 04 06 57 5B vs CAND FF 76 06 *)
  (* FF 76 04 6B, OutP at BP+4 near (Name at BP+8, C2 08); db-pinned *)
  (* les (no les-mem mnemonic precedent, H00A1 SS-form only), pushes *)
  (* stay mnemonics, 0-0 ax-ax plus F lea kept per r15 no-touch, 0E *)
  (* plus symbolic call keeps push-CS E8 shape, saves 1B 133 to 132 *)
  S := PStr(Name)^;
  (* PORT P4.8: the same resolution as H018F (TITELD.CVS is the only caller) *)
  Assign(F, HalDataFile(S));
{$I-}
  Reset(F, 1);
  if IOResult <> 0 then
  begin
    PByte(OutP)^ := 0;
    Exit;
  end;
  (* LES-FORM REPLACEMENT 2026-10-12 (active call, Pascal retired): *)
  (* p138: real Pascal call.  A db-pinned `0E E8` would reproduce the target's
     4 bytes but is NOT a symbolic reference, and TPC then dead-strips H0798 +
     H0492 + H03A8 + H03C3 (measured: HLP 2336 -> 1264 B, image -1072 B).  The
     Pascal call emits push cs + near call (`0E E8`, probe PU138/NF) and keeps
     the call graph live. *)
  H0798_TiteldAlloc(F, 0, PByte(OutP)^);
  Close(F);
{$I+}
  St := IOResult;
end;

{$F-}
procedure H0859_KeyPause;
var
  B: Byte;
begin
  (* TRACED 36DF:0859 len 24, near C3, frame 0, no params *)
  (* AH 07 INT 21 twice, second read only when AL is 0, key wait pause *)
  (* PORT P3.2: `mov ah,7 / int $21` twice - the DOS console read that serves
     the BIOS keyboard buffer at 0040:001E.  HalBiosKeyRead is that call: it
     BLOCKS until a key, and an EXTENDED key hands out 0 first (so the target's
     `cmp al,0 / jne` reads a second byte and discards it - kept). *)
  B := HalBiosKeyRead;
  if B = 0 then B := HalBiosKeyRead;
end;

{$F+}
procedure H0871_FileOpenHelper(Name: String; Mode: Word);
var
  Orig, Probe: Word;
  Rest: array[0..$101] of Byte;
  Flag: Byte;
begin
  (* TRACED 36DF:0871 len 168, far CA 06, frame $208, ptr plus word params *)
  (* frame $208 is 520 decimal, LocName 256 plus Orig Probe plus Rest *)
  (* 258 plus Flag plus 1 result, Rest dead space never read in valley *)
  (* SLOT SHAPE 2026-10-11: valley orig mode word at BP-102 probe at *)
  (* BP-104 flag byte at BP-207, pilot old Rest 1 3 0 slots were wrong *)
  (* addrs (same sizes, wrong values), Orig Probe Flag vars land valley *)
  (* addrs with decl LocName Orig Probe Rest Flag, Rest $101 keeps 520 *)
  (* StrCopy name, VGA detect 0000 fail is AL 0 with jmp end (Exit emits *)
  (* jmp end per H07D5 proof, if-not-Exit kept, 1B opcode open), get *)
  (* mode 002D to Orig, set $12 0054, get mode to Probe, probe not $12 *)
  (* restores orig unless orig equals probe via plain vars (old PWord *)
  (* derefs cost extra bytes and wrong slots), then plain exit *)
  (* mode 1 to 018F, mode 2 to 07D5 with At Flag (old At Rest 0 fixed), *)
  (* flag nonzero to pause 0859, final restore reads Orig slot *)
  (* final restore plus shared end, RETURN GARBAGE KEPT: no result *)
  (* assign on any path, AL holds INT10 leftovers, caller tests AL *)
  (* FULL TRACE 2026-10-11: sections are StrCopy Name, VGA fail jmp end, *)
  (* GetMode Orig SetMode 12 GetMode Probe, Probe ne 12 restore-origcheck *)
  (* jmp end, Flag 0 Mode 1 to 018F Mode 2 to 07D5, Flag nonzero pause, *)
  (* restore Orig shared end; near E8 shapes open per forwards plan *)
  (* CALL SHAPES 2026-10-11: helper calls read push CS plus E8 far *)
  (* shape here (callees link far), valley near E8 open per forwards *)
  (* R3 RESULT 2026-10-11: valley frame $208 with NO result slot (LocName *)
  (* at BP-100 top, no epilogue AL load) vs build $20A with Boolean result *)
  (* at BP-1 plus mov minus 1 AL epilogue; valley H0871 reads as procedure *)
  (* (or resultless); flip breaks harness Ord call plus outside main *)
  (* caller, needs linkspec decision, coordinator owns, no edit *)
  (* R4 2026-10-11 FRESH: plus 2 IS the result slot, not a hidden Copy *)
  (* Concat temp (those add 256, not 2); evidence is frame parity plus *)
  (* epilogue: valley ends 89 EC 5D CA 06 00 direct while build ends 8A *)
  (* 46 FF 89 EC 5D CA 06 00 (mov al BP-1 kept, 3 bytes); 520 even with *)
  (* no result vs 522 even with 1 result plus 1 pad; len 168 vs 179 is *)
  (* plus 7 far prefixes (0E per helper call) plus 3 epilogue minus 2 *)
  (* cmpw shape plus disps; flip to procedure drops frame and epilogue *)
  (* but breaks G5M Ord harness and outside caller, coordinator owns *)
  if not H0000_VgaDetect then
    Exit;
  H002D_GetMode(@Orig);
  H0054_SetMode($12);
  H002D_GetMode(@Probe);
  if Probe <> $12 then
  begin
    if Probe <> Orig then
      H0054_SetMode(Orig);
    Exit;
  end;
  Flag := 0;
  (* R15B1 Case2 HIT: case-on-Word emits AX-load-once + 3D chain;
     if-else re-reads mem (83 7E). *)
  case Mode of
    1: H018F_LoadImage640(@Name, @Flag);
    2: H07D5_TiteldLoad(@Name, @Flag);
  end;
  if Flag <> 0 then
    H0859_KeyPause;
  H0054_SetMode(Orig);
end;
end.
