unit U5;
{$S+,X+,I+}
{$F+}
{ U5 bank segment: target U5:0000 len 0x7d30 = 36 B pointer thunk + 12 B body-init
  + 32000 B payload (a BINOBJ external CODE segment appended after the unit code,
  p70 mechanism); the thunk materialises @U5Data. }
interface
function U5_DataPtr: Pointer;
implementation
{$L U5OBJ.OBJ}
procedure U5Data; external;
function U5_DataPtr: Pointer;
{ VALLEY U5:0000 len 36 frame 4 far CB StackCheck; returns DX:AX = U5:0030. }
begin
  U5_DataPtr := @U5Data;
end;
begin end.
