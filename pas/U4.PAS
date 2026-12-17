unit U4;
{$S+,X+,I+}
{$F+}
{ U4 bank segment: target U4:0000 len 0x8030 = 36 B pointer thunk + 12 B body-init
  + 32768 B payload (a BINOBJ external CODE segment appended after the unit code,
  p70 mechanism); the thunk materialises @U4Data. }
interface
type
  TU4Bank = array[0..31,0..1023] of Byte;
function U4_DataPtr: Pointer;
implementation
{$L U4OBJ.OBJ}
procedure U4Data; external;
function U4_DataPtr: Pointer;
{ VALLEY U4:0000 len 36 frame 4 far CB StackCheck; returns DX:AX = U4:0030. }
begin
  U4_DataPtr := @U4Data;
end;
begin end.
