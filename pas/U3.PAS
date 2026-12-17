unit U3;
{$S+,X+,I+}
{$F+}
{ U3 bank segment: target U3:0000 len 0x7d30 = 36 B pointer thunk + 12 B body-init
  + 32000 B payload (a BINOBJ external CODE segment appended after the unit code,
  p70 mechanism); the thunk materialises @U3Data. }
interface
function U3_DataPtr: Pointer;
implementation
{$L U3OBJ.OBJ}
procedure U3Data; external;
function U3_DataPtr: Pointer;
{ VALLEY U3:0000 len 36 frame 4 far CB StackCheck; returns DX:AX = U3:0030. }
begin
  U3_DataPtr := @U3Data;
end;
begin end.
