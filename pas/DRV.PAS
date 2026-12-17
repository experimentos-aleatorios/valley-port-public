unit DRV;
{$S+,X+,I+}
{ DRV: driver seg 3771 (G4 S13+D17 + G5 Drv17 + ISRs + X8, E-matched VERBATIM).
  Vars: skeleton 40 + V_AF40/V_AF42 (text attr fg/bg, G4 owner; manifest row79
  corrected: AF40/42 are NOT G5 Snd - census w3_text says AF40=fg AF42=bg).
  Rewires: V_AA06->DspPage, V_AF38->KbdFlag, DrvState->V_AD28, S06FF->D06FF,
  S026D->D026D (1FBB). G5 S-mirrors + H-helpers + harness DELETED.
  No uses (System only); uses U1 verified legal (U1 has no uses, DRV-after-U1
  backward ref per link_tree s2c) but unneeded: zero game-var refs in bodies.
  No far/near keywords (playbook s5); F-regions in impl only; ISRs assembler.
  Init: Drv206E_Init (206E empty) + init call (Q-INIT section-calls-proc). }
interface
uses Dos, hal_sdl;  (* PORT P3.4: the A000 window + the sequencer Map Mask +
                      the display page live in the HAL; no such uses in the target. *)

const
  LatchLen = $100;
  DSImgBase = $3AA0;
  Alloc7D00 = $7D00;

{ p81: DRV's own DGROUP block [0x1A8,0xA5A) - it may not name a
  later-loaded unit (p80 item 2), so these are DRV's constants. }
  HeapFont: array[0..255,0..7] of Byte = (
    ($00,$00,$00,$00,$00,$00,$00,$00),
    ($7E,$81,$A5,$81,$BD,$99,$81,$7E),
    ($7E,$FF,$DB,$FF,$C3,$E7,$FF,$7E),
    ($6C,$FE,$FE,$FE,$7C,$38,$10,$00),
    ($10,$38,$7C,$FE,$7C,$38,$10,$00),
    ($38,$7C,$38,$FE,$FE,$7C,$38,$7C),
    ($10,$10,$38,$7C,$FE,$7C,$38,$7C),
    ($00,$00,$18,$3C,$3C,$18,$00,$00),
    ($FF,$FF,$E7,$C3,$C3,$E7,$FF,$FF),
    ($00,$3C,$66,$42,$42,$66,$3C,$00),
    ($FF,$C3,$99,$BD,$BD,$99,$C3,$FF),
    ($0F,$07,$0F,$7D,$CC,$CC,$CC,$78),
    ($3C,$66,$66,$66,$3C,$18,$7E,$18),
    ($3F,$33,$3F,$30,$30,$70,$F0,$E0),
    ($7F,$63,$7F,$63,$63,$67,$E6,$C0),
    ($99,$5A,$3C,$E7,$E7,$3C,$5A,$99),
    ($80,$E0,$F8,$FE,$F8,$E0,$80,$00),
    ($02,$0E,$3E,$FE,$3E,$0E,$02,$00),
    ($18,$3C,$7E,$18,$18,$7E,$3C,$18),
    ($66,$66,$66,$66,$66,$00,$66,$00),
    ($7F,$DB,$DB,$7B,$1B,$1B,$1B,$00),
    ($3E,$63,$38,$6C,$6C,$38,$CC,$78),
    ($00,$00,$00,$00,$7E,$7E,$7E,$00),
    ($18,$3C,$7E,$18,$7E,$3C,$18,$FF),
    ($18,$3C,$7E,$18,$18,$18,$18,$00),
    ($18,$18,$18,$18,$7E,$3C,$18,$00),
    ($00,$18,$0C,$FE,$0C,$18,$00,$00),
    ($00,$30,$60,$FE,$60,$30,$00,$00),
    ($00,$00,$C0,$C0,$C0,$FE,$00,$00),
    ($00,$24,$66,$FF,$66,$24,$00,$00),
    ($00,$18,$3C,$7E,$FF,$FF,$00,$00),
    ($00,$FF,$FF,$7E,$3C,$18,$00,$00),
    ($00,$00,$00,$00,$00,$00,$00,$00),
    ($30,$78,$78,$30,$30,$00,$30,$00),
    ($6C,$6C,$6C,$00,$00,$00,$00,$00),
    ($6C,$6C,$FE,$6C,$FE,$6C,$6C,$00),
    ($30,$7C,$C0,$78,$0C,$F8,$30,$00),
    ($00,$C6,$CC,$18,$30,$66,$C6,$00),
    ($38,$6C,$38,$76,$DC,$CC,$76,$00),
    ($60,$60,$C0,$00,$00,$00,$00,$00),
    ($18,$30,$60,$60,$60,$30,$18,$00),
    ($60,$30,$18,$18,$18,$30,$60,$00),
    ($00,$66,$3C,$FF,$3C,$66,$00,$00),
    ($00,$30,$30,$FC,$30,$30,$00,$00),
    ($00,$00,$00,$00,$00,$30,$30,$60),
    ($00,$00,$00,$FC,$00,$00,$00,$00),
    ($00,$00,$00,$00,$00,$30,$30,$00),
    ($06,$0C,$18,$30,$60,$C0,$80,$00),
    ($7C,$C6,$CE,$DE,$F6,$E6,$7C,$00),
    ($30,$70,$30,$30,$30,$30,$FC,$00),
    ($78,$CC,$0C,$38,$60,$CC,$FC,$00),
    ($78,$CC,$0C,$38,$0C,$CC,$78,$00),
    ($1C,$3C,$6C,$CC,$FE,$0C,$1E,$00),
    ($FC,$C0,$F8,$0C,$0C,$CC,$78,$00),
    ($38,$60,$C0,$F8,$CC,$CC,$78,$00),
    ($FC,$CC,$0C,$18,$30,$30,$30,$00),
    ($78,$CC,$CC,$78,$CC,$CC,$78,$00),
    ($78,$CC,$CC,$7C,$0C,$18,$70,$00),
    ($00,$30,$30,$00,$00,$30,$30,$00),
    ($00,$30,$30,$00,$00,$30,$30,$60),
    ($18,$30,$60,$C0,$60,$30,$18,$00),
    ($00,$00,$FC,$00,$00,$FC,$00,$00),
    ($60,$30,$18,$0C,$18,$30,$60,$00),
    ($78,$CC,$0C,$18,$30,$00,$30,$00),
    ($7C,$C6,$DE,$DE,$DE,$C0,$78,$00),
    ($30,$78,$CC,$CC,$FC,$CC,$CC,$00),
    ($FC,$66,$66,$7C,$66,$66,$FC,$00),
    ($3C,$66,$C0,$C0,$C0,$66,$3C,$00),
    ($F8,$6C,$66,$66,$66,$6C,$F8,$00),
    ($FE,$62,$68,$78,$68,$62,$FE,$00),
    ($FE,$62,$68,$78,$68,$60,$F0,$00),
    ($3C,$66,$C0,$C0,$CE,$66,$3E,$00),
    ($CC,$CC,$CC,$FC,$CC,$CC,$CC,$00),
    ($78,$30,$30,$30,$30,$30,$78,$00),
    ($1E,$0C,$0C,$0C,$CC,$CC,$78,$00),
    ($E6,$66,$6C,$78,$6C,$66,$E6,$00),
    ($F0,$60,$60,$60,$62,$66,$FE,$00),
    ($C6,$EE,$FE,$FE,$D6,$C6,$C6,$00),
    ($C6,$E6,$F6,$DE,$CE,$C6,$C6,$00),
    ($38,$6C,$C6,$C6,$C6,$6C,$38,$00),
    ($FC,$66,$66,$7C,$60,$60,$F0,$00),
    ($78,$CC,$CC,$CC,$DC,$78,$1C,$00),
    ($FC,$66,$66,$7C,$6C,$66,$E6,$00),
    ($78,$CC,$E0,$70,$1C,$CC,$78,$00),
    ($FC,$B4,$30,$30,$30,$30,$78,$00),
    ($CC,$CC,$CC,$CC,$CC,$CC,$FC,$00),
    ($CC,$CC,$CC,$CC,$CC,$78,$30,$00),
    ($C6,$C6,$C6,$D6,$FE,$EE,$C6,$00),
    ($C6,$C6,$6C,$38,$38,$6C,$C6,$00),
    ($CC,$CC,$CC,$78,$30,$30,$78,$00),
    ($FE,$C6,$8C,$18,$32,$66,$FE,$00),
    ($78,$60,$60,$60,$60,$60,$78,$00),
    ($C0,$60,$30,$18,$0C,$06,$02,$00),
    ($78,$18,$18,$18,$18,$18,$78,$00),
    ($10,$38,$6C,$C6,$00,$00,$00,$00),
    ($00,$00,$00,$00,$00,$00,$00,$FF),
    ($30,$30,$18,$00,$00,$00,$00,$00),
    ($00,$00,$78,$0C,$7C,$CC,$76,$00),
    ($E0,$60,$60,$7C,$66,$66,$DC,$00),
    ($00,$00,$78,$CC,$C0,$CC,$78,$00),
    ($1C,$0C,$0C,$7C,$CC,$CC,$76,$00),
    ($00,$00,$78,$CC,$FC,$C0,$78,$00),
    ($38,$6C,$60,$F0,$60,$60,$F0,$00),
    ($00,$00,$76,$CC,$CC,$7C,$0C,$F8),
    ($E0,$60,$6C,$76,$66,$66,$E6,$00),
    ($30,$00,$70,$30,$30,$30,$78,$00),
    ($0C,$00,$0C,$0C,$0C,$CC,$CC,$78),
    ($E0,$60,$66,$6C,$78,$6C,$E6,$00),
    ($70,$30,$30,$30,$30,$30,$78,$00),
    ($00,$00,$CC,$FE,$FE,$D6,$C6,$00),
    ($00,$00,$F8,$CC,$CC,$CC,$CC,$00),
    ($00,$00,$78,$CC,$CC,$CC,$78,$00),
    ($00,$00,$DC,$66,$66,$7C,$60,$F0),
    ($00,$00,$76,$CC,$CC,$7C,$0C,$1E),
    ($00,$00,$DC,$76,$66,$60,$F0,$00),
    ($00,$00,$7C,$C0,$78,$0C,$F8,$00),
    ($10,$30,$7C,$30,$30,$34,$18,$00),
    ($00,$00,$CC,$CC,$CC,$CC,$76,$00),
    ($00,$00,$CC,$CC,$CC,$78,$30,$00),
    ($00,$00,$C6,$D6,$FE,$FE,$6C,$00),
    ($00,$00,$C6,$6C,$38,$6C,$C6,$00),
    ($00,$00,$CC,$CC,$CC,$7C,$0C,$F8),
    ($00,$00,$FC,$98,$30,$64,$FC,$00),
    ($1C,$30,$30,$E0,$30,$30,$1C,$00),
    ($18,$18,$18,$00,$18,$18,$18,$00),
    ($E0,$30,$30,$1C,$30,$30,$E0,$00),
    ($76,$DC,$00,$00,$00,$00,$00,$00),
    ($00,$10,$38,$6C,$C6,$C6,$FE,$00),
    ($78,$CC,$C0,$CC,$78,$18,$0C,$78),
    ($00,$CC,$00,$CC,$CC,$CC,$7E,$00),
    ($1C,$00,$78,$CC,$FC,$C0,$78,$00),
    ($7E,$C3,$3C,$06,$3E,$66,$3F,$00),
    ($CC,$00,$78,$0C,$7C,$CC,$7E,$00),
    ($E0,$00,$78,$0C,$7C,$CC,$7E,$00),
    ($30,$30,$78,$0C,$7C,$CC,$7E,$00),
    ($00,$00,$78,$C0,$C0,$78,$0C,$38),
    ($7E,$C3,$3C,$66,$7E,$60,$3C,$00),
    ($CC,$00,$78,$CC,$FC,$C0,$78,$00),
    ($E0,$00,$78,$CC,$FC,$C0,$78,$00),
    ($CC,$00,$70,$30,$30,$30,$78,$00),
    ($7C,$C6,$38,$18,$18,$18,$3C,$00),
    ($E0,$00,$70,$30,$30,$30,$78,$00),
    ($C6,$38,$6C,$C6,$FE,$C6,$C6,$00),
    ($30,$30,$00,$78,$CC,$FC,$CC,$00),
    ($1C,$00,$FC,$60,$78,$60,$FC,$00),
    ($00,$00,$7F,$0C,$7F,$CC,$7F,$00),
    ($3E,$6C,$CC,$FE,$CC,$CC,$CE,$00),
    ($78,$CC,$00,$78,$CC,$CC,$78,$00),
    ($00,$CC,$00,$78,$CC,$CC,$78,$00),
    ($00,$E0,$00,$78,$CC,$CC,$78,$00),
    ($78,$CC,$00,$CC,$CC,$CC,$7E,$00),
    ($00,$E0,$00,$CC,$CC,$CC,$7E,$00),
    ($00,$CC,$00,$CC,$CC,$7C,$0C,$F8),
    ($C3,$18,$3C,$66,$66,$3C,$18,$00),
    ($CC,$00,$CC,$CC,$CC,$CC,$78,$00),
    ($18,$18,$7E,$C0,$C0,$7E,$18,$18),
    ($38,$6C,$64,$F0,$60,$E6,$FC,$00),
    ($CC,$CC,$78,$FC,$30,$FC,$30,$30),
    ($F8,$CC,$CC,$FA,$C6,$CF,$C6,$C7),
    ($0E,$1B,$18,$3C,$18,$18,$D8,$70),
    ($1C,$00,$78,$0C,$7C,$CC,$7E,$00),
    ($38,$00,$70,$30,$30,$30,$78,$00),
    ($00,$1C,$00,$78,$CC,$CC,$78,$00),
    ($00,$1C,$00,$CC,$CC,$CC,$7E,$00),
    ($00,$F8,$00,$F8,$CC,$CC,$CC,$00),
    ($FC,$00,$CC,$EC,$FC,$DC,$CC,$00),
    ($3C,$6C,$6C,$3E,$00,$7E,$00,$00),
    ($38,$6C,$6C,$38,$00,$7C,$00,$00),
    ($30,$00,$30,$60,$C0,$CC,$78,$00),
    ($00,$00,$00,$FC,$C0,$C0,$00,$00),
    ($00,$00,$00,$FC,$0C,$0C,$00,$00),
    ($C3,$C6,$CC,$DE,$33,$66,$CC,$0F),
    ($C3,$C6,$CC,$DB,$37,$6F,$CF,$03),
    ($18,$18,$00,$18,$18,$18,$18,$00),
    ($00,$33,$66,$CC,$66,$33,$00,$00),
    ($00,$CC,$66,$33,$66,$CC,$00,$00),
    ($22,$88,$22,$88,$22,$88,$22,$88),
    ($55,$AA,$55,$AA,$55,$AA,$55,$AA),
    ($DB,$77,$DB,$EE,$DB,$77,$DB,$EE),
    ($18,$18,$18,$18,$18,$18,$18,$18),
    ($18,$18,$18,$18,$F8,$18,$18,$18),
    ($18,$18,$F8,$18,$F8,$18,$18,$18),
    ($36,$36,$36,$36,$F6,$36,$36,$36),
    ($00,$00,$00,$00,$FE,$36,$36,$36),
    ($00,$00,$F8,$18,$F8,$18,$18,$18),
    ($36,$36,$F6,$06,$F6,$36,$36,$36),
    ($36,$36,$36,$36,$36,$36,$36,$36),
    ($00,$00,$FE,$06,$F6,$36,$36,$36),
    ($36,$36,$F6,$06,$FE,$00,$00,$00),
    ($36,$36,$36,$36,$FE,$00,$00,$00),
    ($18,$18,$F8,$18,$F8,$00,$00,$00),
    ($00,$00,$00,$00,$F8,$18,$18,$18),
    ($18,$18,$18,$18,$1F,$00,$00,$00),
    ($18,$18,$18,$18,$FF,$00,$00,$00),
    ($00,$00,$00,$00,$FF,$18,$18,$18),
    ($18,$18,$18,$18,$1F,$18,$18,$18),
    ($00,$00,$00,$00,$FF,$00,$00,$00),
    ($18,$18,$18,$18,$FF,$18,$18,$18),
    ($18,$18,$1F,$18,$1F,$18,$18,$18),
    ($36,$36,$36,$36,$37,$36,$36,$36),
    ($36,$36,$37,$30,$3F,$00,$00,$00),
    ($00,$00,$3F,$30,$37,$36,$36,$36),
    ($36,$36,$F7,$00,$FF,$00,$00,$00),
    ($00,$00,$FF,$00,$F7,$36,$36,$36),
    ($36,$36,$37,$30,$37,$36,$36,$36),
    ($00,$00,$FF,$00,$FF,$00,$00,$00),
    ($36,$36,$F7,$00,$F7,$36,$36,$36),
    ($18,$18,$FF,$00,$FF,$00,$00,$00),
    ($36,$36,$36,$36,$FF,$00,$00,$00),
    ($00,$00,$FF,$00,$FF,$18,$18,$18),
    ($00,$00,$00,$00,$FF,$36,$36,$36),
    ($36,$36,$36,$36,$3F,$00,$00,$00),
    ($18,$18,$1F,$18,$1F,$00,$00,$00),
    ($00,$00,$1F,$18,$1F,$18,$18,$18),
    ($00,$00,$00,$00,$3F,$36,$36,$36),
    ($36,$36,$36,$36,$FF,$36,$36,$36),
    ($18,$18,$FF,$18,$FF,$18,$18,$18),
    ($18,$18,$18,$18,$F8,$00,$00,$00),
    ($00,$00,$00,$00,$1F,$18,$18,$18),
    ($FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF),
    ($00,$00,$00,$00,$FF,$FF,$FF,$FF),
    ($F0,$F0,$F0,$F0,$F0,$F0,$F0,$F0),
    ($0F,$0F,$0F,$0F,$0F,$0F,$0F,$0F),
    ($FF,$FF,$FF,$FF,$00,$00,$00,$00),
    ($00,$00,$76,$DC,$C8,$DC,$76,$00),
    ($00,$78,$CC,$F8,$CC,$F8,$C0,$C0),
    ($00,$FC,$CC,$C0,$C0,$C0,$C0,$00),
    ($00,$FE,$6C,$6C,$6C,$6C,$6C,$00),
    ($FC,$CC,$60,$30,$60,$CC,$FC,$00),
    ($00,$00,$7E,$D8,$D8,$D8,$70,$00),
    ($00,$66,$66,$66,$66,$7C,$60,$C0),
    ($00,$76,$DC,$18,$18,$18,$18,$00),
    ($FC,$30,$78,$CC,$CC,$78,$30,$FC),
    ($38,$6C,$C6,$FE,$C6,$6C,$38,$00),
    ($38,$6C,$C6,$C6,$6C,$6C,$EE,$00),
    ($1C,$30,$18,$7C,$CC,$CC,$78,$00),
    ($00,$00,$7E,$DB,$DB,$7E,$00,$00),
    ($06,$0C,$7E,$DB,$DB,$7E,$60,$C0),
    ($38,$60,$C0,$F8,$C0,$60,$38,$00),
    ($78,$CC,$CC,$CC,$CC,$CC,$CC,$00),
    ($00,$FC,$00,$FC,$00,$FC,$00,$00),
    ($30,$30,$FC,$30,$30,$00,$FC,$00),
    ($60,$30,$18,$30,$60,$00,$FC,$00),
    ($18,$30,$60,$30,$18,$00,$FC,$00),
    ($0E,$1B,$1B,$18,$18,$18,$18,$18),
    ($18,$18,$18,$18,$18,$D8,$D8,$70),
    ($30,$30,$00,$FC,$00,$30,$30,$00),
    ($00,$76,$DC,$00,$76,$DC,$00,$00),
    ($38,$6C,$6C,$38,$00,$00,$00,$00),
    ($00,$00,$00,$18,$18,$00,$00,$00),
    ($00,$00,$00,$00,$18,$00,$00,$00),
    ($0F,$0C,$0C,$0C,$EC,$6C,$3C,$1C),
    ($78,$6C,$6C,$6C,$6C,$00,$00,$00),
    ($70,$18,$30,$60,$78,$00,$00,$00),
    ($00,$00,$3C,$3C,$3C,$3C,$00,$00),
    ($00,$00,$00,$00,$00,$00,$00,$00));
  KeyAscii: array[0..127] of Byte = (
    $00,$1B,$31,$32,$33,$34,$35,$36,$37,$38,$39,$30,$E1,$60,$00,$00,
    $51,$57,$45,$52,$54,$5A,$55,$49,$4F,$50,$9A,$2B,$0D,$00,$41,$53,
    $44,$46,$47,$48,$4A,$4B,$4C,$99,$8E,$23,$00,$3C,$59,$58,$43,$56,
    $42,$4E,$4D,$2C,$2E,$2D,$00,$00,$00,$20,$00,$01,$01,$01,$01,$01,
    $01,$01,$01,$01,$01,$00,$00,$01,$01,$01,$2D,$01,$01,$01,$2B,$01,
    $01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,
    $01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,
    $01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01,$01);
  { p108 (A8): p105/p107 MEASURED that the target's 512 B BSS `FreqTab` does
    not exist — the two sound-routine reads are `mov ax,[di+0xA28]`, and
    DS:0xA28..0xA5A is exactly these two constants (KeyPad $0000 +
    NoteFreq[0..23]).  MERGED into one constant at the same address: the
    50 bytes at 0xA28..0xA5A are unchanged, so the p76 DGROUP gate stays green,
    and the two asm sites `Word Ptr FreqTab[di]` now bind to this constant. }
  FreqTab: array[0..24] of Word = (
    $0000,$11D0,$10D0,$FDF,$EFA,$E23,$D58,$C98,$BE3,
    $B39,$A97,$9FF,$96F,$8E8,$868,$7EF,$77D,
    $711,$6B3,$64C,$5F1,$59C,$54B,$50C,$4B7);

type
  TPtrWords = record O, S: Word; end;   { p81: moved from U1 }
  { p108 (A8): the target's 100-entry x 8 B record array at DS:0xAA08..0xAD28
    (base 0xAA08, 1-based index folded into the displacement: field +0 -> disp
    0xAA00).  Fields are A,B,C,D (target stores A@0xAA00, B@0xAA02, C@0xAA04,
    D@0xAA06; p107 §2, param map proven from our own link head). }
  TClipRec = record A, B, C, D: Word; end;
  TBytes = array[0..65520] of Byte;
  PBytes = ^TBytes;
  TRow28 = array[0..$27] of Byte;
  TPlane200 = array[0..199] of TRow28;
  PPlane200 = ^TPlane200;              { p115: the drain's copy helpers read
                                         the hidden page as $A000:0000/2000 }
  TOuter4 = array[0..3] of TPlane200;
  POuter4 = ^TOuter4;
  TGlyphs = array[0..255, 0..7] of Byte;  { p117 (A8): the per-char painter's
                                           font read (target DRV+0xC2D) is a
                                           2-D glyph table indexed [Ch, I] -
                                           a flat read is refuted (p116 D2/D6) }
  PGlyphs = ^TGlyphs;
  TWords = array[0..32760] of Word;
  PWords = ^TWords;
  PPointer = ^Pointer;
  PStr = ^String;

var
  { ---- p111 (2026-10-14, A8): the DRV var section is now in the TARGET's OWN
    measured address order, front (p105/p106/p107/p108) AND tail (p110/p111;
    every operand pair re-mapped site-by-site with map_p110.py: 153 mapped
    refs, 0 unmapped):
      TmpAA00 0xAA00 | ScreenPtr 0xAA02/0xAA04 (p113) | DspPage 0xAA06 |
      ClipStack 0xAA08..0xAD28 (800 B) | V_AD28 0xAD28 |
      V_AD2A/2C/2E 0xAD2A/2C/2E | HeapSlot 0xAD30 | HiscoreOfs/Seg 0xAD34/36 |
      KeyHeld 0xAD38 | KeyMap 0xADB8 | KeyLatch 0xAE38 | KbdFlag 0xAF38 |
      TickCnt 0xAF3A | W_FontA/B 0xAF3C/0xAF3E | V_AF40/42 0xAF40/42 |
      F11Dest 0xAF44 (the target's unused 4-B slot, zero refs) |
      V_AF48Tbl 0xAF48 (8 B) | OldKbdVec 0xAF50 | OldTVec 0xAF54 |
      SndBuf 0xAF58 | SndRep 0xAF5C SndA 0xAF5E SndB 0xAF60 SndOn2 0xAF62
      SndIdx 0xAF64 SndLim 0xAF66 SndSlope 0xAF68 SndDur 0xAF6A SndDl 0xAF6C
      SndDiv 0xAF6E SndGate 0xAF70 SndLen 0xAF72 SndFreq 0xAF74 |
      SavVec 0xAF76 | SavMode 0xAF7A | 1 B pad -> block end 0xAF7C (the
      Printer unit's Lst).  0xAA00..0xAF7C = 1,404 B == the target's block
      (p113 moved the front 6 B here from U1; p105/p108's 1,398 B /
      0xAA06 start is corrected).
    REMOVED: `ExitVec` (4 B) - its home is the RTL/System slot `ExitProc` =
    DS:0x0A86 (probe PA111.PAS: ExitProc = RTL+0x2C, FileMode = RTL+0x40,
    the target's RTL block starting at 0xA5A), and the three old uses now
    name `ExitProc`; `Seed1` (2 B) - no target counterpart, and the ISR's
    two "PIT byte" loads are db-pinned literals already equal to the
    target's (our DRV img 0x19ec `a0 5e af e6 42 a0 5f af e6 42` ==
    target img 0x1dfd). ---- }
  { ---- p113 (2026-10-14, A8): the DRV block's FRONT.  p105/p106/p108 read
    `DspPage 0xAA06` as DRV's FIRST var and derived the block as
    0xAA06..0xAF7C = 1,398 B; the target's own DRV code REFUTES that: DRV
    references DS:0xAA02 in three statements (install proc `mov di,0xAA02` =
    X022F_HeapAlloc(@0xAA02) at DRV+0x2048; the shutdown proc's two
    `push ss/ofs` pairs at DRV+0x1fda/0x1fe9 = D06FF_PlaneFill(0xAA02,0) and
    D026D_VgaInit(0xAA02)), and DRV cannot reference another unit's data
    (its only `uses` is Dos, p80/p81).  So the 6 B [0xAA00,0xAA06) are DRV's
    own front: TmpAA00 (Byte @0xAA00, `mov ds:0xaa00,al` x6 from main),
    pad 0xAA01, ScreenPtr (far pointer @0xAA02/0xAA04, ~90 main push pairs
    + 3 DRV sites).  The block is therefore 0xAA00..0xAF7C = 1,404 B.  These
    three declarations were moved here from U1.PAS (U1 already `uses DRV`);
    their DGROUP addresses are IDENTICAL either way, because they were U1's
    last vars immediately before DRV's block. ---- }
  TmpAA00: Byte absolute HalDgroup[$AA00];                                  { 0xAA00 idx46 }
  ScreenWS: TPtrWords absolute HalDgroup[$AA02];  { PORT P6.5: the TARGET's own
     4-B far pointer (idx47), IN THE IMAGE.  The game's own routines receive the
     PAIR -- `S0000_BlitW(DstSeg, DstOfs, ...)` driven with ScreenWS.S/ScreenWS.O,
     `D06FF_PlaneFill(Dst: TPtrWords)`, the `push [AA04]/[AA02]` sites -- and the
     trace compares it.  Drv200E_Init's `X022F_HeapAlloc(@ScreenWS)` allocates it
     from the HAL's registered block arena, so `HalFarPtr` resolves it exactly as
     the CPU resolved the DOS one. }
  ScreenPtr: Pointer;                             { the HOST pointer DERIVED from
     ScreenWS (`ScreenPtrLoad`, p6.5), for the ~40 port call sites whose callee
     parameter is a host pointer (D026D_VgaInit / D07B3_RowFill /
     D08CD_GlyphBlit / D09E4_FileDump).  P4.3 had it the other way round -- a host
     pointer with a word-pair VIEW -- which left the pair the game passes
     unresolvable and every offset un-comparable. }
  DspPage: Word absolute HalDgroup[$AA06];                                  { 0xAA06 }
  ClipStack: array[1..100] of TClipRec absolute HalDgroup[$AA08];           { 0xAA08..0xAD28, 800 B }
  V_AD28: Integer absolute HalDgroup[$AD28];                                { 0xAD28 idx53 driver state;
     p115: SIGNED - the target's own tests are `jg` (the drain's 1..V_AD28
     loop entry) and `jl` (`cmp ds:0xad28,$64` in Bounds), both of which a
     Word declaration emits as `ja`/`jbe` (p114 measured). }
  V_AD2A: Word absolute HalDgroup[$AD2A];                   { 0xAD2A..0xAD2E }
  V_AD2C: Word absolute HalDgroup[$AD2C];  { 0xAD2C }
  V_AD2E: Word absolute HalDgroup[$AD2E];  { 0xAD2E }
  (* PORT P6.5: `V_ADPtr: Pointer absolute V_AD2A` DELETED -- an 8-byte host
     Pointer over the 4-byte pair, i.e. 6 bytes into V_AD2E/HeapSlot's slot (the
     same landmine class as P3.1's `DstP`).  Its only user was D0988_BumpAlloc,
     which resolves the pair with HalFarPtr already; the declaration had zero
     remaining references. *)
  HeapRec: TPtrWords absolute HalDgroup[$AD30];                             { 0xAD30 idx55; PORT P6.5: the
     target's own 4-B far pair for the 0x800-B font heap (L0B6B_FontAlloc
     allocates it, L0BA2 copies it into W_FontA/B).  P4.3 kept the allocator's
     value in an 8-B HOST Pointer (`HeapSlot`), which no 4 bytes of the image
     could hold; the pair is the target's own now and `HalPairAlloc` writes it,
     so the reader resolves the heap through `HalFarPtr` exactly as the CPU
     resolved the DOS one. }
  HiscorePair: TPtrWords absolute HalDgroup[$AD34];                         { 0xAD34/36 (p81: moved from U1);
     PORT P6.5: the target's own 4-B far pair of the hi-score table
     (`X132C_Alloc(@HiscoreOfs)` = `GetMem($0133)`).  `HiscorePtr` below is the
     HOST view derived from it for the six VALLEY call sites, exactly the
     ScreenWS/ScreenPtr pattern. }
  HiscorePtr: Pointer;                            { the host pointer DERIVED from
     HiscorePair, set where the pair is allocated (Drv18AB_StructInit) }
  KeyHeld: array[0..$7F] of Byte absolute HalDgroup[$AD38];                 { 0xAD38 idx60 }
  KeyMap: array[0..$7F] of Byte absolute HalDgroup[$ADB8];                  { 0xADB8 }
  KeyLatch: array[0..$FF] of Byte absolute HalDgroup[$AE38];                { 0xAE38 }
  KbdFlag: Word absolute HalDgroup[$AF38];                                  { 0xAF38 }
  TickCnt: Word absolute HalDgroup[$AF3A];                                  { 0xAF3A }
  { PORT P6.5: the FONT HEAP's far pair in the target's own form
    (`DS:AF3C := off / DS:AF3E := seg`, written by L0BA2_FontPtrSave), so the
    image holds what the target held.  The prose sits on its own lines because
    pin_dgroup.py splits a multi-name declaration into one pinned line per
    name, and a comment opened on the first line would swallow the others. }
  W_FontA: Word absolute HalDgroup[$AF3C];  { 0xAF3C }
  W_FontB: Word absolute HalDgroup[$AF3E];  { 0xAF3E }
  FontPtr: Pointer;                               { PORT P4.3/P6.5: the HOST view
     DERIVED from W_FontA/W_FontB by L0BA2 (the one reader is
     `PGlyphs(FontPtr)`); an 8-B FPC Pointer cannot sit on the target's 4-B pair
     -- it would overrun the PINNED V_AF40/V_AF42. }
  V_AF40: Word absolute HalDgroup[$AF40];                           { 0xAF40/42 text attr fg/bg (0BBD) }
  V_AF42: Word absolute HalDgroup[$AF42];  { 0xAF42 }
  F11Dest: array[0..1] of Word absolute HalDgroup[$AF44];                   { 0xAF44 zero refs in target;
     PORT P6.5: the target's own 4-B slot, pinned and COMPARED (MEASURED: static
     $00000000 over 4,000 oracle ticks in three references) }
  V_AF48Tbl: array[0..3] of Word absolute HalDgroup[$AF48];                 { 0xAF48 idx81 G4 mask table }
  OldKbdVec: array[0..1] of Word absolute HalDgroup[$AF50];                 { 0xAF50 saved INT 9 vector;
     PORT P6.5: the target's own 4-B slot, PINNED (the image layout is the
     target's) and MASKED -- its value is the BIOS's OWN vector (measured
     `87 E9 00 F0` = F000:E987), an address space a native port does not have;
     hal_sdl owns the port's hook chain instead. }
  OldTVec: array[0..1] of Word absolute HalDgroup[$AF54];                   { 0xAF54 saved INT 1C vector;
     same class (the oracle's own `DB 1F 23 08` = 0823:1FDB, masked with the
     same reason) }
  SndBufW: TPtrWords absolute HalDgroup[$AF58];                             { 0xAF58; PORT P6.5: the second
     sound engine's `les di,SndBuf` far pair (ofs, seg) IN THE IMAGE -- P3.2 had
     it as an overlay of an 8-B host `SndBuf`.  SndBufByte/SndBufW.O unchanged.
     MEASURED: static $00000000 on BOTH sides (the oracle never allocates that
     buffer and nothing in the port writes it), so it stays COMPARED. }
  SndRep: Word absolute HalDgroup[$AF5C];                                   { 0xAF5C }
  SndA: Word absolute HalDgroup[$AF5E];                                     { 0xAF5E }
  SndB: Word absolute HalDgroup[$AF60];                                     { 0xAF60 }
  SndOn2: Word absolute HalDgroup[$AF62];                                   { 0xAF62 }
  SndIdx: Word absolute HalDgroup[$AF64];                                   { 0xAF64 }
  SndLim: Word absolute HalDgroup[$AF66];                                   { 0xAF66 }
  SndSlope: Word absolute HalDgroup[$AF68];                                 { 0xAF68 }
  SndDur: Word absolute HalDgroup[$AF6A];                                   { 0xAF6A }
  SndDl: Word absolute HalDgroup[$AF6C];                                    { 0xAF6C }
  SndDiv: Word absolute HalDgroup[$AF6E];                                   { 0xAF6E }
  SndGate: Word absolute HalDgroup[$AF70];                                  { 0xAF70 }
  SndLen: Word absolute HalDgroup[$AF72];                                   { 0xAF72 }
  SndFreq: Word absolute HalDgroup[$AF74];                                  { 0xAF74 }
  SavVec: array[0..1] of Word absolute HalDgroup[$AF76];                    { 0xAF76; PORT P6.5: the target's
     own 4-B ExitProc save slot, PINNED and COMPARED (MEASURED: static
     $00000000 on the oracle side).  The PORT's own ExitProc chain keeps its
     value in `ExitProcSave` below -- FPC's ExitProc is a host procedure
     pointer, not the target's 4-B far word. }
  ExitProcSave: Pointer;                          { the port's own ExitProc slot
     (written by Drv200E_Init, read by Drv1FBB_Shutdown) }

  SavMode: Byte absolute HalDgroup[$AF7A];                                  { 0xAF7A }

(* p119: S0250_SetPage / S0000_BlitW / S013A_BlitB interface declarations
   DELETED (p116 trap: an interface `{$F-}` does not make a proc near) -
   impl-only + `{$F-}` is what yields the target's NEAR form.  All three are
   called only from inside DRV (D0887_BlitW / D08AA_BlitB / S0C2D). *)
{$F+}
(* p127 (A8, 2026-10-14): the target's own DRV 0x0AA2 (203 B, frame 8, ca 08 00)
   is the const-plane 3-D pixel read S0AA2_Pixel(Src: Pointer; X: Integer;
   Y: Word): Word - probe PU126 measured 4 raw diffs = the StackCheck operand
   ONLY.  Plane index is a CONSTANT, so TP6 folds it into the displacement
   (+0 / +0x1F40 / +0x3E80 / +0x5DC0 = 200 rows x 40 B); X is SIGNED (the
   target hashes X with `cwd; idiv`) and Y is unsigned (`mul [bp+6]`).  The
   result is a WORD stored at bp-2 (`8b 46 f8 / 89 46 fe`) - a Byte function
   is REFUTED (p126: byte moves at bp-1); p126's old (A,B,C,D: Word): Byte
   signature is refuted too.  The two `Inc(Acc, n)` forms are the target's
   `ff 46 f8` / `83 46 f8 0n`, NOT `Acc := Acc + n` (that emits 8 B). *)
function S0AA2_Pixel(Src: Pointer; X: Integer; Y: Word): Word;
{$F+}
procedure S03F6_Bounds(A, B, C, D: Integer);   { p115: signed (target jl/jle) }
procedure S0609_Drain(A, B: Word);
procedure S137F_Init(P: Pointer);
{ PORT P3.1b: `procedure S1F11_ResFmt(Dst: Pointer; A,B,C: Word);` DELETED here
  and at its implementation - see the note there. }
{ Q-DRV-57 DELETE candidate: PToS pilot-invented, no census prologue, VALLEY 0ADC inline }
procedure PToS(Dst: Pointer; var S: String; MaxLen: Word);
procedure D026D_VgaInit(Src: Pointer);
procedure D06FF_PlaneFill(Dst: TPtrWords; Flags: Byte);
procedure D07B3_RowFill(Dst: Pointer; P0E, P0C, P0A: Word;
  P8: Integer; P6: Word);
procedure D0887_BlitW(DstSeg, DstOfs, Col, Row, SrcSeg, SrcOfs: Word);
procedure D08AA_BlitB(DstSeg, DstOfs, Col, Row, SrcSeg, SrcOfs: Word);
procedure D08CD_GlyphBlit(Dst: Pointer; XOff, W_A: Word; Src: Pointer);
{ PORT (2026-10-17): the WINDOW-model twin of the above — see its definition }
procedure D08CD_GlyphBlitWin(winOfs: LongInt; XOff, W_A: Word; Src: Pointer);
procedure D0968_SetCtx(A: Longint);
procedure D0988_BumpAlloc(Dst: Pointer);
(* p127 (A8, 2026-10-14): the target's DRV 0x09E4 (190 B, frame 0x2C4, ca 08 00)
   is `D09E4_FileDump(Src: Pointer; Name: String)` with a plain Pascal body
   (probe PU126: 38 raw diffs, ALL masked = StackCheck + 8 RTL far-call
   operands + the near call to S0AA2_Pixel).  `Name` is a VALUE String: the
   target's 21 B entry `c4 7e 06 / 06 57 / 8d be 00 ff / 16 57 / b8 ff 00 / 50
   / 9a dc 0a` IS the compiler's hidden param copy (dst bp-0x100), and the
   frame closes exactly: 2 + J(102) + I(104) + RowBuf(244, 320 B) +
   F: File(2C4, 128 B) = 0x2C4.  The retired (W2,W1: Word; Name: Pointer)
   form with the hand-written asm copy made VALLEY's caller pass a bare
   far-pointer concat result the compiler cannot name, so the call was a
   db-pin and this proc was dead-stripped from the link. *)
procedure D09E4_FileDump(Src: Pointer; Name: String);
procedure L0B6B_FontAlloc(var Pair: TPtrWords);
procedure L0BA2_FontPtrSave(Pair: TPtrWords);
procedure D0BBD_MaskBuild(A,B: Word);
procedure D0D8A_DrawText(D,C,Y,X: Word; S: String);
{ Q-DRV-57 DELETED (p125): the 79 B `D0D8A_Str` String bridge is gone; the
  value-String formal is the target's own construct (probe PU125U: 116 B,
  frame 104h, ONE hidden copy into bp-100h) and every caller now calls this
  proc directly }
procedure D0E78_EditField(H,G,F,E: Word; Buf,Res: Pointer);
procedure D140B_HiLoad(Tbl: Pointer; Name: String);
procedure D14C0_HiSave(Tbl: Pointer; Name: String);
procedure D1535_MenuDraw(Tbl: Pointer; Y,X: Word);
procedure D1607_HiSearch(Tbl: Pointer; SHi: Integer; SLo: Word;
  Name: String; Y,X: Word);
function Drv1873_BoundsTest(P: Pointer; wHi, wLo: Word): Boolean;
procedure Drv1945_ClearLatchBuf;
procedure Drv1962_KbdInstall;
procedure Drv19C0_KbdRemove;
function Drv19EA_KeyHeldOrLatched(Idx: Word): Word;
function Drv1A27_KeyHeld(Idx: Word): Word;
procedure Drv1A4A_WaitRelease(Idx: Word);
procedure Drv1A64_WaitAnyKey;
procedure Drv1A94_WaitNoKey;
procedure Drv1AD3_LineReader(var Dest: String);
procedure Drv1E96_SoundSet(P12, P10, P8, P6: Word);
procedure Drv1EBD_SoundStop2;
procedure Drv1ECE_TickReset;
procedure Drv1EDF_WaitTicks(Hi, Lo: Word);
function Drv1F11_ResFormat(L: Longint; P6: Integer): String;
procedure Drv200E_Init;
{ p128: Drv206E_Init DELETED (p127 NEXT(1)) - the target's DRV unit init block
  (3771:206E, 12 B) IS a bare StackCheck frame, i.e. an EMPTY init section; the
  pilot's empty proc plus `begin Drv206E_Init; end.` made ours a 16 B init block
  PLUS an ours-only 12 B proc and a surplus `0E E8` site. }
{ p133: `procedure KbdISR;` DELETED from the interface - probe PU132F measured
  `interrupt` in an interface = Error 36: BEGIN expected, while PU132G
  (implementation-only `interrupt` + an interface driver) compiles and emits the
  target's own prologue/epilogue/RELOCATED DS load.  Nothing outside DRV.PAS
  references KbdISR (only DRV.PAS:2516 `SetIntVec(9, @KbdISR)`). }
{ p135: `procedure TimerISR;` DELETED from the interface - an `interrupt`
  proc cannot be declared in an interface (p133's PU132F: Error 36).  The only
  reference is DRV.PAS's own `SetIntVec($1C, @TimerISR)`. }
{ Q-DRV-57 OPEN: L0B6B/L0BA2 missing, census 0B6B/0BA2 far CA+0004 roster slot }
procedure Drv1FBB_Shutdown;
{ p81: XGetVec/XSetVec DELETED - the target's DRV:19A1/19B1/19DE/1E49/
  1E59/1E7B are direct far calls into 397D (TPL Dos) GetIntVec/SetIntVec. }
{ Q-DRV-57 DELETE candidate: X01F4 dupe of HLP H002D helper 002D }
procedure X01F4_GetMode(P: Pointer);
{ Q-DRV-57 DELETE candidate: X021A dupe of HLP H0054 helper 0054 }
procedure X021A_SetMode(Mode: Byte);
{ Q-DRV-57 DELETE candidate: X022F inline frag 022F, no roster slot in 53 }
procedure X022F_HeapAlloc(P: Pointer);
{ Q-DRV-57 DELETE candidate: X03E5 inline frag 03E5 AD28:=0, no slot }
procedure X03E5_Zero;
{ Q-DRV-57 DELETE candidate: X132C inline frag 132C GetMem $133, no slot }
procedure X132C_Alloc(var Pair: TPtrWords);
{ p128: X137F_Validate DELETED (p127 NEXT(1)) - it was an EMPTY 18 B stub and the
  target's 0x18AB calls the REAL 0x137F (= our S137F_Init) at that site; the stub
  made an ours-only proc head and an ours-only `0E E8` owner. }

implementation

(* ---------------- p131 (A8): S137F_Init's string-constant pool ----------------
   The target's DRV 0x134D..0x137F is the COMPILER's 50 B string pool
   (`1E` + 'd'#129'si computer software' padded to 30 chars, `03` + '   ',
   `0E` + 'NONAME        ') and the proc's own 140 B then start at 0x137F.
   Our previous body was a db-pinned asm copy carrying the three pool
   pointers as hard-coded literals (`BF 4D 13` / `BF 6C 13` / `BF 70 13`),
   so the compiler never saw a string constant and emitted NO pool -- which
   is what held the whole 0x137F..0x1607 group 50 B low (p130 PART 4).
   Source form PROBED (PU131F/PU131G, probes/p131_drv_strpool/): a 12-entry
   record view -- Name String[30] @0x00, A: array[1..12] of Longint @0x1F,
   B: array[1..12] of String[3] @0x4F, C: array[1..12] of String[14] @0x7F
   -- with `Q^.A[Idx] := 0` (the target's single `31 C0 26 89 45 1B 26 89 45
   1D` is ONE 32-bit store; two Word statements recompute the base) and the
   two string assigns inside `for Idx := 1 to 12`.  Probe result: 190/190
   bytes == the target's 0x134D..0x140B window, the only differing bytes the
   4 StackCheck operand bytes, the 3 pool pointers and the 3 RTL far-call
   operands.  REFUTED on the way: `with Q^.A[Idx] do` (materialises a hidden
   4-byte pointer temp: frame 6, `les di,[bp-6]` twice) and a 2-Word record
   assigned from a typed const (loads CX/BX from DGROUP). *)
const
  S137F_N30 = 'd'#129'si computer software        ';
  S137F_C3  = '   ';
  S137F_N14 = 'NONAME        ';

type
  TS137FRec = packed record
    (* PORT P3.1b: `packed` is REQUIRED, not cosmetic — the target's own field
       offsets are A[1]=0x1F, B[1]=0x4F, C[1]=0x7F and the record is 0x133 B
       (`BlockRead(F, Tbl^, $133)` in D140B_HiLoad is the whole record; the
       `les di,Tbl / add di,4*I / +0x1B`,`+0x4B`,`+0x70` immediates in the
       target's own bytes are the field strides).  Those offsets are 1-byte
       aligned because `Name: String[30]` is 31 B; FPC's default record
       alignment rounds the `array[..] of Longint` up to 4 and puts A[1] at
       0x20, sliding every field by one byte.  MEASURED: un-packed gives
       A[1]=32 B[1]=80 C[1]=128 / size 308 (= 0x134, one byte too big for the
       target's BlockRead count), `packed` gives 31/79/127 / size 307 = 0x133.
       S137F_Init writes through this type and D1535_MenuDraw reads it, so a
       wrong layout is a silent hi-score-table corruption. *)
    Name: String[30];              { +0x00, 31 B }
    A: array[1..12] of Longint;    { +0x1F, 48 B }
    B: array[1..12] of String[3];  { +0x4F, 48 B }
    C: array[1..12] of String[14]; { +0x7F, 180 B; record ends at 0x133 }
  end;
  PS137FRec = ^TS137FRec;


(* FORWARDS: near impl-only (G5 pattern) so same-unit callers emit
   near E8 with near param bases; far 0798/0871 live in HLP. *)
{$F-}
{ Q-DRV-57 KEEP: X0E00 pairs to unpaired census 0E00 near C3 triple-init }
procedure X0E00_Stage2; forward;
procedure Drv18AB_StructInit; forward;
procedure Drv1E24_TimerInstall; forward;
procedure Drv1E62_TimerRemove; forward;

(* ---------------- helper for Name ptr to String, System Move only ---------------- *)
(* LOOPFIX 2026-10-11: far to coax LES plus far call like VALLEY 0ADC shape *)
(* LOOPFIX 2026-10-11b: callers pass Pointer(Name) redundant cast to coax *)
(* LES DI plus push ES DI instead of push mem push mem, frames unchanged *)

{$F+}

{$F+}
procedure PToS(Dst: Pointer; var S: String; MaxLen: Word);
var
  L, I: Byte;
begin
  L := PBytes(Dst)^[0];
  if L > MaxLen then L := MaxLen;
  S[0] := Chr(L);
  for I := 1 to L do
    S[I] := Chr(PBytes(Dst)^[I]);
end;
{$F-}


{$F-}



{$F+}

{$F-}
{ PORT P3.1b: `S1F11_ResFmt(Dst: Pointer; A,B,C: Word)` DELETED (with its
  interface declaration at the top of the unit).  It was a STUB the decomp
  authored for the SAME target routine the real `Drv1F11_ResFormat` implements:
  its own note says "TRACED 3771 colon 1F11 ... real body is string only via 0E6F
  0B0E 0ADC plus 20h to 30h loop", i.e. exactly the 0x1F11 body Drv1F11_ResFormat
  has.  The only site that ever called 0x1F11 is D1535_MenuDraw (target bytes
  `0E E8 3A 09` at DRV+0x15D3 -> 0x1F11) and MenuDraw's db-pinned call named this
  stub ("pilot S1F11 near C2+000A pops 5 vs VALLEY CA+0006 pops 3 so runtime
  stack drifts, bytes only, never executed") - a body whose only purpose was a
  6-byte byte-shape, like the other pilot-only stubs the port already dropped
  (Drv206E_Init, X137F_Validate).  grep: 0 callers anywhere in the spec or the
  port.  MenuDraw now calls the REAL `Drv1F11_ResFormat` at that site. }


{$F-}
procedure S0000_BlitW(DstSeg, DstOfs, Col, Row, SrcSeg, SrcOfs: Word);
(* TRACED 3771 colon 0000, the 16x16sprite blitter: `movsw` x16 per plane,
   plane stride $1F40, row stride 40, source read FLAT from src+2 (the U6
   record's 2-byte W/H header is skipped, its 128 payload bytes are read in
   one run).  PORT P3.1: the body below is the target's own instruction stream
   as real Pascal — `les di,[bp+0C]` is the far pair (E,F) = (seg,ofs) and
   `lds si,[bp+04]` is (A,B)... i.e. the callee's bp map of a left-to-right
   push: the FIRST declared pair is the DESTINATION (the screen buffer, whose
   far pair the caller passes as ScreenWS.S/ScreenWS.O), the second is the
   SOURCE (a SprTab entry, i.e. a U6 record).  No port I/O, no INT: this is a
   pure memory move, so it becomes a move — through HalFarPtr, because the two
   16-bit words cannot be a 64-bit pointer (see hal_sdl). *)
var
  Src, Dst: PByte;
  LPlane, LRow: Word;
begin
  Src := HalFarPtr(SrcSeg, SrcOfs);
  Inc(Src, 2);                       { `add si,2`: past the record header }
  for LPlane := 0 to 3 do
  begin
    (* QUEUE M2: the plane stride is the SCREEN BUFFER's (HalScrPlaneBytes), not the constant
       $1F40.  With the mod the buffer is 4 x $8000 B, so a tile row >= 200 belongs to ITS OWN
       plane; the hard-coded $1F40 stride is exactly what made those rows land in the next
       plane's slab (MEASURED in m1's V8).  Plain: $1F40, byte for byte the target's own.
       QUEUE M6: the ROW stride is the buffer's too (HalScrRowBytes: 40 plain, HalMapCols*2
       with the mod — the column extension changes how many bytes a screen row holds). *)
    Dst := HalFarPtr(DstSeg, DstOfs) + LongInt(Row) * HalScrRowBytes + Col
           + LongInt(LPlane) * HalScrPlaneBytes;
    for LRow := 0 to 15 do
    begin
      Dst[0] := Src[0];
      Dst[1] := Src[1];
      Inc(Src, 2);
      Inc(Dst, HalScrRowBytes);
    end;
  end;
end;
{$F-}


{$F-}
procedure S013A_BlitB(DstSeg, DstOfs, Col, Row, SrcSeg, SrcOfs: Word);
(* TRACED 3771 colon 013A, the 8x8 byte blitter: `movsb` x8 per plane, plane
   stride $1F40, row stride 40, source read FLAT from src+2 (32 B = 4 planes x
   8 rows x 1 B).  Same two far pairs as S0000_BlitW (dst = (A,B), src = (E,F))
   and the same substitution: the asm body is a pure memory move, so it is real
   Pascal over HalFarPtr. *)
var
  Src, Dst: PByte;
  LPlane, LRow: Word;
begin
  Src := HalFarPtr(SrcSeg, SrcOfs);
  Inc(Src, 2);                       { `add si,2`: past the record header }
  for LPlane := 0 to 3 do
  begin
    Dst := HalFarPtr(DstSeg, DstOfs) + LongInt(Row) * HalScrRowBytes + Col
           + LongInt(LPlane) * HalScrPlaneBytes;   { QUEUE M2/M6: the screen buffer's strides }
    for LRow := 0 to 7 do
    begin
      Dst[0] := Src[0];
      Inc(Src, 1);
      Inc(Dst, HalScrRowBytes);
    end;
  end;
end;
{$F+}


(* ---------------- boundary stubs, vector services ---------------- *)

(* ---------------- boundary stubs, driver internals ---------------- *)

procedure X01F4_GetMode(P: Pointer);
var Rsv: Word;
begin
  (* PORT P3.1: `mov ah,$0F / int $10` is the HAL's mode register (the same
     one HLP's H002D_GetMode reads, P3.5).  The target takes AL — a BYTE store
     to bp-1 then a byte reload — and zeroes AH, so only the low byte of the
     read-back reaches the caller's word store. *)
  Rsv := HalVideoGetMode and $FF;
  PWord(P)^ := Rsv;
end;
{$F+}


procedure X021A_SetMode(Mode: Byte);
begin
  (* TRACED 3771:021A frame 0, far lret 2, AH 00 AL mode INT 10 set mode *)
  (* 200E passes AL $0D which is 320 by 200 16 color *)
  (* PORT P3.1: `mov ah,0 / mov al,Mode / int $10` is HalVideoSetMode — the
     target's own mode register, which HLP's H0054_SetMode also writes
     (P3.5), so the two units share one piece of machine state as they did. *)
  HalVideoSetMode(Mode);
end;
{$F+}


procedure X022F_HeapAlloc(P: Pointer);
begin
  (* TRACED 3771:022F frame 0, far lret 4, GetMem AX $7D00 via System 023F
     PORT P6.5: the target's own call site is `X022F_HeapAlloc(@0xAA02)` -- the
     ADDRESS of the 4-B ScreenPtr pair -- and its body is `GetMem(P^, $7D00)`,
     i.e. an allocator that writes a seg:ofs PAIR through the pointer.  The port
     writes the pair from the HAL's registered block arena (hal_sdl
     HalPairAlloc) instead of a host pointer, so the value the game stores stays
     the game's own 4 bytes and `HalFarPtr` resolves it. *)
  { QUEUE M2: the screen buffer is allocated through the HAL's own hook, because with --overscan
    it is the mod's 4 x $6000-B buffer (and the same 32,000 B are still reserved in the game's
    arena, so no other allocation moves).  See hal_sdl.HalScreenAlloc. }
  HalScreenAlloc(PByte(P)^, Alloc7D00);
end;
{$F-}

procedure ScreenPtrLoad;
begin
  (* PORT P6.5: the host pointer the port's own call sites need, derived from the
     pair the game owns.  Called right after the pair is allocated; the pair
     never changes afterwards, so the two cannot drift. *)
  ScreenPtr := HalFarPtr(ScreenWS.S, ScreenWS.O);
  HalScreenPtrPublish(ScreenPtr);   (* PORT: let the HAL report where this points *)
end;


(* ---------------- minimal near stubs, exact frames ---------------- *)

{$F-}
procedure S0250_SetPage(P: Byte);
begin
  (* PORT P3.4: INT 10h AH=05h (set the displayed page) is a HAL call; the
     target's 320x200 pages live at A000:0000 / A000:2000, i.e. 0x2000 apart
     inside one plane (HAL_PAGE_BYTES). *)
  HalVideoSetPage(P);
  DspPage := P;
end;
{$F+}


(* ================= E01 3771 colon 026D VGA init plane upload ================= *)

{$F+}
procedure D026D_VgaInit(Src: Pointer);
begin
  (* PORT P3.4: the Graphics Controller setup (`out 3CE/3CF`) is a HAL call:
     GC[1]=0 GC[0]=$0F GC[5]=0, i.e. write mode 0 — the mode the plane copies
     below (and the whole HalPlanes model) implement. *)
  HalVideoGcInit;
  (* QUEUE M2: THE UPLOAD IS THE ONLY ROUTE FROM THE SCREEN BUFFER TO THE PAGE, and it keeps the
     game's own TIMING (paint into the buffer, upload into the hidden page, then flip).  What
     changes is its SIZE and SOURCE STRIDE: the buffer is 4 planes at HalScrPlaneBytes and the
     composed screen is HalScrFillBytes = rows*40, so with --overscan the extended tile rows and
     the HUD band ride the SAME upload the visible rows always did.  Plain: 4 x 8,000 B from
     0/$1F40/$3E80/$5DC0, the target's own four Moves. *)
  if DspPage = 0 then
  begin
    HalSeqMapMask(1);
    Move(PBytes(Src)^[0], HalWinPtr(HalPageBytes)^, HalScrFillBytes);
    HalSeqMapMask(2);
    Move(PBytes(Src)^[HalScrPlaneBytes], HalWinPtr(HalPageBytes)^, HalScrFillBytes);
    HalSeqMapMask(4);
    Move(PBytes(Src)^[2 * HalScrPlaneBytes], HalWinPtr(HalPageBytes)^, HalScrFillBytes);
    HalSeqMapMask(8);
    Move(PBytes(Src)^[3 * HalScrPlaneBytes], HalWinPtr(HalPageBytes)^, HalScrFillBytes);
    S0250_SetPage(1);
  end
  else
  begin
    HalSeqMapMask(1);
    Move(PBytes(Src)^[0], HalWinPtr($0000)^, HalScrFillBytes);
    HalSeqMapMask(2);
    Move(PBytes(Src)^[HalScrPlaneBytes], HalWinPtr($0000)^, HalScrFillBytes);
    HalSeqMapMask(4);
    Move(PBytes(Src)^[2 * HalScrPlaneBytes], HalWinPtr($0000)^, HalScrFillBytes);
    HalSeqMapMask(8);
    Move(PBytes(Src)^[3 * HalScrPlaneBytes], HalWinPtr($0000)^, HalScrFillBytes);
    S0250_SetPage(0);
  end;
  V_AD28 := 0;
end;
{$F+}


{$F+}
procedure X03E5_Zero;
begin
  (* TRACED 3771:03E5 frame 0, far lret 0, AD28 is 0 *)
  V_AD28 := 0;
end;
{$F+}


{$F+}
procedure S03F6_Bounds(A, B, C, D: Integer);
begin
  if A > $27 then Exit;
  if B > $C7 then Exit;
  if -C >= A then Exit;
  if -D >= B then Exit;
  if V_AD28 >= $64 then Exit;
  Inc(V_AD28);
  if A < 0 then begin C := C + A; A := 0; end;
  if B < 0 then begin D := D - B; B := 0; end;
  if A + C > $28 then C := $28 - A;
  if B + D > $C8 then D := $C8 - B;
  { p108 (A8): the four db-pins become the target's own codegen — the record
    fields are A,B,C,D at +0/+2/+4/+6, so the stores are in A,B,C,D order
    (p107 §2).  p105's probe proves TP 6.0 emits the target's exact shape:
    mov <param>,ax / mov di,V_AD28 / mov cl,3 / shl di,cl / mov [di+base-8],ax,
    re-reading V_AD28 once per statement (probe/P105P.EXE img 0x14e..0x18a). }
  ClipStack[V_AD28].A := A;
  ClipStack[V_AD28].B := B;
  ClipStack[V_AD28].C := C;
  ClipStack[V_AD28].D := D;
end;
{$F-}


{$F-}
(* p115 (A8/DRV CODE): the target's DRV+0x4CB (137 B) and DRV+0x568 (141 B)
   are the drain's two per-record 4-plane row-copy helpers, both NEAR
   (`ret 0xc`) and impl-only (target order 0x3F6 Bounds, 0x4CB, 0x568, 0x609,
   so they are declared here, before the drain, or TPC dead-strips them).
   Identical except the A000:0000 / A000:2000 destination base.
   MEASURED (probes/p115_a8_drv_code): frame 0x0a with the for-limit temp at
   bp-0x0a and the mask byte at bp-0x07 - a `Spare: Word` local (p114's
   hypothesis) adds 2 bytes and is REFUTED; the loop var must be Integer
   (`jg`, not `ja`).  Both bodies mask-PASS their target range (137/141 B,
   4 masked = the far Move operand) with an IDENTICAL mnemonic stream. *)
procedure D04CB(Dst: Pointer; X, Row, Count, Height: Integer);
var
  R: Word;
  I: Integer;
  Plane: Word;
  Mask: Byte;
begin
  R := Row;
  Mask := 1;
  for Plane := 0 to 3 do
  begin
    (* PORT P3.4: map mask via the HAL; the target doubles Mask for the next
       plane AFTER the OUT (add al,al / mov Mask,al), so the order is kept. *)
    HalSeqMapMask(Mask);
    Mask := Mask + Mask;
    Row := R;
    for I := 1 to Height do
    begin
      { QUEUE M2/M6: the SOURCE is the screen buffer (its own plane and ROW strides); the
        DESTINATION is a display page, where the same row stride is the window offset inside
        that page's own base. }
      Move((PByte(Dst) + LongInt(Plane) * HalScrPlaneBytes + LongInt(Row) * HalScrRowBytes + X)^,
        HalWinPtr($0000 + LongInt(Row) * HalScrRowBytes + X)^, Count);
      Inc(Row);
    end;
  end;
end;
{$F-}


procedure D0568(Dst: Pointer; X, Row, Count, Height: Integer);
var
  R: Word;
  I: Integer;
  Plane: Word;
  Mask: Byte;
begin
  R := Row;
  Mask := 1;
  for Plane := 0 to 3 do
  begin
    (* PORT P3.4: map mask via the HAL; the target doubles Mask for the next
       plane AFTER the OUT (add al,al / mov Mask,al), so the order is kept. *)
    HalSeqMapMask(Mask);
    Mask := Mask + Mask;
    Row := R;
    for I := 1 to Height do
    begin
      { QUEUE M2/M6: the SOURCE is the screen buffer (its own plane and ROW strides); the
        DESTINATION is a display page, where the same row stride is the window offset inside
        that page's own base. }
      Move((PByte(Dst) + LongInt(Plane) * HalScrPlaneBytes + LongInt(Row) * HalScrRowBytes + X)^,
        HalWinPtr(HalPageBytes + LongInt(Row) * HalScrRowBytes + X)^, Count);
      Inc(Row);
    end;
  end;
end;
{$F+}


{$F+}
(* p115 (A8/DRV CODE): target DRV+0x609 (246 B) is the clip-stack FLUSH, not a
   Bounds/PlaneFill wrapper - the p113 residual "extra D06FF_PlaneFill at
   DRV.PAS:839" and "one missing DspPage reader" are this ONE body.
   It clears the clip list through the two copy helpers, routed by DspPage.
   Callers (D0E78_EditField) already emit the target's own push sequences, so
   the `(A, B: Word)` signature is unchanged; `DstP` aliases the B param's own
   two words (ofs = [bp+6] = B, seg = [bp+8] = A), which is what makes the
   target's two DIRECT pushes `ff 76 08 / ff 76 06` come out (a materialised
   `Ptr(B, A)` builds the pointer in registers instead - REFUTED, 89 insns).
   MEASURED: mask-PASS over the target's 221 B post-prologue body with an
   IDENTICAL mnemonic stream (84/84). *)
procedure S0609_Drain(A, B: Word);
var
  I: Integer;
  DstP: Pointer;
begin
  if V_AD28 = 0 then Exit;
  (* PORT P3.1: the target's `out 3CE/3CF` prologue here is the SAME Graphics
     Controller setup D026D_VgaInit performs (GC[1]=0, GC[0]=$0F, GC[5]=0 =
     write mode 0, the mode the plane copies implement) -> the P3.4 HAL call. *)
  HalVideoGcInit;
  (* PORT P3.1: `DstP: Pointer absolute B` was a 16-bit overlay of the second
     parameter and cannot be a pointer in a flat address space (it read 6 bytes
     of the neighbouring stack slot).  (A, B) is the caller's own far pair —
     D0E78_EditField passes (ScreenWS.S, ScreenWS.O), i.e. segment then offset —
     so the destination is the registered bank the pair names. *)
  DstP := HalFarPtr(A, B);
  if DspPage = 0 then
  begin
    for I := 1 to V_AD28 do
      D04CB(DstP, ClipStack[I].A, ClipStack[I].B, ClipStack[I].C, ClipStack[I].D);
  end
  else
  begin
    for I := 1 to V_AD28 do
      D0568(DstP, ClipStack[I].A, ClipStack[I].B, ClipStack[I].C, ClipStack[I].D);
  end;
  V_AD28 := 0;
end;
{$F+}


(* ================= E02 3771 colon 06FF planar split fill ================= *)

procedure D06FF_PlaneFill(Dst: TPtrWords; Flags: Byte);
(* sub SP 2, local FillVal at BP minus 1, lret 6 *)
(* Fars 04DF plus 114B FillChar x4, no ports INT, strides plus 1F40h *)
(* Called x6 externally, Flags first confirmed by AND sequence *)
(* VALLEY: LES Dst param plus ADD DI imm per FillChar, no PD local *)
var
  FillVal: Byte;
  DP: Pointer;
  (* PORT P6.5: was `DP: Pointer absolute Dst` -- an 8-byte host Pointer laid
     over the 4-byte TPtrWords formal, which read two bytes of the caller's
     stack.  The pair IS the pointer in the target, so it is resolved the way the
     game's other far pairs are. *)
begin
  DP := HalFarPtr(Dst.S, Dst.O);
  { QUEUE M2: the fills walk the SCREEN BUFFER, so both the plane stride and the filled length are
    the buffer's (HalScrPlaneBytes / HalScrFillBytes = the composed screen).  Plain: 4 x $1F40
    filled with 8,000 B each, the target's own four FillChars.  With the mod the clear covers the
    whole composed screen (map rows + band), which is why it also tells the HAL the band is gone. }
  if (Lo(Flags) and 1) <> 0 then FillVal := $FF else FillVal := 0;
  FillChar(PBytes(DP)^[0], HalScrFillBytes, FillVal);
  if (Lo(Flags) and 2) <> 0 then FillVal := $FF else FillVal := 0;
  FillChar(PBytes(DP)^[HalScrPlaneBytes], HalScrFillBytes, FillVal);
  if (Lo(Flags) and 4) <> 0 then FillVal := $FF else FillVal := 0;
  FillChar(PBytes(DP)^[2 * HalScrPlaneBytes], HalScrFillBytes, FillVal);
  if (Lo(Flags) and 8) <> 0 then FillVal := $FF else FillVal := 0;
  FillChar(PBytes(DP)^[3 * HalScrPlaneBytes], HalScrFillBytes, FillVal);
  HalScrCleared;
end;
{$F+}


(* ================= E03 3771 colon 07B3 row fill plane loop ================= *)

procedure D07B3_RowFill(Dst: Pointer; P0E, P0C, P0A: Word;
  P8: Integer; P6: Word);
(* sub SP 0A, lret 0E, locals I LI-temp Mask Row Plane, 4 words plus temp *)
(* Fars 04DF plus 114B x2 in loop bodies, no ports INT *)
(* Strides AX equals 40 times Row MUL 28h, AX equals 8000 times Plane *)
(* Control mask 1 plane 0 to 3, inner 1 to P8 direct, count P0A per Fill *)
(* VALLEY: I at minus 2 Mask at minus 4 Row at minus 6 Plane at minus 8 *)
(* VALLEY: snapshot temp at minus 0A holds P8 per for, no LCnt named var *)
(* VALLEY: P8 Integer so entry test is signed jg, Row assign per iter *)
(* VALLEY: BX parks P0E first then LES plus 3 ADDs, P0E text-first *)
(* LOOPFIX 2026-10-11: P0E first Row second Plane third to coax BX park *)
(* LOOPFIX 2026-10-11b: reversed to Plane Row P0E, TP evals right-to-left *)
(* so execution is P0E Row Plane with BX park plus LES plus 3 ADDs *)
(* LOOPFIX 2026-10-11c: index is P0E-first Pascal so TP loads P0E to BX *)
(* before the MULs which clobber AX DX only, then 3 ADDs to DI *)
var
  LI: Integer;
  LMask, LRow, LPlane: Word;
  LBase: PByte;
begin
  LMask := 1;
  { QUEUE M2/M6: `POuter4(Dst)` is a plane view of EXACTLY 200 rows (8,000-B planes), so it
    cannot address the mod's buffer.  The strides are explicit here: plane * HalScrPlaneBytes +
    row * HalScrRowBytes (40 plain, the column extension's row width with the mod). }
  LBase := PByte(Dst);
  for LPlane := 0 to 3 do
  begin
    LRow := P0C;
    if (P6 and LMask) = 0 then
      for LI := 1 to P8 do
      begin
        FillChar((LBase + LongInt(LPlane) * HalScrPlaneBytes + LongInt(LRow) * HalScrRowBytes + P0E)^,
          P0A, 0);
        Inc(LRow);
      end
    else
      for LI := 1 to P8 do
      begin
        FillChar((LBase + LongInt(LPlane) * HalScrPlaneBytes + LongInt(LRow) * HalScrRowBytes + P0E)^,
          P0A, $FF);
        Inc(LRow);
      end;
    Inc(LMask, LMask);
  end;
end;
{$F+}


(* ================= E04 3771 colon 0887 WORD blitter wrapper ================= *)

procedure D0887_BlitW(DstSeg, DstOfs, Col, Row, SrcSeg, SrcOfs: Word);
begin
  S0000_BlitW(DstSeg, DstOfs, Col, Row, SrcSeg, SrcOfs);
end;
{$F+}


(* ================= E05 3771 colon 08AA BYTE blitter wrapper ================= *)

procedure D08AA_BlitB(DstSeg, DstOfs, Col, Row, SrcSeg, SrcOfs: Word);
begin
  S013A_BlitB(DstSeg, DstOfs, Col, Row, SrcSeg, SrcOfs);
end;
{$F+}


(* ================= E06 3771 colon 08CD glyph fetch plus blit ================= *)

{ PORT (2026-10-17, --overscan, docs/EXTVIEW.md): THE WINDOW-MODEL GLYPH BLIT.
  The game's own D08CD_GlyphBlit above writes through a plane view of the screen buffer whose
  planes are EXACTLY 200 rows (TPlane200 = array[0..199], TOuter4 = 4 of them, contiguous), so it
  cannot address a row >= 200 at all: such a write bleeds into the next plane's 8,000 bytes.  The
  extended view needs the HUD band BELOW the map's tile rows, so P16_DrawGlyphString uses this
  instead: the same glyph data at the same window offsets, written through HalWinPtr — the window
  model the map painters already use, where each plane is its own HAL_PLANE_SPAN-byte array (1,638
  rows at 40 B/row).  With the mod off it writes the same bytes at the same offsets, which is why
  the plain picture is unchanged. }
procedure D08CD_GlyphBlitWin(winOfs: LongInt; XOff, W_A: Word; Src: Pointer);
var
  W: Word; H: Integer; Cursor, Plane: Word; Inner: Integer; Row: Word;
begin
  { QUEUE M2/M6: the destination is the SCREEN BUFFER (the same memory the painters blit into), at
    its own plane and ROW strides; `winOfs` is a row*40 offset inside a plane, so it folds into
    `Row`.  The HUD band lives below the map's tile rows in that buffer and the UPLOAD carries it
    to the page; a page write here would be erased by the next upload. }
  W := PBytes(Src)^[0];
  H := PBytes(Src)^[1];
  Cursor := 2;
  for Plane := 0 to 3 do
  begin
    Row := W_A;
    for Inner := 1 to H do
    begin
      Move(PBytes(Src)^[Cursor],
        HalScrPlanePtr(Plane, winOfs + LongInt(Row) * HalScrRowBytes + XOff)^, W);
      Inc(Cursor, W); Inc(Row);
    end;
  end;
end;

procedure D08CD_GlyphBlit(Dst: Pointer; XOff, W_A: Word; Src: Pointer);
(* sub SP 0E, lret 0C, locals W H Cursor Plane Inner Row, 6 words *)
(* plus hidden for-temp at minus 0E holding H per inner for, no H2 var *)
(* Fars 04DF plus 1128 per inner cell, no ports INT, strides 40 8000 *)
(* Flow w Src 0 h Src 1 cursor 2 plane 0 to 3 row loop inner 1 to H *)
(* VALLEY: H Integer so entry test is signed jg, snapshot temp inline *)
(* VALLEY: BX parks XOff first then LES plus 3 ADDs, XOff text-first *)
(* LOOPFIX 2026-10-11: XOff first Row second Plane third to coax BX park *)
(* LOOPFIX 2026-10-11b: reversed to Plane Row XOff, TP evals right-to-left *)
(* so execution is XOff Row Plane with BX park plus LES plus 3 ADDs *)
(* LOOPFIX 2026-10-11c: dst index is XOff-first Pascal so TP parks XOff *)
(* in BX before the MULs, src Cursor shape already matches, no change *)
var
  W: Word;
  H: Integer;
  Cursor, Plane: Word;
  Inner: Integer;
  Row: Word;
begin
  (* PORT P3.1: the target's entry block is just the U6 record's 2-byte header
     — `les di,Src` / `mov al,[di]` -> W, `mov al,[di+1]` -> H (both zero-
     extended by `xor ah,ah`), reloading the far pointer for each read.  Two
     plain byte loads in the port; the plane/row loop below was already the
     target's own Pascal. *)
  W := PBytes(Src)^[0];
  H := PBytes(Src)^[1];
  Cursor := 2;
  for Plane := 0 to 3 do
  begin
    Row := W_A;
    for Inner := 1 to H do
    begin
      { QUEUE M2/M6: explicit plane arithmetic at the SCREEN BUFFER's strides (POuter4's plane view
        is exactly 200 rows and cannot reach the mod's rows). }
      Move(PBytes(Src)^[Cursor],
        (PByte(Dst) + LongInt(Plane) * HalScrPlaneBytes + LongInt(Row) * HalScrRowBytes + XOff)^, W);
      Inc(Cursor, W); Inc(Row);
    end;
  end;
end;
{$F+}


(* ================= E07 3771 colon 0968 setter ================= *)

procedure D0968_SetCtx(A: Longint);
(* No locals, lret 4 = ONE 4-byte param (p82): the target's P04 passes the U6
   thunk's DX:AX result straight in (52 50 9A <DRV:0968>), so the param must be
   a single 4-byte value, not two Word params (which forced a program-local
   split wrapper).  Body unchanged: mov AX BP+6 mov DX BP+8, 3 word stores.
   Shape probe: p82 probe PU.Set4 -> 55 89 e5 31 c0 9A<SC> 8B 46 06 8B 56 08. *)
begin
  (* PORT P3.1: the target's body is three word stores of a 16-bit far pointer
     plus the bump counter — real Pascal now.  `A` is the target's own
     `Longint(far pointer)` (VALLEY.PAS:121 passes `Longint(U6_DataPtr)`), i.e.
     segment:offset packed with the segment in the HIGH word, so the two words
     the game stores stay the game's own state and HalFarPtr resolves them. *)
  V_AD2A := Word(A);                 { `mov ax,[bp+6] / mov V_AD2A,ax` — offset }
  V_AD2C := Word(A shr 16);          { `mov dx,[bp+8] / mov V_AD2C,dx` — segment }
  V_AD2E := 0;                       { `xor ax,ax / mov V_AD2E,ax` }
end;
{$F+}


(* ================= E08 3771 colon 0988 viewport bump alloc ================= *)

procedure D0988_BumpAlloc(Dst: Pointer);
(* StackCheck 2 sub SP 2, local Sz at BP minus 2, lret 4 *)
(* Globals base far ptr V_ADPtr over AD2A ofs plus AD2C seg, bump AD2E *)
(* Math b0 times b1 right-first fetch AD2E then AD2E plus 1, SHL SHL INC INC *)
(* VALLEY: bump via Inc mem-form 01 06, at-assign spills addr to AX DX *)
(* PORT P3.1: `PPointer(Dst)^ := @PBytes(V_ADPtr)^[V_AD2E]` stores the 4-byte
   far pointer — offset word then segment word, which is the layout the caller
   then reads as two words (SprTab's entries) — and the record size is the
   `W * H * 4 + 2` the bank's own 2-byte record header describes.  The port
   writes the same two words and reads the header bytes through HalFarPtr; the
   size expression stays 16-bit Word arithmetic, wrapping as the target's does. *)
var
  Sz: Word;
begin
  PWord(Dst)^ := V_AD2A + V_AD2E;
  PWord(PByte(Dst) + 2)^ := V_AD2C;
  Sz := HalFarPtr(V_AD2C, V_AD2A + V_AD2E)[0] *
        HalFarPtr(V_AD2C, V_AD2A + V_AD2E + 1)[0] * 4 + 2;
  Inc(V_AD2E, Sz);
end;
{$F+}


(* ================= E09 3771 colon 09E4 file dump ================= *)

procedure D09E4_FileDump(Src: Pointer; Name: String);
(* p127 (A8): the target's own body, probe-verified (PU126).  Frame 0x2C4,
   retf 8 (Pointer 4 + value String 4).  Comments kept from the traced form:
   Fars 0ADC StrCopy, FF 0EEB Assign, 0F22 Rewrite mode 1, 100B BlockWrite,
   0F9A Close, 04A9 CheckIO x2, near CS call 0AA2 per cell; counts StrCopy
   255, BlockWrite 0x140 per outer, outer 0xC7, inner 0x13F. *)
var
  J, I: Word;
  RowBuf: array[0..$13F] of Byte;
  F: File;
begin
  Assign(F, Name);
  Rewrite(F, 1);
  for J := 0 to $C7 do
  begin
    for I := 0 to $13F do
      RowBuf[I] := S0AA2_Pixel(Src, I, J);
    BlockWrite(F, RowBuf, $140);
  end;
  Close(F);
end;
{$F+}


{$F+}
function S0AA2_Pixel(Src: Pointer; X: Integer; Y: Word): Word;
var
  Col, Mask, Acc: Word;
begin
  Col := X div 8;
  Mask := $80 shr (X mod 8);
  Acc := 0;
  if (POuter4(Src)^[0, Y, Col] and Mask) <> 0 then Inc(Acc);
  if (POuter4(Src)^[1, Y, Col] and Mask) <> 0 then Inc(Acc, 2);
  if (POuter4(Src)^[2, Y, Col] and Mask) <> 0 then Inc(Acc, 4);
  if (POuter4(Src)^[3, Y, Col] and Mask) <> 0 then Inc(Acc, 8);
  S0AA2_Pixel := Acc;
end;
{$F+}


(* ================= L0B6B FontAlloc (TRACED 3771:0B6B file 0x38E2B len 55 frame 0 CA0400) ================= *)

procedure L0B6B_FontAlloc(var Pair: TPtrWords);
(* VALLEY: GetMem $0800 (3980:023F) + Move DS:01A8->heap $0800 (3980:1128). *)
(* Src is the heapfont master = U1.HeapFont (same symbol, link-assigned base; *)
(* moff masked ADDR). Ptr(DSeg,$01A8) spelling REFUTED (emits mov-ax-ds+temp, *)
(* rel 0x1D div); U1.HeapFont spelling MATCHES m=55 (R5 probe 2026-10-12). *)
(* OPEN: our U1.HeapFont is BSS-zero in our link; master init bytes ride *)
(* Q-DGROUP-ORDER Phase-1 (per-symbol init-vs-BSS). *)
(* PORT P6.5: `P` is the 4-B pair itself (the target's `mov di,0AD30`), so the *)
(* allocation goes into the IMAGE through HalPairAlloc and the Move target is *)
(* resolved by HalFarPtr - the same shape X022F/ScreenWS already has. *)
begin
  HalPairAlloc(Pair, $0800);
  Move(HeapFont, HalFarPtr(Pair.S, Pair.O)^, $0800);
end;
{$F+}


(* ================= L0BA2 FontPtrSave (TRACED 3771:0BA2 file 0x38E62 len 27 frame 0 CA0400) ================= *)

procedure L0BA2_FontPtrSave(Pair: TPtrWords);
(* VALLEY: DS:AF3C:=off, DS:AF3E:=seg (A3 then 89 16). *)
(* PORT P6.5: the two stores are the target's own (W_FontA = the OFFSET word *)
(* at 0xAF3C, W_FontB = the SEGMENT word at 0xAF3E); FontPtr is the host view *)
(* the single reader PGlyphs(FontPtr) needs. *)
begin
  W_FontA := Pair.O;
  W_FontB := Pair.S;
  FontPtr := HalFarPtr(Pair.S, Pair.O);
end;
{$F+}


(* ================= E10 3771 colon 0BBD mask table build ================= *)

procedure D0BBD_MaskBuild(A,B: Word);
(* StackCheck 4 sub SP 4 Mask at minus 4 Idx at minus 2, lret 4 *)
(* Table base AF48 inferred DS rel, no ports INT file, called x12 *)
(* VALLEY: direct DS table via SHL index, no PutW GetW near helpers *)
(* VALLEY init is movw imm to Mask, Pascal assign matches, no asm needed *)
(* EDIT 2026-10-11: plain DS globals to match A3 shape, disp is ADDR *)
var
  LIdx, LMask: Word;
begin
  V_AF40 := A; V_AF42 := B;
  LMask := 1;
  for LIdx := 0 to 3 do
  begin
    V_AF48Tbl[LIdx] := 0;
    if (A and LMask) <> 0 then
      Inc(V_AF48Tbl[LIdx]);
    if (B and LMask) <> 0 then
      Inc(V_AF48Tbl[LIdx], 2);
    LMask := LMask + LMask;
  end;
end;
{$F-}


{$F-}
procedure S0C2D_DrawChar(A, B, Y, X: Word; Ch: Word);
(* p117 (A8): target DRV+0x0C2D per-char painter, called per char from D0D8A
   (target 0x0D8A).  Source PROBE-SETTLED by p116 variant D5 (MASKED PASS 329 B
   / 6 masked / mnemonic stream IDENTICAL 125 insns); the interface declaration
   was DELETED in p117 - while it was present the proc stayed FAR and the call
   site carried a 1-byte push cs (target is a 3-byte near call).  A = the
   destination segment word, B = its offset word, so Dst below overlays the
   caller's far pointer exactly.  Both the destination index and the font read
   is typed multi-dimensional accesses: the flat forms are refuted by two
   measured controls (flat dest first diff +0x17 / 284 raw diffs, flat font
   +0x50 / 219).  PORT P3.1: `Dst: Pointer absolute B` was that far-pointer
   overlay; in a flat address space it becomes the resolved pair (see hal_sdl),
   with A = segment and B = offset exactly as the comment above records. *)
var
  Dst: Pointer;
  Plane: Word;
  I: Word;
  R: Word;
  PBase: PByte;
begin
  Dst := HalFarPtr(A, B);
  { QUEUE M2/M6: `POuter4(Dst)` is a plane view of EXACTLY 200 rows, so its stride is hard-wired to
    8,000 B.  The SCREEN BUFFER's strides are the HAL's now (HalScrPlaneBytes: $1F40 plain, $8000
    with --overscan; HalScrRowBytes: 40 plain, HalMapCols*2 with --overscan), and the byte column X
    is the same in both models: the target writes ONE byte per row per plane, i.e. plane * stride +
    row * rowbytes + X.  Plain: the same bytes in the same order. }
  for Plane := 0 to 3 do
  begin
    PBase := PByte(Dst) + LongInt(Plane) * HalScrPlaneBytes + X;
    case V_AF48Tbl[Plane] of
      0: begin
           R := Y;
           for I := 0 to 7 do
           begin
             PBase[LongInt(R) * HalScrRowBytes] := 0;
             Inc(R);
           end;
         end;
      1: begin
           R := Y;
           for I := 0 to 7 do
           begin
             PBase[LongInt(R) * HalScrRowBytes] := PGlyphs(FontPtr)^[Ch, I];
             Inc(R);
           end;
         end;
      2: begin
           R := Y;
           for I := 0 to 7 do
           begin
             PBase[LongInt(R) * HalScrRowBytes] := $FF - PGlyphs(FontPtr)^[Ch, I];
             Inc(R);
           end;
         end;
      3: begin
           R := Y;
           for I := 0 to 7 do
           begin
             PBase[LongInt(R) * HalScrRowBytes] := $FF;
             Inc(R);
           end;
         end;
    end;
  end;
end;
{$F+}


(* ================= E11 3771 colon 0D8A text draw string ================= *)
(* p125: the formal is a VALUE String (the target's own construct, probe
   PU125U PA = 116 B byte-identical to the target modulo the three link
   classes) - the compiler emits the hidden param copy into bp-100h at the
   proc entry, so no `Buf` local and no hand-written asm copy. *)

procedure D0D8A_DrawText(D,C,Y,X: Word; S: String);
var
  I: Integer;
begin
  if Ord(S[0]) = 0 then Exit;
  for I := 1 to Integer(Ord(S[0])) do
  begin
    S0C2D_DrawChar(D, C, Y, X, Ord(S[I]));
    Inc(X);
  end;
end;
{$F-}


{$F-}
procedure X0E00_Stage2;
begin
  L0B6B_FontAlloc(HeapRec);
  L0BA2_FontPtrSave(HeapRec);
  D0BBD_MaskBuild($0F, 0);   (* p119: arg order = the target's (`b8 0f 00 50 31 c0 50`) *)
end;
{$F+}


(* String bridge for E12 site-2, body after E16 keeps entry order intact *)

(* ================= E12 3771 colon 0E78 text input edit field ================= *)

procedure D0E78_EditField(H,G,F,E: Word; Buf,Res: Pointer);
(* Frame 30Ah, lret 10h, Res far 6 Buf far 0A E 0E F 10 G 12 H 14 *)
(* Locals maxlen minus 2 cursor minus 4 dirty minus 5 key str 106h *)
(* saved AF40 42 minus 108 10Ah, hidden string temps 20Ah 30Ah *)
(* NO declared line work bufs, flat chains use 2 hidden, frame 30Ah *)
(* dispatch PStr LineBuf WorkBuf refs need flattening, next agent *)
(* Fars 0ADC 0BF2 0B0E 0B4F 0BC7 string fam, nears 0BBD x3 0D8A x3 *)
(* plus 03F6 0609 1AD3, key filter kind 1 byte 7Fh byte lt 20h exits *)
(* VALLEY 0D8A arg order is H G F E Buf, second and fourth are not swapped *)
(* VALLEY Res store is a word mov AX, PWords matches, PBytes mismatches *)
(* VALLEY params C-order Res Buf last, Pascal reversed to match *)
(* LOOPFIX 2026-10-11: Dirty init dup after saves matches VALLEY C6 twice *)
(* LOOPFIX 2026-10-11: Dirty-gated repeat added to match VALLEY back-edges *)
(* LOOPFIX: 89E5 cmpb 0 dirty je exit plus 89EB jmp 385B9 loop head *)
(* LOOPFIX: Dirty assign 0 gives movb shape of VALLEY exit paths, no temps *)
(* LOOPFIX 2026-10-11d: site-2 via D0D8A_Str String bridge, Char folds *)
(* to BF2 temp left for far call, KeyBuf dead store gone, frame holds *)
(* LOOPFIX: 03F6 takes E F MaxLen 8, 0609 takes H G, both far per rets *)
label
  LoopHead, LoopMid, LoopDone, FilterDirty, JoinTest, LoopTop;
type
  PStr = ^String;
var
  MaxLen, Cursor: Word;
  Dirty: Byte;
  KeyBuf: String;
  SavedA, SavedB: Word;
begin
(* LOOPFIX 2026-10-11f: LoopHead is mid-head at first MaskBuild *)
(* VALLEY back-edge E9 at 386E1 targets 385BD off 0x35, skipping top *)
(* inits once-only. CAND looped to full top off 0x0F, disp B4 vs D9. *)
(* Label move only, zero bytes at head, frame 30Ah holds. *)
  MaxLen := PBytes(Buf)^[0];
  Cursor := 1; Dirty := 1;
  SavedA := V_AF40; SavedB := V_AF42;
(* TAILFIX 2026-10-12: VALLEY tail back-edge targets 0x31 (Dirty:=1 *)
(* init), JoinTest back-edge targets 0x35 (MaskBuild). Two labels. *)
LoopTop:
  Dirty := 1;
LoopHead:
  D0BBD_MaskBuild(SavedA, SavedB);
  D0D8A_DrawText(H, G, F, E, PStr(Buf)^);
  D0BBD_MaskBuild(SavedB, SavedA);
  D0D8A_DrawText(H, G, F, Pred(E + Cursor), PStr(Buf)^[Cursor]);
  S03F6_Bounds(E, F, MaxLen, 8);
  S0609_Drain(H, G);
  Drv1AD3_LineReader(KeyBuf);
  if KeyBuf[0] <> #1 then goto FilterDirty;
  if KeyBuf[1] = #127 then goto FilterDirty;
(* LOOPFIX 2026-10-12b: third filter E9-vs-EB peephole CLOSED via *)
(* verbatim db-pin (P21 precedent). VALLEY E9 7E 00 vs CAND EB 7E: *)
(* disp 126 fits short so no Pascal spelling coerces E9 (empty-else *)
(* FAILED, still EB). Pin all 10 bytes: cmpb KeyBuf[1],$20 + jae +3 *)
(* + jmp-near FilterDirty. Frame-neutral (no temps), INSERT holds so *)
(* FilterDirty lands at +0x7E; first-two E9 disps self-correct +1. *)
  (* PORT P3.1b: the pin above is REAL PASCAL in the port.  Its 10 bytes are
     `80 BE FB FE 20` cmp byte [bp-0x105],$20  (KeyBuf[1], the read-only
     `Line[2]` of the target's filter) / `73 03` jae +3 / `E9 7E 00` jmp near
     FilterDirty — i.e. "if the char is below $20, a control code, drop the
     edit and re-draw" (the two filters above it are #1 and #127).  The pin
     existed only because TP6 chose a SHORT jmp where the target's own layout
     had room for a near one; a native port has no such coupling, so the
     statement is written out and the jump distance is the compiler's. *)
  if KeyBuf[1] < #$20 then goto FilterDirty;
  PStr(Buf)^ := Copy(PStr(Buf)^, 1, Pred(Cursor)) + KeyBuf +
    Copy(PStr(Buf)^, Byte(PStr(Buf)^[0]) - MaxLen + Cursor,
    Succ(MaxLen - Cursor));
  Cursor := Succ(Cursor);
  PBytes(Buf)^[0] := MaxLen;
(* LOOPFIX 2026-10-11e: signed clamp, VALLEY 386C7 7D JGE vs CAND 73 JAE *)
(* MaxLen Cursor are Words but VALLEY cmps signed, Integer casts coax JL *)
  if Integer(MaxLen) < Integer(Cursor) then Cursor := MaxLen;
  goto JoinTest;
FilterDirty:
  Dirty := 0;
JoinTest:
  if Dirty <> 0 then goto LoopHead;
  Dirty := 1;
  if KeyBuf[0] = #2 then KeyBuf := KeyBuf[2];
  (* DISPATCH +0x186 K M 19 G 07 S 08 O 0D 1B H P 09 I Q 3A 45 *)
  if KeyBuf = 'K' then
    if Integer(Cursor) > 1 then
      Cursor := Cursor - 1;
  if KeyBuf = 'M' then
    if Integer(Cursor) < Integer(MaxLen) then
      Cursor := Cursor + 1;
  if KeyBuf = ''#25 then
  begin
    PStr(Buf)^ := Copy('                                       ', 1, MaxLen);
    Cursor := 1;
  end;
  if KeyBuf = 'G' then
    Cursor := 1;
  if (KeyBuf = ''#$07) or (KeyBuf = 'S') then
  begin
    if Integer(Cursor) < Integer(MaxLen) then
    begin
(* MERGEFIX 2026-10-12: single-statement Copy+Copy+' ' chain. VALLEY *)
(* 07S body is 5 lcalls (Copy Copy Concat Concat Assign); split stmts *)
(* emit 7 (extra Copy+Assign for `S:=S+' ''`). Merge resqueezes body *)
(* under 127 so OR-join/second-test recovers short jne form. *)
      PStr(Buf)^ := Copy(PStr(Buf)^, 1, Cursor - 1) +
        Copy(PStr(Buf)^, Cursor + 1, MaxLen - Cursor) + ' ';
    end
    else
      PBytes(Buf)^[MaxLen] := $20;
  end;
  if KeyBuf = ''#$08 then
  begin
    if Integer(Cursor) > 1 then
    begin
(* MERGEFIX 2026-10-12: same single-statement chain as 07S. VALLEY *)
(* 08 body is 5 lcalls; split form emits 7 and pushes skip past 127 *)
(* forcing je-over-E9-near shape. Merge predicts short jne return. *)
      PStr(Buf)^ := Copy(PStr(Buf)^, 1, Cursor - 2) +
        Copy(PStr(Buf)^, Cursor, MaxLen - Cursor + 1) + ' ';
      Cursor := Cursor - 1;
      if Integer(Cursor) < 1 then
        Cursor := 1;
    end;
  end;
  if KeyBuf = 'O' then
  begin
    Cursor := MaxLen;
    while (Copy(PStr(Buf)^, Cursor, 1) = ' ') and (Integer(Cursor) > 1) do
    begin
      Cursor := Cursor - 1;
    end;
    Cursor := Cursor + 1;
    if Integer(Cursor) > Integer(MaxLen) then
      Cursor := MaxLen;
    if Cursor = 2 then
    begin
      if Copy(PStr(Buf)^, 1, 1) = ' ' then
        Cursor := 1;
    end;
  end;
  if (KeyBuf = ''#$0D) or (KeyBuf = ''#$1B) or (KeyBuf = 'H') or (KeyBuf = 'P') then
    Dirty := 0;
  if (KeyBuf = ''#$09) or (KeyBuf = 'I') or (KeyBuf = 'Q') then
    Dirty := 0;
  if KeyBuf > ':' then
    if KeyBuf < 'E' then
      Dirty := 0;
(* TAILFIX 2026-10-12: VALLEY tail is `cmpb Dirty; je-over + E9 LoopTop` *)
(* (far back-edge, no mid redraw) + restore-draw block (MaskBuild then *)
(* DrawText then Bounds then Drain) falling into Res store. CAND had *)
(* inverted jne-over-EB + mid-redraw loop + bare Res tail. Re-spelled *)
(* to VALLEY shape; tail block has no string ops so lengths should go *)
(* exact modulo ADDR. Frame-neutral, no temps touched. *)
LoopMid:
  if Dirty <> 0 then goto LoopTop;
  D0BBD_MaskBuild(SavedA, SavedB);
  D0D8A_DrawText(H, G, F, E, PStr(Buf)^);
  S03F6_Bounds(E, F, MaxLen, 8);
  S0609_Drain(H, G);
LoopDone:
  PWords(Res)^[0] := Ord(KeyBuf[1]);
end;
{$F+}


procedure X132C_Alloc(var Pair: TPtrWords);
begin
  (* PORT P6.5: the target's `GetMem(P^, $0133)` through the ADDRESS of its own
     4-B pair (`mov di,0AD34`); the port writes the HAL arena's seg:ofs into the
     image pair instead of into an 8-B host pointer. *)
  HalPairAlloc(Pair, $0133);
end;
{$F+}


procedure S137F_Init(P: Pointer);
var
  Q: PS137FRec absolute P;
  Idx: Word;
begin
  Q^.Name := S137F_N30;
  for Idx := 1 to 12 do
  begin
    Q^.A[Idx] := 0;
    Q^.B[Idx] := S137F_C3;
    Q^.C[Idx] := S137F_N14;
  end;
end;

{$F+}


(* ================= E13 3771 colon 140B hiscore LOAD ================= *)

procedure D140B_HiLoad(Tbl: Pointer; Name: String);
(* Frame 184h, lret 8, Name far 6 Tbl far 0A *)
(* Locals str 100h file var retval 184h idx 182h *)
(* Fars 0ADC 0EEB Assign 0F19 Reset mode 1 1004 BlockRead 0F9A Close *)
(* plus 04A2 IO check twin, near 137F, BlockRead count 133h *)
(* Patch loop 12 rows row15 AX times 0F plus 70h equals 0Eh row4 plus 4Bh 03h *)
(* VALLEY params C-order Name last, Pascal reversed to match *)
var
  F: File;
  Idx, Ret: Word;
{$I-}
begin
(* LOOPFIX 2026-10-12: Pascal far-pointer call coaxes VALLEY 0E E8 *)
(* push-CS near-call shape, asm call emitted 9A far-direct instead. *)
(* Push-pair unchanged FF 76 0C FF 76 0A, seg then ofs of Tbl. *)
(* Single-statement lever, no temps, frame 184h holds. *)
(* PATCHFIX 2026-10-12: const OUTSIDE AddPtr, both rows applied *)
(* PBytes(AddPtr(Tbl,Idx*15))^[$70] and AddPtr(Tbl,Idx*4)^[$4B] *)
(* PREDICTED LES then 03 F8 then 81 C7 DI-add then 26 C6 45 disp8 *)
(* replaces CAND 05 imm AX-add plus 26 C6 05 bare, frame-neutral. *)
(* PATCHFIX 2026-10-12b: prediction FALSIFIED on CAND G4.EXE proc30 *)
(* 0xFA5 len 0xC7 vs VALLEY 0xB5 (+0x12 = 2 rows x +9). Disp DID land *)
(* (26 C6 45 70 0E at 0x103F, 26 C6 45 4B 03 at 0x105A) but the call *)
(* hides site ADD: TP emits FF76 FF76 50 E8 AddPtr + 89 C7 + 8E C2 *)
(* per row, NO LES (C4) NO 03 F8 anywhere. Const-inside folds to AX *)
(* (05 imm, len 0xB9). No Pascal ordering yields MUL,LES,03F8,disp8 *)
(* so rows are asm-pinned below, frame-neutral AX DI ES only. *)
  S137F_Init(Tbl);
  Assign(F, Name); Reset(F, 1);
  BlockRead(F, Tbl^, $133); Close(F); Ret := IOResult;
  for Idx := 1 to 12 do
  begin
    (* PORT P3.1b: the two db-pinned rows below are the target's own two byte
       stores, written out as real Pascal.  Its bytes are
       `B8 0F 00 F7 A6 xx xx` mov ax,15 / mul Idx / `C4 7E 0A` les di,Tbl /
       `03 F8` add di,ax / `26 C6 45 70 0E` then the same with 4*Idx / `+0x4B`
       and value 3 — i.e. `Tbl[15*Idx + 0x70] := 14` and `Tbl[4*Idx + 0x4B] := 3`.
       15*Idx+0x70 is C[Idx]'s String[14] LENGTH byte (C at 0x7F, stride 15) and
       4*Idx+0x4B is B[Idx]'s String[3] length byte (B at 0x4F, stride 4), so
       the loop re-declares the lengths of the strings the BlockRead above just
       loaded.  The `mov`/`mul` mnemonics in the pin were TP6 register
       allocation for a Word index into a Pointer; here it is the expression. *)
    PBytes(Tbl)^[Idx * 15 + $70] := $0E;    { C[Idx][0] }
    PBytes(Tbl)^[Idx * 4 + $4B]  := $03;    { B[Idx][0] }
  end;
end;
{$F+}

{$I+}

(* ================= E14 3771 colon 14C0 hiscore SAVE ================= *)

procedure D14C0_HiSave(Tbl: Pointer; Name: String);
(* Frame 182h, same preamble minus patch loop, lret 8 *)
(* Fars 0ADC 0EEB 0F22 Rewrite mode 1 100B BlockWrite 133h 0F9A 04A2 *)
(* VALLEY params C-order Name last, Pascal reversed to match *)
var
  F: File;
  Ret: Word;
{$I-}
begin
  Assign(F, Name); Rewrite(F, 1);
  BlockWrite(F, Tbl^, $133); Close(F); Ret := IOResult;
end;
{$F+}

{$I+}

(* ================= E15 3771 colon 1535 menu list renderer ================= *)

procedure D1535_MenuDraw(Tbl: Pointer; Y,X: Word);
(* Frame 102h, lret 8, X 6 Y 8 Tbl far 0A *)
(* Nears 0D8A x3 per row plus 026D tail plus 1F11 loader x13 path *)
(* Loop i 1 to 12 y1 i times 10 plus 28h offsets 70h 4Bh, X consts 06 15 19, tail 026D *)
(* VALLEY: I at minus 2 only, y1 transient AX, Tbl offsets inline, no Y1 P *)
(* VALLEY 0D8A arg order is D=Ymen C=Xmen Y=y1 X=const S=Tbloff *)
(* VALLEY 1F11 takes hi word at 1D first then lo word at 1B then imm 8 *)
(* VALLEY tail pushes Ymen then Xmen so source is Ptr Y X, Tmp uninit *)
(* VALLEY params C-order X last, Pascal reversed to match *)
(* LOOPFIX 2026-10-11: mul-first const-last same value to coax ADD DI *)
(* LOOPFIX 2026-10-11b: const-first mul-last, VALLEY adds const to DI *)
(* after LES, CAND folds const into AX before LES, keep DI-add shape *)
(* LOOPFIX 2026-10-11c: const-last Pascal I mul plus const, trailing *)
(* const applies at DI store time not in AX, predicts 81 C7 DI shape *)
(* DIADD 2026-10-12: CAND first-div +0x33 is site-1 table const *)
(* VALLEY B8 0F MUL then LES then 03 F8 then 81 C7 70 00 DI-add *)
(* CAND B8 0F MUL then 05 70 00 AX-add then LES, const folded early *)
(* Prior const-last inside index FAILED, TP folds before LES always *)
(* APPLIED single-site lever: const OUTSIDE AddPtr call, site-1 only *)
(* @PBytes(AddPtr(Tbl,I*15))^[$70], site-2 and loader untouched *)
(* predicts DI-add after LES of call result, frame-neutral, E15 open *)
(* SITE2FIX 2026-10-12: site-2 same treatment applied *)
(* @PBytes(AddPtr(Tbl,I*4))^[$4B], predicts 81 C7 4B DI-add *)
(* loader GetW pair and tail Ptr still open, frame 102h holds. *)
(* WORDFORM 2026-10-11: loader now single-call GetW word-form, applied *)
(* AddPtr verified present line 220, GetW line 228, PWords line 36 *)
(* STAGED double-call draft, not applied, 2 calls per word vs 1 now: *)
(* SWAP-HI: GetW(AddPtr(Tbl,I*4+$1B+2),0) for GetW(Tbl,I*4+$1D) *)
(* SWAP-LO: GetW(AddPtr(Tbl,I*4+$1B),0) for GetW(Tbl,I*4+$1B) *)
(* STAGED sharper one-call-plus-deref, not applied, deref type risk: *)
(* SWAP: PWords(AddPtr(Tbl,I*4+$1B))^[0] and +$1D twin, staged *)
(* STAGED table AddPtr form, not applied, call hides site ADD DI: *)
(* SWAP: @AddPtr(Tbl,I*15+$70)^ for @PBytes(Tbl)^[I*15+$70], staged *)
(* SWAP: @AddPtr(Tbl,I*4+$4B)^ for @PBytes(Tbl)^[I*4+$4B], staged *)
(* TAIL: Ptr(Y,X) accepted, intrinsic transparent push Ymen Xmen, *)
(* matches VALLEY FF76 push-mem, no asm pursued, no bytes changed *)
(* LOADERFIX 2026-10-12: GetW pair replaced by verbatim push-mem *)
(* site, P21 db-pin method, applied below, GetW staged forms kept *)
(* as history only, predicts 26 FF 75 1D then 26 FF 75 1B exact *)
(* plus 0E E8 call shape, loader divs collapse, frame 102h holds. *)
(* TAILFIX 2026-10-12: Ptr(Y,X) replaced by db-pinned push-mem *)
(* tail, P67 method, applied below, predicts FF 76 08 FF 76 06 *)
(* plus 0E E8, D026D far kept, E8 disp ADDR-masked, frame holds. *)
(* CANDVERIFY 2026-10-12: site-1 81 C7 70 at CAND proc+41 post-call *)
(* mov-di-ax mov-es-dx, site-2 81 C7 4B at CAND proc+74, both DI-add *)
(* present, residual delta is AddPtr call prologue vs LES inline. *)
(* SITE1FIX 2026-10-12b: site-1 asm-pinned (see body), predicts *)
(* first-div moves to site-2 (+0x4B-ish), len 0xD7 minus 9 to 0xCE. *)
(* STAGED site-2 verbatim mirror, APPLIED 2026-10-12c (see body), *)
(* one lever, saves 9 to 0xC5, first-div moves to Tmp-share. *)
(* TMPSHARE 2026-10-12d: mega-block APPLIED in body, VALLEY order *)
(* head (y1+19+Tmpptr) BEFORE loader, single Tmpptr shared, bare *)
(* 0E E8 second call on leftovers, CAND double-Tmpptr (+6) dropped. *)
(* pilot S1F11 near C2+000A pops 5 vs VALLEY CA+0006 pops 3 so *)
(* runtime stack drifts, bytes only. Site-2 SHL-SHL verified. *)
var
  I: Word;
  Tmp: String;
begin
  for I := 1 to 12 do
  begin
    (* PORT P3.1b: the target's four per-row blocks below are REAL PASCAL here.
       What the pins encoded, straight from its own bytes (DRV 0x154C..0x1533):

         site 1 (DRV+0x154C)  push Y, push X, ax := 0x0A*I + 0x28, push ax, push 6,
                              es:di := Tbl + 0x0F*I + 0x70, push es/di,
                              near-call 0x0D8A        -> C[I] at column 6
         site 2 (DRV+0x1575)  the same with push $15 -> B[I] at column $15
         site 3 (DRV+0x15A1)  the same with push $19, plus push ss:@Tmp,
                              es:[di+0x1D]/[di+0x1B] (the 32-bit A[I]) and push 8,
                              near-call 0x1F11 (the number formatter) whose result
                              Tmp the second call 0x0D8A then draws: A[I] formatted
                              at column $19
         tail  (DRV+0x15E4)   push Y, push X, near-call 0x026D = D026D_VgaInit

       Two facts the pins hid, both measured from the target's own bytes:

       (a) the record view is the SPEC'S OWN type: the immediates 0x70/0x4B are
           TS137FRec's C/B field strides (C: String[14], 15 B, at 0x7F; B:
           String[3], 4 B, at 0x4F) and `4*I + 0x1B` is A[I].
       (b) the Y:X pair is NOT a coordinate pair.  The target's only caller (main
           0x3D1E / 0x3DB1) pushes `[DS:AA04]` then `[DS:AA02]` - ScreenPtr's own
           two words - and D0D8A_DrawText's first two formals are the destination
           far pair (D = segment, C = offset; the convention S0C2D_DrawChar
           resolves with HalFarPtr).  So `push Y / push X` is the screen BUFFER
           pointer, which is also why the tail's `Ptr(Y, X)` is that same buffer
           handed to the plane uploader. *)
    D0D8A_DrawText(Y, X, I * 10 + $28, 6, PS137FRec(Tbl)^.C[I]);
    D0D8A_DrawText(Y, X, I * 10 + $28, $15, PS137FRec(Tbl)^.B[I]);
    Tmp := Drv1F11_ResFormat(PS137FRec(Tbl)^.A[I], 8);
    D0D8A_DrawText(Y, X, I * 10 + $28, $19, Tmp);
  end;
  (* the tail: the screen buffer far pair, handed to the plane uploader.  The
     target spells this `push Y / push X / near-call` = the TP6 `Ptr(Y, X)`
     intrinsic; the port's HalFarPtr(seg, ofs) is the same pair in the port's
     far-address model (hal_sdl), so the producer of those two words - main
     pushing ScreenPtr's halves - keeps its own convention. *)
  D026D_VgaInit(HalFarPtr(Y, X));
end;
{$F+}


(* ================= E16 3771 colon 1607 hiscore search insert ================= *)

procedure D1607_HiSearch(Tbl: Pointer; SHi: Integer; SLo: Word;
  Name: String; Y,X: Word);
(* Frame 406h, lret 10h, X 06 Y 08 Name far 0A SLo 0E SHi 10 Tbl far 12 14 *)
(* Fars 0AC2 0ADC 0B0E 0B4F string fam, nears 1535 redraw 0E78 prompt *)
(* plus 1962 install 19C0 remove 1A94 flush, strides row4 SHL SHL row15 MUL *)
(* Compares DX AX vs Tbl 4D 4B reject if le, scan 1 to 12 on 1D 1B *)
(* VALLEY frame 406h: S at 100 W word at 102 I at 104 J at 106 buf at 206 *)
(* plus downto temp bufs at 306 406, B is short string 253, no DoIns flag *)
(* VALLEY temp slot sits at 208 mid frame, TP drops it at frame bottom *)
(* shapes match, temp disp differs, frame total stays 406h either way *)
(* VALLEY table is descending, insert at first row with Tbl less than S *)
(* VALLEY shift is J 12 downto I plus 1, I equals 12 jumps direct to store *)
(* VALLEY 0E78 prompt takes local buf 206 plus word 102, F comp E const 6 *)
(* VALLEY params C-order X last, Pascal reversed to match *)
(* LESFIX 2026-10-12: CAND E16 first-div +0x0F is the PToS head *)
(* VALLEY C4 7E 0A LES Name then 06 57 push ES DI, 4 bytes total *)
(* CAND FF 76 0C FF 76 0A push-mem halves, Pointer cast materializes *)
(* APPLIED single lever: drop redundant Pointer cast, pass Name direct *)
(* predicts LES head, frame-neutral, deeper GetW divs staged below *)
(* HEADFIX 2026-10-12: Pascal PToS call still emits push-mem halves *)
(* so port E09-E11-E13 asm LES head verbatim, predicts C4 7E 0A *)
(* plus SS LEA buf plus 9A far-direct, frame 406h holds, one lever. *)
(* LOOPFIX 2026-10-11: SHi Word to Integer, VALLEY hi-cmps are signed *)
(* LOOPFIX: reject 8D43 jl plus 8D49 jg, scan 8D75 jl 8D7A jle need JL shape *)
(* LOOPFIX: SLo stays Word, VALLEY lo-cmps 8D4F ja 8D82 jb are unsigned *)
(* LOOPFIX: B C now referenced below so TP keeps them, frame stays 406h *)
(* LOOPFIX: B matches VALLEY short string 253, C matches temp buf slot *)
(* WORDFORM 2026-10-12: GetW-chains replaced by record word-mem *)
(* THiTbl Pad $1B plus Score[0..12] of Lo Word Hi Integer, applied *)
(* Score[12] folds to disp 4B 4D, Score[I] to I*4 plus disp 1B 1D *)
(* predicts 26 3B 55 4D 26 3B 45 4B cmp plus 26 8B mov pair *)
(* Hi Integer keeps signed jl-jg-jle, Lo Word keeps unsigned ja-jb *)
(* no calls, no new locals, frame 406h holds, E13 untouched. *)
(* WORDSTO 2026-10-12: DoStore plus shift scores 4x movb to 2x movw *)
(* via Score[I] Lo Hi field stores, applied, single-type lever. *)
(* LONGFIX 2026-10-12: reject/scan/shift/store unified to Longint *)
(* LS absolute SLo overlays SLo plus SHi, zero-cost frame-neutral, *)
(* params unchanged so lret 10h plus main call hold, THiTbl kept *)
(* for disp docs, PLHiTbl ScoreL drives codegen. Reject keeps S *)
(* left (LS greater ScoreL12) to park S in DX AX vs ES mem like *)
(* VALLEY 8B46 0E 8B56 10 26 3B55 4D. Scan flips Tbl left (ScoreLI *)
(* less LS) to park Tbl in DX AX vs S mem like VALLEY 26 8B45 1B *)
(* 26 8B55 1D 3B56 10. Shift plus DoStore become whole-Longint *)
(* assigns, predict single-LES CX BX movw pairs 26 8B4D 1B 26 8B5D *)
(* 1D then 26 894D 1B 26 895D 1D. Moves len3 plus len0E untouched. *)
(* CANDVERIFY 2026-10-12c on G4.EXE proc32 0x114F len 0x1D0 vs *)
(* VALLEY 0x26C (frame 406h HOLDS both): Longint-inline RISK CLOSED *)
(* no far-helper call, inline chains throughout. Reject CMP-mem *)
(* LANDED 26 3B55 4D plus 26 3B45 4B. Scan loads LANDED 26 8B45 1B *)
(* plus 26 8B55 1D plus 3B56 10. Shift movw LANDED 26 8B4D 1B plus *)
(* 26 8B5D 1D then 26 894D 1B plus 26 895D 1D CX-BX-parked. DoStore *)
(* LANDED 8B4E 0E CX plus 8B5E 10 BX (not AX DX) plus 26 894D 1B *)
(* plus 26 895D 1D. Reg prediction CX BX VERIFIED. *)
(* FIRSTDIV 2026-10-12c: reject hi-branch order is CURRENT first-div *)
(* VALLEY 7C jl then 7F jg vs CAND 7F jg then 7C jl at proc+0x30 *)
(* `not (LS greater)` spells jg-first. Re-spell to `LS less-equal` *)
(* below, predicts jl-first, frame-neutral, Guard 14 holds. *)
(* STAGED 0ADC len3 shift: CLOSED 2026-10-12 via ROW3FIX asm-pin *)
(* Pascal Strings-StrCopy PString shapes unprovable without build *)
(* so verbatim pin used, no Pascal spelling pursued, no thrash. *)
(* STAGED 0ADC len0E name shift: CLOSED 2026-10-12 via ROWEFIX pin *)
(* TEMPSLOT 2026-10-12c: VALLEY -208 vs CAND -406 CLOSED via *)
(* hand-asm J-loop (head plus dec-tail plus bottom-test, FDF8 *)
(* db-pinned, Pascal for deleted). Reorder-proof stands so asm *)
(* was the only lever, decls untouched. Claimed 08 FE forms *)
(* FALSIFIED against VALLEY 38D91 bytes, correct is F8 FD store *)
(* 89 86 plus 3B 86 cmp pair, loads are cmp not 8B mov. Frame *)
(* 406 to 404 predicted (sole TP temp gone, no keeper in scope), *)
(* prologue sub imm opens one div, build must confirm, filler *)
(* regrow deferred to coordinator. Len predicted neutral 44 44. *)
label
  DoStore, Done;   (* PORT P3.1b: `JTail`/`JBody` dropped - they existed only as
                      the db-pinned loop's jump displacements, which are real
                      Pascal `for J := ...` below now. *)
type
  (* PORT P9.2 (p71): `packed` is REQUIRED here, exactly as for TS137FRec at
     DRV.PAS:597 — the target's own immediates are byte-aligned (ScoreL[12] at
     0x4B, B[1] at 0x4F, C[1] at 0x7F).  Unpacked, FPC rounds the 27-byte Pad up
     to a 4-byte boundary and every ScoreL access lands ONE BYTE HIGH (MEASURED
     in the built binary: `cmp 0x4c(%r14),%r13d` for ScoreL[12] and
     `cmp 0x1c(%r14,%rax,4)` inside the scan, where the target's own operands
     are +0x4B / +0x1B) — so the insert wrote the score one byte high and
     `hival.dat` differed from the ORIGINAL's own file.  B/C were already right
     (their elements are byte-sized). *)
  TScoreW = record Lo: Word; Hi: Integer; end;
  THiTbl = packed record
    Pad: array[0..$1A] of Byte;
    Score: array[0..12] of TScoreW;
  end;
  PHiTbl = ^THiTbl;
  THiTblL = packed record
    Pad: array[0..$1A] of Byte;
    ScoreL: array[0..12] of Longint;
  end;
  PLHiTbl = ^THiTblL;
  (* p133: the 19 B TP6 string-constant pool at the target's DRV 0x15F4..0x1607
     (`03 20 20 20` String[3] '   ' at 0x15F4, `0E` + 14 blanks String[14] at
     0x15F8) is emitted by THIS proc, because the tail statements below are real
     Pascal referencing those constants; a db-pinned tail suppresses it (p131
     measured TPC Error 160 for an asm `offset <untyped string const>`).
     THiNames is the record view the target's own immediates prove: B at +0x4F
     stride 4 => `81 C7 4B 00`, C at +0x7F stride 15 => `81 C7 70 00`. *)
  THiNames = record
    Pad: array[0..$4E] of Byte;
    B: array[1..12] of String[3];
    C: array[1..12] of String[14];
  end;
  PHiNames = ^THiNames;
var
  W, I, J: Integer;
  A: String;
  (* PORT P9.2 (p71): was `LS: Longint absolute SLo`, the decomper's own
     matching-decomp lever (TP6 keeps a function's 16-bit params adjacent, so
     the overlay IS the (SLo, SHi) pair there).  FPC spills them to unrelated
     slots instead -- MEASURED on this build: `mov %si,0x410(%rsp)` (= SHi) and
     `mov %dx,(%rsp)` (= SLo) -- so the absolute view read an UNRELATED stack
     word as the score's high half, and that word follows the process's ASLR:
     the routine was NONDETERMINISTIC.  MEASURED CONSEQUENCE (5 runs of
     `keys_hival_save.txt`, identical binary + script): 3 runs took the
     `LS <= ScoreL[12]` guard and inserted NOTHING (`hival.dat` = the untouched
     default table) while 2 inserted a score of 0x3A000100/other garbage, and
     the two variants ALSO differed in video page 1 (the printed table).  The
     pair is composed explicitly below, which is the target's own semantics. *)
  LS: Longint;
  (* p133 DELETED (p132 PART 2, probe-measured): B: array[0..253] of Byte,
     C: array[0..255] of Byte and Lim: Word.  The target's frame 0x406 is
     S(256) + W,I,J(6) + A(256) + the COMPILER's own two 256 B string temps
     (concat result, then Copy result) = 1030 exactly; declaring a destination
     produces a THREE-slot / 0x506 frame (probe PU132A = refuted shape). *)
begin
  LS := Longint(SLo) or (Longint(SHi) shl 16);   { PORT P9.2 (p71): the (SLo,SHi)
     pair as the target's own 32-bit value - see the local's note above }
  if LS <= PLHiTbl(Tbl)^.ScoreL[12] then Exit;
  for I := 1 to 12 do
    if PLHiTbl(Tbl)^.ScoreL[I] < LS then
    begin
      if I = 12 then goto DoStore;
      (* PORT P3.1b: the J-loop below is REAL PASCAL.  The target's own bytes
         (DRV 0x1681..0x1737) are TP6's codegen for `for J := 12 downto I + 1`:
         the I+1 bound temp (`8B 86 FC FE / 40 / 89 86 F8 FD`), the `12 >= bound`
         entry guard, `J := 12` (`89 86 FA FE`, AX = $0C), the body - a 32-bit
         ScoreL[J] := ScoreL[J-1] load/store pair, plus the two StringCopy row
         shifts p133/p136 already restored - then the `dec J` tail and the
         `J = bound` bottom test.  The decomp pinned it because TPC would not
         place the bound temp at the target's own mid-frame slot (-0x208); that
         is a 16-bit temp-allocation artefact with no meaning in the port, so the
         loop is written out and the `JTail`/`JBody` labels it referenced stay
         declared (the source diff shows them) unused. *)
      for J := 12 downto I + 1 do
      begin
        PLHiTbl(Tbl)^.ScoreL[J] := PLHiTbl(Tbl)^.ScoreL[J - 1];
        PHiNames(Tbl)^.B[J] := PHiNames(Tbl)^.B[J - 1];
        PHiNames(Tbl)^.C[J] := PHiNames(Tbl)^.C[J - 1];
      end;
    DoStore:
      PLHiTbl(Tbl)^.ScoreL[I] := LS;
  (* SWAPFIX 2026-10-12f: tail moved INSIDE if-body (VALLEY paradigm). *)
  (* Mid 12B (EB0A + CMP I,12 + JE + JMP, CAND C+0x14C) was the for-test *)
  (* sitting mid-proc (loop ended at mid end;). VALLEY has 0B there. *)
  (* Loop now ends at proc end so test + goto re-emit at END (12B at *)
  (* VALLEY V+0x25A). Head if I = 12 KEPT (VALLEY V+0x70 matches it). *)
  (* Moved tail 270B identical; net -12 +12 = 0, len stays 620. *)
  (* p133 TAILFIX REPLACED (p132 probe PU132B/E = MASKED PASS, mnemonic
     stream IDENTICAL 58/58): the db-pinned tail is real Pascal.  `Copy(S + '   ',
     1, 3)` emits the Concat (0B4F) against the String[3] pool entry, Copy (0B0E)
     with the two immediates 1/3, and the StringCopy (0ADC) into B[I] whose
     String[3] capacity supplies the final len 3; `C[I] := <14 blanks>` emits the
     StringCopy against the String[14] pool entry with len 0x0E.  The two 256 B
     slots at -0x306/-0x406 are the compiler's temps (concat, then Copy result). *)
  PHiNames(Tbl)^.B[I] := Copy(Name + '   ', 1, 3);
  PHiNames(Tbl)^.C[I] := '              ';

  D1535_MenuDraw(Tbl, Y, X);
  (* p133 BUFFFIX REPLACED: `A := <14 blanks>` is the second reference to the
     String[14] pool entry (StringCopy 0ADC with len 0xFF = full String assign,
     the target's own 0x17D2 site). *)
  A := '              ';

  if KbdFlag = 0 then
    D0E78_EditField(Y, X, I * 10 + $28, 6, @A, @W)
  else
  begin
(* 0EPUSH 2026-10-12e: VALLEY else-branch calls kbd stubs with 0E E8 *)
(* push-CS plus near call far-shape, 4B each, but CAND stubs are near *)
(* so TPC emits bare E8, 3B each: 3 missing 0E is len 617 vs 620. *)
(* db-pin 0E before mnemonic call per E15 S1F11 precedent, D0E78 kept *)
(* Pascal since already 0E E8 exact. Frame-neutral, Lim keeper stays. *)
    (* p120 CLASS FIX: these three were asm `db $0E` plus `call <farproc>`
       pins.  An asm call to a FAR proc emits the 5-byte 9A form, so the pin
       came out 6 B where the target has 4 B (`0E E8` = push CS plus NEAR
       call, TP6 same-segment far-call form).  Probe PU122U (p120) measured
       that a Pascal call to an interface-declared same-unit proc emits
       exactly `0E E8 <rel>` with the displacement COMPILED, so the three
       asm pins are deleted and the calls go back to Pascal. *)
    Drv1A94_WaitNoKey;
    Drv19C0_KbdRemove;
    D0E78_EditField(Y, X, I * 10 + $28, 6, @A, @W);
    Drv1962_KbdInstall;
  end;
  (* STOREFIX 2026-10-12: verbatim asm-pin APPLIED, tail method *)
  (* VALLEY 8F50 buf to Tbl row: SS -206 src, I MUL 0F LES *)
  (* 03F8 81C7 70 dst, push 0E, 0ADC, CAND missed this site *)
  (* mul I mem-form per E15 precedent, 03F8 81C7 call db-pinned *)
  (* no Pascal temps, frame 406h holds, last stmt pre-exit *)
  (* p136 RELOCFIX: site C, same class - the db-pinned far call suppressed the
     MZ fixup; the real statement regenerates the target's own 11 B head plus
     the relocated 5-byte call. *)
  PHiNames(Tbl)^.C[I] := A;
      goto Done;
    end;
Done:
end;
{$F+}


(* ---------------- driver entries 17-32 ---------------- *)

{$F+}
function Drv1873_BoundsTest(P: Pointer; wHi, wLo: Word): Boolean;
type
  (* PORT P3.1b: the pair the target keeps in DX:AX (and in the record) — the
     same two-word overlay shape D1607_HiSearch's own `TScoreW` uses. *)
  TScorePair = record Lo, Hi: Word; end;
  PLongs = ^Longint;
var
  W: TScorePair;
begin
  (* TRACED 3771:1873 len $38, frame 2, lret 8 *)
  (* signed DX vs ES DI+$4D then AX vs ES DI+$4B, caller at main+$3D6C *)
  (* frame 2 is result Boolean at BP-1 plus pad, no separate B local: *)
  (* VALLEY stores C6 46 FF 01/00 directly to result then 8A 46 FF to AL *)
  (* pilot old B at BP-2 plus assign copy cost +8 (len 64 vs 56); fixed *)
  (* to write result directly so stores hit FF and compiler epilogue emits *)
  (* the single 8A 46 FF; branch is jbe fallthrough to True (76 06), not *)
  (* ja plus jmp (77 02 EB 06) which cost +2 and flipped jl target *)
  (* RESULT STORE FIX 2026-10-11: function-name form mov Byte Ptr *)
  (* Drv1873_BoundsTest,imm misassembles to CS absolute 2E C6 06 6 bytes *)
  (* per build, costing plus 4 total len 60 vs 56 with jmp EB 06 and jl *)
  (* jbe each plus 2; db form emits VALLEY C6 46 FF 4 bytes so jmp is *)
  (* EB 04 and jl jbe match image EXACT, len $38 restored, epilogue kept *)
  (* PARAM ORDER image-first: P at BP+$0A, wHi at BP+8, wLo at BP+6 *)
  (* mov order AX DX LES matches image 8B 46 06 8B 56 08 C4 7E 0A *)
  (* RESULT STORE is db C6 46 FF so bytes hit BP-1 EXACT: Pascal function *)
  (* name store emits CS override 2E C6 06 (+1 per store, len 60 vs 56); *)
  (* db keeps 4-byte C6 46 FF form plus epilogue 8A 46 FF, see ground *)
  (* PORT P3.1b: the block above is a COMPARISON, so it is real Pascal.  The
     target's own bytes are `8B 46 06 / 8B 56 08 / C4 7E 0A` (AX := wLo,
     DX := wHi, ES:DI := P) then `26 3B 55 4D` cmp dx,es:[di+0x4D] `7F 08` jg /
     `7C 0C` jl / `26 3B 45 4B` cmp ax,es:[di+0x4B] `76 06` jbe — i.e. a SIGNED
     32-bit comparison of the (wHi:wLo) pair against the record's own Longint at
     [P+0x4B]: signed high word first, and the UNSIGNED low word only when the
     high words are equal, which is exactly how a two's-complement 32-bit `>`
     works out.  The pin existed because TP6 stores a Boolean function result
     through a CS override (`2E C6 06`) where the target's layout has the bp-1
     form (`C6 46 FF`); a port has no such coupling.
     [P+0x4B] is TS137FRec's A[12] / PLHiTbl's ScoreL[12] (A: array[1..12] of
     Longint at 0x1F), so this is "is this score greater than the 12th one" —
     the same record D1607_HiSearch indexes; main's own caller (0x3D6C) passes
     DS:0xA9C4, the DGROUP hi-score table. *)
  W.Lo := wLo; W.Hi := wHi;
  Drv1873_BoundsTest := PLongs(@W)^ > PLongs(@PBytes(P)^[$4B])^;
end;
{$F-}


{$F-}
procedure Drv18AB_StructInit;
begin
  (* TRACED 3771:18AB len 41, near C3, frame 0, no params *)
  (* targets are 132C fam and 137F fam, resolve UNCERTAIN, see preds *)
  (* near directive attempts C3, far fallback is CB delta 1 at end *)
  (* STUB-CLASS 2026-10-11: valley 0E E8 push-CS manual-far to same-seg *)
  (* far targets; candidate 9A-vs-0E-E8 shape rides the forwards round *)
  (* (true-target resolve or stub placement), assessed, no edit here *)
  (* PORT P4.2: the allocation target is the PORT'S HOST POINTER, not @HiscoreOfs.
     MEASURED (gdb, 2026-10-15 p22): with @HiscoreOfs the write lands in the 4-B pair
     the target's `mov ds:[0xAD34]` pair-view used, `HiscoreP` -- the pointer five
     VALLEY call sites actually pass (MenuDraw/BoundsTest/HiSearch/HiSave/HiLoad) --
     stays NIL, and the next statement's very first string assignment (`S137F_Init`'s
     `Q^.Name := S137F_N30`, source `DRV$_Ld20` at 0x471870) takes an EAccessViolation
     inside SYSTEM.Move at tick 27 -- the exact tick the port used to stop at.
     The target's own mechanism is unchanged in the port: one allocation, read back
     through the name the next call uses.  PORT P6.5: the pair IS the target's own
     now -- `X132C_Alloc(HiscorePair)` writes the HAL arena's seg:ofs into the
     IMAGE bytes at 0xAD34/36 and `HiscorePtr` is the host view derived from them,
     so the six VALLEY call sites pass what the target passed (a real far pair
     resolved by HalFarPtr). *)
  X132C_Alloc(HiscorePair);
  HiscorePtr := HalFarPtr(HiscorePair.S, HiscorePair.O);
  (* p128: the target's 0x18AB calls the REAL 0x137F here, not a stub. *)
  S137F_Init(HiscorePtr);
end;
{$F+}


{$F+}
procedure KbdISR;
(* p133: `interrupt` replaces `assembler` (p132 PART 3).  The target's DRV
   0x18CC proc is a TP6 interrupt procedure: the compiler emits the 8 pushes,
   `push bp/mov bp,sp/sub sp,2`, then a RELOCATED DGROUP load (`b8 <DGROUP>
   8e d8`, immediate carries the target's own reloc at 0x18DB - ours has none
   today) and NO trailing far return, so the proc is 121 B, not 122 (the only
   delta was the `cb` TPC appends after our source's own `iret`).  Probe PU132C
   measured the exact prologue/epilogue incl. the relocated load; PU132D
   (`interrupt; assembler;`) drops the `cb` but emits no prologue = refuted.
   The 8 hand-written pushes, the pop tail, `iret` and the explicit
   `mov ax,DSImgBase / mov ds,ax` are therefore DELETED (the compiler owns
   them); the temp byte is the declared `B` (allocated at bp-1, the target's own
   `88 46 ff`). *)
var B: Byte;
begin
  (* PORT P3.2: this was the INT 9 handler's asm block.  The MACHINE half is now
     the HAL and the game half stays verbatim:
       * HalKbdRead = `in al,$60`: one 8042 output byte per key event - a MAKE
         code (< $80) or a BREAK code (the scancode or $80);
       * HalKbdAck  = the target's tail (`in al,$61` / `or $80` / `out $61` /
         `and $7F` / `out $61`, then `mov al,$20` / `out $20` = the PIC EOI).
     The two latch writes are the target's own rule: a make code sets
     KeyHeld[B] := 1 AND KeyLatch[B] := 1; a break code clears ONLY
     KeyHeld[B - $80] (this ISR never clears a latch - Drv1945_ClearLatchBuf is
     the only clearer in the whole image).
     `interrupt` is dropped (p133 added it to match the TPC codegen): the port
     installs this routine through the HAL's own hook, Drv1962_KbdInstall ->
     HalKbdInstall, so a compiler-generated interrupt frame has no owner.  The
     declared temp `B` stays - it is the target's bp-1 slot (`88 46 ff`). *)
  if not HalKbdRead(B) then Exit;
  if B > $7F then
    KeyHeld[B - $80] := 0
  else
  begin
    KeyHeld[B] := 1;
    KeyLatch[B] := 1;
  end;
  HalKbdAck;
end;
{$F+}


procedure Drv1945_ClearLatchBuf;
begin
  (* TRACED 3771:1945 len 29, frame 0, lret 0, clears 256 bytes at AE38 *)
  FillChar(KeyLatch, LatchLen, 0);
end;
{$F+}


procedure Drv1962_KbdInstall;
var I: Word;
begin
  (* TRACED 3771:1962 len 94, frame 2, lret 0 *)
  (* guard AF38 equals 1 exits, else clears 128 bytes each at AD38 AE38 *)
  (* then GetVec INT 09 to AF50 and SetVec INT 09 to CS colon 18CC *)
  if KbdFlag = 1 then Exit;
  for I := 0 to $7F do
  begin
    KeyHeld[I] := 0;
    KeyLatch[I] := 0;
  end;
  (* PORT P3.2: the target's `GetIntVec(9,OldKbdVec) / SetIntVec(9,@KbdISR)`.
     The port has no BIOS vector table: the HAL owns the hook (HalKbdInstall)
     and calls it once per pending 8042 byte, which is where the IRQ was.  The
     saved-vector word pair (DS:AF50) cannot hold a BIOS address in the port, so
     it stays 0 - a classified divergence (the class's reason is in docs/DGROUP_MASK.tsv, `oldvec`).
     PORT P6.5: the slot is the target's own 4-B pair in the IMAGE now (pinned,
     masked with that same reason); the port writes the target's own "nothing
     saved" value, 0. *)
  OldKbdVec[0] := 0;
  OldKbdVec[1] := 0;
  HalKbdInstall(THalKbdHook(@KbdISR));   { P3.7: the one @procvar form -Mtp AND -Mobjfpc both accept }
  KbdFlag := 1;
end;
{$F+}


procedure Drv19C0_KbdRemove;
begin
  (* TRACED 3771:19C0 len 42, frame 0, lret 0 *)
  (* guard AF38 equals 0 exits, else restores INT 09 from AF52 colon AF50 *)
  if KbdFlag = 0 then Exit;
  HalKbdRemove;               { PORT P3.2 = SetIntVec(9, OldKbdVec): keys
                                belong to the BIOS-buffer path again }
  KbdFlag := 0;
end;
{$F+}


function Drv19EA_KeyHeldOrLatched(Idx: Word): Word;
begin
  (* TRACED 3771:19EA len 61, frame 2, lret 2 *)
  (* game keeps sum in AX DX, OR AX AX test, word result at BP-2, no sum slot *)
  (* frame 2 is result only, True is C7 46 FE 01 00, False is 31 C0 89 46 FE *)
  (* pilot returns Word 0 1, caller Ord keeps Boolean semantics, ADDR type *)
  (* EMIT ORDER 2026-10-11: valley loads Held (AD38) first to DX then Latch *)
  (* (AE38) to AX; TPC evaluates right operand first so Held+Latch emitted *)
  (* Latch-first (div+0x13 order swap, same len/frame); swapped commutative *)
  (* add keeps semantics, emit order now Held-first, masks pending re-run *)
  if (KeyLatch[Idx] + KeyHeld[Idx]) <> 0 then
    Drv19EA_KeyHeldOrLatched := 1
  else
    Drv19EA_KeyHeldOrLatched := 0;
end;
{$F+}


function Drv1A27_KeyHeld(Idx: Word): Word;
begin
  (* TRACED 3771:1A27 len 35, frame 2, lret 2, main poller *)
  (* frame 2 is result only, no T slot, byte widen in AX then word store *)
  (* valley is mov al plus xor ah ah plus one word store 89 46 FE and reload *)
  Drv1A27_KeyHeld := KeyHeld[Idx];
end;
{$F+}


procedure Drv1A4A_WaitRelease(Idx: Word);
begin
  (* TRACED 3771:1A4A len 26, frame 0, lret 2, wait for release, no timeout *)
  (* valley is direct memory cmp 80 BD plus jne plus jmp, no AL load *)
  (* VALLEY mov di is INSIDE loop (8B 7E 06 then 80 BD then 75 02 EB F4): *)
  (* loop top is mov di, so jmp disp is F4 (-12) not F7 (-9); pilot old *)
  (* hoisted mov outside loop (EB F7), fixed to reload di each spin *)
  (* PORT P3.2: `@Loop: mov di,Idx / cmp Byte Ptr KeyHeld[di],1 / jne @Done /
     jmp @Loop` - the loop top RELOADS KeyHeld[Idx] every pass (that is why the
     target's `mov di,Idx` sits INSIDE the loop).  Its exit is another agent
     clearing that byte - the INT 9 ISR on a break code - so the port's loop
     SERVICES the machine instead of spinning: HalIdle polls SDL, runs the
     installed keyboard hook and advances the clock. *)
  while KeyHeld[Idx] = 1 do HalIdle;
end;
{$F+}


procedure Drv1A64_WaitAnyKey;
var I: Word;
begin
  (* TRACED 3771:1A64 len 48, frame 2, lret 0, wait for any key, restart *)
  (* valley uses incw FF 46 FE and cmpb 80 BD plus je fallthrough shape *)
  (* PORT P3.2: `@Restart: I := 0 / @Incr: inc I / @Scan: if KeyHeld[I] = 0
     then @Cont else @Done / @Cont: if I <> $7F then @Incr else @Restart`.
     The scan starts at I = 0 and covers 0..$7F (the first pass reads KeyHeld[0]
     before any INC); a full pass with no key held restarts it, forever.
     PORT P5.0 FIX: the scan is ONE BURST PER TICK, not one byte per tick.  The
     target's WHOLE 128-byte scan is `mov al,KeyHeld[di] / add Sum,ax / cmp
     I,$7F / jne` ~ 1,000 cycles ~ 55 us - 1000x SHORTER than the 18.2065 Hz
     tick it has to notice a key within, so on the real machine the loop
     re-scans thousands of times per tick while the key state only changes at
     the ISR.  The p11 form (HalIdle inside the byte walk) made one scan cost
     127 TICKS and turned the predicate into `was any key held at some point in
     the last 127 samples` - a DIFFERENT test, and MEASURED to PHASE-LOCK
     against a scripted press train: the scan samples byte I at tick T+I, a
     train pressing byte $0F every 8 ticks is sampled by byte $0F at ticks
     == (T+15) mod 8 - and 8 DIVIDES the 128-byte scan, so that phase is IDENTICAL
     on every pass.  Result: the port sat in THIS wait for the whole 2400-tick
     P5.0 play script (gdb backtrace P70_MainLoop -> DRV1A64_WAITANYKEY at
     TickCnt=251, LOG p37) while the ORIGINAL - whose asm loop is decoupled from
     the tick - walked the level.  Same predicate, one tick per BURST. *)
  while True do
  begin
    I := 0;
    while (I <= $7F) and (KeyHeld[I] = 0) do Inc(I);   { one instant: the asm burst }
    if I <= $7F then Exit;             { KeyHeld[I] <> 0: the target's @Done }
    HalIdle;                           { the clock runs BETWEEN bursts }
  end;
end;
{$F+}


procedure Drv1A94_WaitNoKey;
var Sum, I: Word;
begin
  (* TRACED 3771:1A94 len 63, frame 4, lret 0, wait for no key, flush *)
  (* valley uses incw for I and add 01 46 FE for Sum, cmpw jne shape *)
  (* VALLEY init is xor mov Sum xor mov I (31 C0 89 46 FE 31 C0 89 46 FC) *)
  (* pilot old single-xor saved 2 bytes (len 55 vs 61); restored second xor *)
  (* VALLEY tail is cmp Sum jne +2 jmp +2 jmp Restart (75 02 EB 02 EB D5) *)
  (* not direct jne Restart (75 DB); trampoline added via @MustRestart *)
  (* PORT P3.2: `@Restart: Sum := 0 / I := 0 / @Incr: inc I / @Loop: Sum +=
     KeyHeld[I] / if I <> $7F then @Incr / if Sum <> 0 then @Restart`.  The INC
     comes FIRST, so the sum covers KeyHeld[1..$7F] and never KeyHeld[0], and
     the loop only finishes when no key is held at all.
     PORT P5.0 FIX (see Drv1A64_WaitAnyKey above for the measurement): ONE BURST
     PER TICK.  The target's whole 128-byte sum is ~1,000 cycles, 1000x shorter
     than the tick it must notice a release within, so the real loop re-sums
     thousands of times per tick; the p11 form (HalIdle inside the byte walk)
     made one sum take 127 ticks and re-defined the predicate as `no key was
     held at ANY of the last 127 samples`.  The sum range, the INC order and the
     exit condition are unchanged - only the tick placement is. *)
  while True do
  begin
    Sum := 0;
    for I := 1 to $7F do Sum := Sum + KeyHeld[I];   { one instant: the asm burst }
    if Sum = 0 then Exit;
    HalIdle;                                        { the clock runs BETWEEN bursts }
  end;
end;
{$F+}


procedure Drv1AD3_LineReader(var Dest: String);
(* p134: the target's outer scan loop is a far conditional GOTO, not a
   repeat..until (probe PU134 V5: 287 B == the target's 287 B, 110/110 insns,
   mnemonic stream IDENTICAL; a plain `until FoundIdx <> 0` emits a 6 B
   `cmp; je <rel8 back>` where the target has `cmp; je +0x61` + an out-of-line
   `jmp rel16` trampoline).  The three key reads are KeyAscii[..] (DS:0x9A8),
   the operand the target's own bytes carry, not KeyMap[..] (DS:0xADB8). *)
label
  Retry, Done;
var
  LoopI, FoundIdx: Word;
  KeyCh: Byte;
begin
  if KbdFlag = 1 then
  begin
  Retry:
    FoundIdx := 0;
    LoopI := 0;
      (* PORT P3.2: the target's 2-byte `EB 03` jump over its own loop-init
         shape.  Pascal set FoundIdx and LoopI just above and the port's
         `repeat` below IS the target's own outer scan loop, so this pin has
         nothing left to coax: DELETED. *)
      repeat
        Inc(LoopI);
        if (KeyHeld[LoopI] <> 0) and (KeyAscii[LoopI] <> 0) then
          FoundIdx := LoopI;
      until LoopI = $7F;
    if FoundIdx <> 0 then
    begin
      if KeyAscii[FoundIdx] = 1 then
      begin
        Dest := ''#$00 + Chr(Lo(FoundIdx));
      end
      else
      begin
        Dest := Chr(KeyAscii[FoundIdx]);
      end;
      goto Done;
    end;
    goto Retry;
  end
  else
  begin
    KeyCh := HalBiosKeyRead;   { PORT P3.2: `mov ah,7 / int $21` = the BIOS
                                 keyboard buffer (0040:001E) - where DOS's own
                                 INT 9 handler puts keys while the game's own
                                 handler is REMOVED (KbdFlag = 0) }
    Dest := Chr(KeyCh);
    if KeyCh <> 0 then Exit;
    KeyCh := HalBiosKeyRead;   { PORT P3.2: the second read: the scancode
                                 byte of an EXTENDED key (AL came back 0) }
    Dest := Dest + Chr(KeyCh);
  end;
Done: ;
end;
{$F+}


(* PORT P3.2: the second sound engine's two data reads, as the target's own
   addressing has them:
     `mov ax,SndIdx / shl ax,1 / les di,SndBuf / add di,ax / mov al,es:[di-1]`
   reads the SndBuf far segment at the 16-BIT offset (SndBuf + SndIdx*2) - 1 /
   - 2 (DI wraps inside the segment; ES never carries), and
     `mov di,SndA / shl di,1 / mov ax,Word Ptr FreqTab[di]`
   is a WORD read of the game's own FreqTab at index SndA (the zero-extended
   byte the other load produced). *)
function SndBufByte(off: Word): Byte;
begin
  SndBufByte := HalFarPtr(SndBufW.S, off)^;   { P3.7: Result is -Mobjfpc only; the target's own form }
end;

function SndFreqTab(i: Word): Word;
begin
  SndFreqTab := PWords(@FreqTab[0])^[i];   { P3.7: same }
end;

procedure TimerISR;
(* p135: `interrupt` (was `assembler`) - probe PU135 proc A measured the
   trailing CB TPC appends to an assembler proc that already ends in IRET;
   proc B measured the compiler's own interrupt prologue (8 pushes, push bp/
   mov bp,sp/sub sp,2, RELOCATED `mov ax,<DGROUP>`/mov ds,ax) and epilogue
   (`89 EC 5D 07 1F 5F 5E 5A 59 5B 58 CF`) with no trailing byte, i.e. the
   target's own 0x1BF2..0x1BFA + 0x1C00..0x1C05 + 0x1E18..0x1E24 shape.
   The 8 pushes, the DS load, the pop tail and the `iret` are therefore
   DELETED (the compiler owns them) and the temp byte is the declared `Tmp`
   (allocated at bp-1, the target's own `88 46 FF`).
   Two conditional jumps that the assembler had to invert (+3 B each) now use
   the target's shared landing pad `@ExitA` (target 0x1CAB `74 76`, 0x1D1D
   `7E 04`, 0x1D23 `E9 F2 00`), and the seven r,r/m encodings the target's
   Pascal codegen used are db-pinned. *)
  (* PORT P3.2/P3.3: this was the INT 1C handler's 554-byte asm block.  Two
     things live in it and both are now explicit:
       * the CHAIN (`pushf / call OldTVec`) is HalTickChain: the old INT 1C
         vector's work, i.e. the BIOS's own per-tick handler, which the port's
         machine model counts (nothing in the game reads what it does);
       * the SPEAKER ENGINE's ports are HalPitWrite/HalSpeakerPortRead/Write -
         the port keeps the target's own register roles, `out $43` = $B6 (8253
         channel 2, mode 3, lo then hi), `out $42` twice = the divisor, and port
         $61 bits 0/1 = the gate (`or 3` on, `and $FC` off).
     Everything else is the target's own arithmetic, label for label:
       @CountDn  Dec(SndLen); Dec(SndDl); and the `jg` on SndDl is SIGNED
                 (`cmp SndDl,0 / jg`), so the slope step runs on SndDl <= 0;
                 the step is `SndFreq := low word of (SndFreq +
                 sign-extended SndSlope)` (`cwd` + 32-bit add, only AX stored);
       @LenCk    SndLen = 1 (after the DEC) silences the speaker and zeroes
                 SndLen AND SndGate;
       @Voice2a/@Voice2b  the second engine, whose `les di,SndBuf` reads go
                 through SndBufByte (the far pair + the target's own 16-bit
                 offset arithmetic: DI wraps inside the segment, ES never
                 carries);
       @PitchB   the `cwd`/`cmp dx,bx`/`cmp ax,cx` pair is a SIGNED compare of
                 SndA against the unsigned SndDiv, so a SndA >= $8000 is never
                 "equal" - kept as `(SndA < $8000) and (SndA = SndDiv)`.
     MEASURED, and it explains the whole engine: SndOn2 is NEVER set to 1
     anywhere in the image (Drv1EBD_SoundStop2 only clears it; SndBuf/SndIdx/
     SndLim/SndRep are never written either), so the second engine is dead code
     in the original.  It is ported anyway - the target has it, and the vector
     test drives it by setting the game's own variables. *)
label
  Voice2b, FetchA, DecA, StopA, StopB, ExitA, FetchB, PitchB, ProgB, SoundB,
  DecB, Tail;
begin
  (* NOTE: the target's own labels are used verbatim except its @Exit, which is
     `Tail` here - `Exit` is an FPC intrinsic and cannot be a label. *)
  HalTickChain;                        { pushf / call OldTVec }
  Inc(TickCnt);
  if SndLen = 0 then goto Voice2b;

  (* ---- engine 1: the voice Drv1E96_SoundSet programs (SndLen/SndFreq/
     SndSlope/SndDur) ---- *)
  if SndDiv <> SndFreq then            { target @Voice1: `cmp ax,SndFreq / je @GateCk` }
  begin
    HalPitWrite($43, $B6);
    HalPitWrite($42, Lo(SndFreq));     { target: `A0 74 AF` = byte at DS:AF74 }
    HalPitWrite($42, Hi(SndFreq));     { target: `A0 75 AF` }
    SndDiv := SndFreq;
  end;
  (* target @GateCk *)
  if SndGate = 0 then
  begin
    HalSpeakerPortWrite(HalSpeakerPortRead or 3);
    SndGate := 1;
    SndDl := SndDur;
  end;
  (* target @CountDn *)
  Dec(SndLen);
  Dec(SndDl);
  if SmallInt(SndDl) <= 0 then         { `cmp SndDl,0 / jg @LenCk` = SIGNED }
  begin
    SndFreq := Word(LongInt(SndFreq) + LongInt(SmallInt(SndSlope)));
    SndDl := SndDur;
  end;
  (* target @LenCk *)
  if SndLen = 1 then
  begin
    HalSpeakerPortWrite(HalSpeakerPortRead and $FC);
    SndLen := 0;
    SndGate := 0;
  end;
  (* target @Voice2a: engine 1 fell through into engine 2 *)
  if SndOn2 = 0 then goto ExitA;
  if SndB <> 0 then goto DecA;
  Inc(SndIdx);
  if SmallInt(SndIdx) <= SmallInt(SndLim) then goto FetchA;   { `jle` = SIGNED }
  if SndRep <> 0 then Dec(SndRep);
  if SndRep = 0 then goto StopA;
  SndIdx := 1;
  goto FetchA;
StopA:
  SndOn2 := 0;
  goto Tail;
FetchA:
  SndB := SndBufByte(Word(SndBufW.O + SndIdx * 2 - 1));
  SndA := SndFreqTab(SndBufByte(Word(SndBufW.O + SndIdx * 2 - 2)));
DecA:
  if SmallInt(SndB) > 0 then Dec(SndB);      { `cmp SndB,0 / jle @ExitA` }
ExitA:
  goto Tail;

Voice2b:
  (* ---- SndLen was 0 at entry: engine 2 only, and it owns the speaker ---- *)
  if SndOn2 = 0 then goto Tail;
  if SndB <> 0 then goto PitchB;
  Inc(SndIdx);
  if SmallInt(SndIdx) <= SmallInt(SndLim) then goto FetchB;
  if SndRep <> 0 then Dec(SndRep);
  if SndRep = 0 then goto StopB;
  SndIdx := 1;
  goto FetchB;
StopB:
  SndOn2 := 0;
  HalSpeakerPortWrite(HalSpeakerPortRead and $FC);
  SndDiv := 0;
  goto Tail;
FetchB:
  SndB := SndBufByte(Word(SndBufW.O + SndIdx * 2 - 1));
  SndA := SndFreqTab(SndBufByte(Word(SndBufW.O + SndIdx * 2 - 2)));
PitchB:
  (* `mov ax,SndDiv / xor dx,dx / mov cx,ax / mov bx,dx / mov ax,SndA / cwd /
     cmp dx,bx / jne @ProgB / cmp ax,cx / je @DecB` *)
  if (SndA < $8000) and (SndA = SndDiv) then goto DecB;
ProgB:
  if SndA <> 0 then goto SoundB;
  HalSpeakerPortWrite(HalSpeakerPortRead and $FC);
  SndDiv := 0;
  goto DecB;
SoundB:
  HalSpeakerPortWrite(HalSpeakerPortRead or 3);
  HalPitWrite($43, $B6);
  HalPitWrite($42, Lo(SndA));          { target: `A0 5E AF` = byte at DS:AF5E }
  HalPitWrite($42, Hi(SndA));          { target: `A0 5F AF` }
  SndDiv := SndA;
DecB:
  if SmallInt(SndB) > 0 then Dec(SndB);
Tail:
end;
{$F-}


{$F-}
procedure Drv1E24_TimerInstall;
var Rsv: Word;
begin
  (* TRACED 3771:1E24 len 62, near C3, frame 2, no params *)
  (* clears AF72 AF70 AF62, GetVec INT 1C to AF54, SetVec INT 1C to CS 1BF2 *)
  (* near directive attempts C3, far fallback is CB delta 1 at end *)
  (* STUB-CLASS 2026-10-11: valley 9A inter-seg to 397D vector services, *)
  (* candidate 0E E8 intra-unit to X stubs by construction (boundary *)
  (* fiction, ADDR); unfixable in-unit, assessed, no edit here *)
  SndLen := 0;
  SndGate := 0;
  SndOn2 := 0;
  (* PORT P3.2: the target's `GetIntVec($1C,OldTVec) / SetIntVec($1C,@TimerISR)`.
     Same rule as INT 9: the HAL owns the hook and fires it once per BIOS tick;
     the saved vector (DS:AF54) is a BIOS address in the oracle and stays 0 here
     (classified divergence, docs/DGROUP_MASK.tsv class `oldvec`).  PORT P6.5: same
     treatment as OldKbdVec -- the pair is the target's own slot in the image,
     masked with the `oldvec` reason, and the port writes 0. *)
  OldTVec[0] := 0;
  OldTVec[1] := 0;
  HalTimerInstall(THalTickHook(@TimerISR));   { P3.7: same }
end;
{$F-}


procedure Drv1E62_TimerRemove;
var Rsv: Word;
begin
  (* TRACED 3771:1E62 len 52, near C3, frame 2, no params *)
  (* restores INT 1C from AF56 colon AF54, then speaker off AND FC *)
  (* SPEAKER SHAPE 2026-10-11: valley threads AL via BP-1 temp (88 46 FF *)
  (* 8A 46 FF 24 FC 88 46 FF 8A 46 FF E6 61, len 52); pilot old direct *)
  (* in and out (E4 61 24 FC E6 61, len 39, div+0x13) omits temp movs; *)
  (* use Byte Ptr BP-1 (high byte of Rsv word, frame stays 2) to match *)
  (* near directive attempts C3, far fallback is CB delta 1 at end *)
  (* STUB-CLASS 2026-10-11: XSetVec 0E E8 intra-unit vs valley 9A to *)
  (* 397D, boundary fiction ADDR, assessed, no edit here *)
  (* PORT P3.2 = SetIntVec($1C, OldTVec), plus the speaker-off below *)
  (* PORT P3.2/P3.3: the target restores the saved INT 1C vector here and then
     silences the speaker through port $61 (`in al,$61 / and $FC / out $61`,
     the byte held in the target's own bp-1 temp).  The port's vector is the
     HAL's hook and the speaker is HalSpeakerPortRead/Write. *)
  HalTimerRemove;
  HalSpeakerPortWrite(HalSpeakerPortRead and $FC);
end;
{$F+}


procedure Drv1E96_SoundSet(P12, P10, P8, P6: Word);
begin
  (* TRACED 3771:1E96 len 39, frame 0, lret 8, voice setter for 1BFA *)
  (* note INC AX after load of P12, so AF72 is P12 plus 1, units UNCERTAIN *)
  (* PARAM ORDER image-first: P12 at BP+$0C, P10 at BP+$0A, P8 at BP+8 *)
  (* P6 at BP+6, assign order P12 P10 P8 P6 matches image load order *)
  SndLen := P12 + 1;
  SndFreq := P10;
  SndSlope := P8;
  SndDur := P6;
end;
{$F+}


procedure Drv1EBD_SoundStop2;
begin
  (* TRACED 3771:1EBD len 17, frame 0, far lret 0, AF62 is 0, second engine stop *)
  SndOn2 := 0;
end;
{$F+}


procedure Drv1ECE_TickReset;
begin
  (* TRACED 3771:1ECE len 17, frame 0, far lret 0, AF3A is 0, 6 far callers *)
  TickCnt := 0;
end;
{$F+}


procedure Drv1EDF_WaitTicks(Hi, Lo: Word);
begin
  (* TRACED 3771:1EDF len 50, frame 0, far lret 4, 3 far callers *)
  (* DX is zeroed so compare is 32 bit DX colon AX vs Hi colon Lo *)
  (* Hi not 0 exits at once, callers pass Hi 0, scale is INT 1C ticks *)
  (* PARAM ORDER image-first: Hi at BP+8, Lo at BP+6, bytes 3B 56 08 *)
  (* plus 3B 46 06 EXACT after reorder, loop shape verbatim *)
  (* VALLEY jl falls through to loop via trampoline (7C 07 to EB ED), not *)
  (* direct to Done: jl Below means still-waiting so continue, jg means done *)
  (* pilot old jl @Done exited early (logic bug, 7C 09 vs 7C 07); fixed to *)
  (* jl @LoopJmp where @LoopJmp labels the jmp @Loop trampoline, giving *)
  (* 7C 07 7F 07 3B 46 06 73 02 EB ED EXACT *)
  (* PORT P3.2: `@Loop: mov ax,TickCnt / xor dx,dx / cmp dx,Hi / jl @LoopJmp /
     jg @Done / cmp ax,Lo / jae @Done / @LoopJmp: jmp @Loop`.  DX:AX = (0,
     TickCnt) is compared with Hi:Lo - the HIGH words signed (`jl`/`jg`) and the
     low one unsigned (`jae`) - so with the target's own callers (Hi = 0, bytes
     `3B 56 08 / 3B 46 06`) the test is `while TickCnt < Lo`, and a non-zero Hi
     means "wait forever" rather than "leave at once".  The port keeps both
     halves of that. *)
  repeat
    if (Hi and $8000) <> 0 then Exit;           { signed Hi < 0 -> `jg @Done` }
    if (Hi = 0) and (TickCnt >= Lo) then Exit;  { `cmp ax,Lo / jae @Done` }
    HalIdle;                                    { the clock runs while waiting }
  until False;
end;
{$F+}


function Drv1F11_ResFormat(L: Longint; P6: Integer): String;
var
  LocBuf: String[255];
  W: Integer;
begin
  (* TRACED 3771:1F11 len 170, frame $202, far lret 6, 13 far callers *)
  (* ANOMALY: lret 6 is 3 words, but body reads ES DI at BP+$0C as dest *)
  (* pilot keeps lret 6 EXACT and reaches dest via F11Dest hook, dest is *)
  (* caller local threading, same family as H00A1 and H0492, threading *)
  (* offsets are ADDR, do not add dest as formal param, would read CA 0A *)
  (* frame $202 is 514 decimal: LocBuf 256 plus Copy temp 256 plus W 2; *)
  (* AuxBuf and Lim deleted 2026-10-11r2 (were 254 plus 2), stale 770 *)
  (* minus 256 is 514; Copy dest is LocBuf direct, single temp kept *)
  (* PARAM ORDER image-first P10 at BP+$0A P8 at BP+8 P6 at BP+6 kept *)
  (* STR LONGMUL 2026-10-11: valley pushes P10 P8 direct as longint hi *)
  (* lo with zero computation, pilot LongInt mul emits LongMul call *)
  (* (div+0x5), no Pascal idiom composes longint from words without *)
  (* arithmetic, absolute over params illegal, open documented *)
  (* LONGINT SIG 2026-10-11 FULL TRACE: valley Str pushes BP+$0A then *)
  (* BP+8 then BP+6 then dest LocBuf, that is longint hi lo plus width *)
  (* with no computation, so true signature is L Longint at BP+8 plus *)
  (* W word at BP+6 (6 bytes lret 6 EXACT); word-typed callers still *)
  (* compile via implicit word to longint conversion, coordinator owns *)
  (* caller-side conversion shapes; dest at BP+$0C threading unchanged *)
  (* FRAME LAYOUT 2026-10-11r2: LocBuf at BP-100 (256), W at BP-102, *)
  (* Copy temp fills BP-202 up (256); old AuxBuf-at-BP-202 reading was *)
  (* the temp misidentified as a var, corrected per playbook hidden-temp *)
  (* rule (Copy ADDS temp, Str does not) plus stale 770 proof *)
  (* SEED CS 2026-10-11: valley Copy src is CS 1F00 len 16 spaces (push *)
  (* cs), pilot old Seed16 global pushed DS and materialized a hidden *)
  (* 256 temp (frame 770 vs 514); 16 space literal pushes CS and writes *)
  (* direct to LocBuf (temp is the single 256), rebuild confirms *)
  (* LOOP 2026-10-11r3 FULL TRACE: valley is FOR W 1 to P6, not while: *)
  (* bound temp store 8B 46 06 89 86 FC FE (P6 to BP-104, dead Copy temp *)
  (* top) then B8 01 00 3B 9E FC FE 7F (ax 1 cmp bound jg end) then W at *)
  (* BP-102 store, jmp test, bottom cmp bound jne inc; while emitted C7 *)
  (* 86 FE FE direct W assign with no bound copy (div+0x58 8B vs C7); for *)
  (* reuses dead Copy temp for bound plus W so frame stays $202 EXACT *)
  (* W Integer keeps valley upfront jg signed (Word would be ja); *)
  (* P6 2026-10-11 Integer not Word: Integer vs Integer is word cmp jg *)
  (* (Word P6 promoted to long cwd-cmp-jl-jg-ja, +10 len 180 vs 170); *)
  (* lret stays 6 (Longint 4 plus Integer 2), offsets BP+8 BP+6 unchanged, *)
  (* Str Copy width Integer safe for small widths, callers pass 0 *)
  (* Copy dest is LocBuf direct (temp is the only 256), Str via 0E6F *)
  (* R4 2026-10-11 FRESH: for kept fr $202 but div +0x58 persists 8B vs C7, *)
  (* len 170 vs 165 (minus 5); valley head is 8B 46 06 89 86 FC FE B8 01 *)
  (* 00 3B 86 FC FE while build head is C7 86 FE FE 01 00 8B 86 FE FE *)
  (* 3B 46 06; TPC for-to-param reads BP+6 direct each test, valley copies *)
  (* P6 once to bound temp at BP-104 (dead Copy temp top) then tests temp; *)
  (* bound is compiler temp not a decl local so no frame cost either way; *)
  (* no asm-free idiom known to force the bound copy under this TPC while *)
  (* keeping $202; M-probe owned by coordinator (P6 plus 0, Succ Pred, db *)
  (* pin of 8B 46 06 89 86 FC FE); OPEN, for form kept as frame guard *)
  Str(L:P6, LocBuf);
  if Length(LocBuf) <> P6 then
    LocBuf := Copy('                ', 1, P6);
  for W := 1 to P6 do
    if LocBuf[W] = ' ' then LocBuf[W] := '0';
  (* Pilot staging hook: match build re-threads dest at BP+$0C as formal *)
  (* param shape, pilot stores through a global hook so the unit compiles *)
  (* 2026-10-12 FUNCTION-FIX: 1F11-far RETURNS String (P10/P66/P76/P14/P17/ *)
  (* P70 expression sites need function: s:=F, 'x'+F, P16(...,F)). Proc   *)
  (* hook retired; function-result assign writes hidden result at BP+$0C *)
  (* (same 5-push dest+Longint+width, same CA 0006, same $202 frame).     *)
  (* F11Dest decl kept for DS stability (unused). Off 1F11/seg 3771 kept *)
  (* by same decl order; Pascal+asm far calls emit TRUE 9A (not 0E E8).  *)
  Drv1F11_ResFormat := LocBuf;
end;
{$F+}


{$F+}
procedure Drv1FBB_Shutdown;
begin
  (* TRACED 3771:1FBB len 83, far CB, frame 0, lret 0 *)
  (* F-REGION FIX 2026-10-11: was under F minus with 1E24 1E62 (near C3), *)
  (* but valley ret is far CB so needs F plus; interface links far anyway, *)
  (* intent now matches ret class, forwards plan unchanged *)
  (* MOVED after 1E62 to match declaration/ranges order g5[20]: 1F11 *)
  (* 200E 206E 18AB ISRs 1E24 1E62 1FBB helpers; was before 200E causing *)
  (* +1 positional shift and helper cascade; body unchanged *)
  (* saves at AF76 AF78, hooks at 0A86, conditional restores, mode AF7A *)
  (* FLAGS-BYTE 2026-10-11: S06FF Flags is Byte so 0 pushes B0 00 EXACT; *)
  (* Word gave 31 C0 div at +0x1E; SavMode Byte to X021A Byte is A0 shape *)
  (* FRESH r5 C23 len84 vs V len83 fr0: B0 00 CONFIRMED both sides; *)
  (* plus 1 is E8 5E FE valley near (1E62) vs 0E E8 build far, *)
  (* forwards plan, no body edit *)
  (* 1EBD-GATE 2026-10-12 FRESH: valley jne 75 23 lands +0x42 (1EBD *)
  (* call start, 1EBD unconditional; build was 75 27 landing +0x46 *)
  (* (1E62) with 1EBD gated; 1EBD moved out of block above, disp *)
  (* predicts 23 with len staying 83, rebuild decides; 1E62 plain E8 *)
  (* both sides CONFIRMED (forwards LANDED); S06FF push-order swap *)
  (* (mem mem imm vs imm mem mem, 11B both) FIXED 2026-10-12: decl *)
  (* Flags-first to Dst-first plus call args swapped, predicts Dst *)
  (* Dst Flags order per VALLEY 06FF Flags-at-6 Dst-at-8, rebuild decides *)
  ExitProc := ExitProcSave;   (* PORT P6.5: the port's own ExitProc slot (FPC's
     ExitProc is a host procedure pointer, not the target's 4-B far word); the
     IMAGE slot SavVec stays the target's own zero and is COMPARED. *)
  if KbdFlag = 1 then
  begin
    D06FF_PlaneFill(ScreenWS, 0);
    D026D_VgaInit(ScreenPtr);
    Drv1A94_WaitNoKey;
    Drv19C0_KbdRemove;
  end;
  Drv1EBD_SoundStop2;
  Drv1E62_TimerRemove;
  X021A_SetMode(SavMode);
end;
{$F+}


procedure Drv200E_Init;
begin
  (* TRACED 3771:200E len 96, frame 0, far lret 0, DRIVER INIT, 1 caller *)
  (* not a bitmap painter, no palette file text plane work inline *)
  (* MODE-BYTE 2026-10-11: X021A takes Byte so $0D pushes B0 0D EXACT; *)
  (* Word gave B8 0D 00 div at +0x18; SavMode stays Byte, lret 2 kept *)
  (* FRESH r5 C16 len99 vs V len96 fr0: B0 0D CONFIRMED both sides; *)
  (* plus 3 is 3x 0E far prefix (E8 AC ED, E8 54 F8, E8 BD FD valley *)
  (* near vs 0E E8 build far), forwards plan, no body edit *)
  (* R6 2026-10-11 FRESH post-forwards: C16 len97 vs V len96 fr0, *)
  (* 18AB plus 1E24 now near E8 CONVERTED, X0E00 0E E8 residual plus *)
  (* 1 remains; X0E00 moved impl-only forward above, predicts len96 *)
  (* MATCH, body untouched, rebuild decides *)
  KbdFlag := 0;
  X01F4_GetMode(@SavMode);
  X021A_SetMode($0D);
  ExitProcSave := ExitProc;   (* PORT P6.5: see Drv1FBB_Shutdown *)
  ExitProc := @Drv1FBB_Shutdown;
  X022F_HeapAlloc(@ScreenWS);   (* PORT P6.5: the target's own `mov di,0xAA02` --
                                   the ADDRESS of the 4-B pair the game passes to
                                   its own blitters; the pair is written by the
                                   HAL arena and ScreenPtr is derived from it. *)
  ScreenPtrLoad;
  X0E00_Stage2;
  Drv18AB_StructInit;
  X03E5_Zero;
  DspPage := 0;
  Drv1962_KbdInstall;
  Drv1E24_TimerInstall;
  TickCnt := 0;
end;


begin
end.
