unit U2;
{$S+,X+,I+}
{$F+}
{ U2 bank segment: target U2:0000 len 0x7d30 = 36 B pointer thunk + 12 B body-init
  + 32000 B payload (a BINOBJ external CODE segment appended after the unit code,
  p70 mechanism); the thunk materialises @U2Data. }
interface
function U2_DataPtr: Pointer;
implementation
{$L U2OBJ.OBJ}
procedure U2Data; external;
function U2_DataPtr: Pointer;
{ VALLEY U2:0000 len 36 frame 4 far CB StackCheck; returns DX:AX = U2:0030. }
begin
  U2_DataPtr := @U2Data;
end;
begin end.
