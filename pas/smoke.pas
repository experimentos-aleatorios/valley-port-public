program smoke;
{ Proves the Pascal path end-to-end: FPC + hand-written SDL2 bindings + the EGA
  plane model. Draws the SAME test pattern as the C skeleton (src/main.c) and
  prints the FNV-1a hash of the 320x200 index frame, so the two independent
  implementations of the video model must agree.

  Expected: C skeleton printed fb=4577d779 for this pattern.
  Run:  fpc -Mobjfpc -Fupas pas/smoke.pas -o/tmp/vp_smoke && /tmp/vp_smoke
}
{$mode objfpc}{$H+}
uses SysUtils, hal_sdl;

function Fnv1a(p: PByte; n: LongInt): LongWord;
var i: LongInt; h: LongWord;
begin
  h := 2166136261;
  for i := 0 to n - 1 do
  begin
    h := h xor LongWord(p[i]);
    h := h * 16777619;
  end;
  Result := h;
end;

procedure DrawTestPattern;
var x, y, c, i: LongInt;
begin
  HalVideoClear(0);
  for x := 0 to HAL_VW - 1 do
  begin
    c := (x * 16) div HAL_VW;
    for y := 20 to 59 do HalVideoSetPixel(x, y, Byte(c));
  end;
  for i := 0 to HAL_VH - 1 do HalVideoSetPixel(i mod HAL_VW, i, 15);
  for x := 40 to 279 do
  begin
    HalVideoSetPixel(x, 120, 12);
    HalVideoSetPixel(x, 180, 12);
  end;
  for y := 120 to 180 do
  begin
    HalVideoSetPixel(40, y, 12);
    HalVideoSetPixel(279, y, 12);
  end;
end;

var
  frames, f: LongInt;
  scan: Byte;
begin
  frames := 60;
  if ParamCount >= 1 then frames := StrToIntDef(ParamStr(1), 60);

  if HalVideoInit('Dot Valley (valley-port, pascal)', 3) <> 0 then
  begin
    writeln('ERROR: HalVideoInit failed'); Halt(1);
  end;
  HalInputInit;
  HalTimerInit;
  HalAudioInit;

  DrawTestPattern;
  HalVideoPresent;
  writeln('frame 0 fb=', LowerCase(IntToHex(Fnv1a(HalFrameBuffer, HAL_VW * HAL_VH), 8)));

  f := 0;
  while True do
  begin
    HalInputPoll;
    if HalInputQuit then Break;
    DrawTestPattern;
    HalVideoPresent;
    HalTimerWaitFrame;
    Inc(f);
    if (frames > 0) and (f >= frames) then Break;
    if HalInputGet(scan) then ; { drain, as the real game's KbdISR will }
  end;

  writeln('valley: ran ', f, ' frame(s), ticks=', HalTimerTicks,
          ', fb=', LowerCase(IntToHex(Fnv1a(HalFrameBuffer, HAL_VW * HAL_VH), 8)));

  HalAudioShutdown;
  HalVideoShutdown;
end.
