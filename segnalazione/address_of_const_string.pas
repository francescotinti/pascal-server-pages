{ Taking the address of a byte of a "const" string parameter (@Data[Offset]) releases the string
  one time too many when the string has another owner: the owner is left with freed memory.
  Usage: ./address_of_const_string 1      (works)
         ./address_of_const_string 3      (crashes or corrupts memory later)
  Workaround: Pointer(Data) instead of @Data[0]. }
program address_of_const_string;
uses SysUtils, StrUtils;
type
  TKeeper = class
  public
    Data: string;
  end;
function Build(Count: Int): string;
var
  Builder: TStringBuilder;
  Index: Int;
begin
  Builder := TStringBuilder.Create();
  for Index := 1 to Count do
    Builder.AppendByte(97);
  Result := Builder.ToString();
end;
procedure Touch(const Data: string; Offset: Int);
var
  Where: Pointer;
begin
  Where := @Data[Offset];
  if Where = nil then
    WriteLn('nil');
end;
var
  Owner: string;
  Keeper: TKeeper;
  Step: Int;
begin
  Owner := Build(5000);
  Keeper := TKeeper.Create();
  Keeper.Data := Owner;
  for Step := 1 to StrToIntDef(ParamStr(1), 1) do
    Touch(Keeper.Data, 0);
  WriteLn('length after: ', Length(Owner), ' ', Length(Keeper.Data));
  for Step := 1 to 2000 do
    Owner := Owner + Build(100);
  WriteLn('end ', Length(Owner));
end.
