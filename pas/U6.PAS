unit U6;
{$S+,X+,I+}
{$F+}
{ U6 bank segment: target U6:0000 len 0x95f0 = 36 B pointer thunk + 12 B body-init
  + 38336 B payload (a BINOBJ external CODE segment appended after the unit code,
  p70 mechanism); the thunk materialises @U6Data. }
interface
type
  TU6Spr16 = record W, H: Byte; Pix: array[0..127] of Byte; end;
  TU6Banner = record W, H: Byte; Pix: array[0..6399] of Byte; end;
  TU6Icon19 = record W, H: Byte; Pix: array[0..227] of Byte; end;
function U6_DataPtr: Pointer;
implementation
{$L U6OBJ.OBJ}
procedure U6Data; external;
function U6_DataPtr: Pointer;
{ VALLEY U6:0000 len 36 frame 4 far CB StackCheck; returns DX:AX = U6:0030. }
begin
  U6_DataPtr := @U6Data;
end;
begin end.
