{ A small function that takes the address of its own Result (@Result), called from another
  routine, stops the compiler:
    register promotion: address taken of promoted register
  Copying through a local variable compiles (see GetPointerOk). }
program address_of_result;
function c_malloc(Size: UInt64): Pointer; external name 'malloc';
procedure c_free(Memory: Pointer); external name 'free';
function c_memcpy(Target, Source: Pointer; Count: UInt64): Pointer; external name 'memcpy';
function GetPointer(Table: Pointer; Index: Int): Pointer;
begin
  Result := nil;
  c_memcpy(@Result, Pointer(UInt64(Table) + UInt64(Index * 8)), 8);
end;
function GetPointerOk(Table: Pointer; Index: Int): Pointer;
var
  Slot: Pointer;
begin
  Slot := nil;
  c_memcpy(@Slot, Pointer(UInt64(Table) + UInt64(Index * 8)), 8);
  Result := Slot;
end;
type
  TThing = class
  public
    constructor Create(Count: Int);
  end;
constructor TThing.Create(Count: Int);
var
  Table: Pointer;
  Index: Int;
begin
  inherited Create();
  Table := c_malloc(UInt64(Count * 8));
  for Index := 0 to Count - 1 do
    c_free(GetPointer(Table, Index));
  c_free(Table);
end;
begin
  TThing.Create(0);
  WriteLn('compiled');
end.
