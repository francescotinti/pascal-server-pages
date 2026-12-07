unit pspmemlimit;

{ Tetto di memoria per thread, attivo solo mentre gira uno script.

  Avvolge il gestore di memoria di FPC e conta, per thread, i byte allocati fra PspMemLimitBegin e
  PspMemLimitEnd. Un'allocazione che supererebbe il tetto solleva EPspMemoryLimit. Fuori da quella
  finestra costa un confronto per chiamata.

  Va messa per prima nella clausola uses del programma (dopo cthreads). }

{$mode objfpc}{$H+}

interface

uses
  SysUtils;

type
  EPspMemoryLimit = class(Exception);

procedure PspMemLimitBegin(ALimit: PtrInt);
procedure PspMemLimitEnd;
{ Vero se, dall'ultimo Begin di questo thread, un'allocazione è stata rifiutata. }
function PspMemLimitExceeded: Boolean;
function PspMemLimitUsed: PtrInt;

implementation

threadvar
  Limit: PtrInt;
  Used: PtrInt;
  Exceeded: Boolean;

var
  Old: TMemoryManager;

procedure Refuse;
var
  Saved: PtrInt;
  E: EPspMemoryLimit;
begin
  Exceeded := True;
  { l'eccezione stessa va allocata: il tetto si sospende solo per crearla }
  Saved := Limit;
  Limit := 0;
  E := EPspMemoryLimit.Create('tetto di memoria superato');
  Limit := Saved;
  raise E;
end;

function LimGetMem(Size: PtrUInt): Pointer;
begin
  if Limit > 0 then
  begin
    if Used + PtrInt(Size) > Limit then
      Refuse;
    Result := Old.GetMem(Size);
    if Result <> nil then
      Inc(Used, Old.MemSize(Result));
  end
  else
    Result := Old.GetMem(Size);
end;

function LimAllocMem(Size: PtrUInt): Pointer;
begin
  if Limit > 0 then
  begin
    if Used + PtrInt(Size) > Limit then
      Refuse;
    Result := Old.AllocMem(Size);
    if Result <> nil then
      Inc(Used, Old.MemSize(Result));
  end
  else
    Result := Old.AllocMem(Size);
end;

function LimFreeMem(P: Pointer): PtrUInt;
begin
  if (Limit > 0) and (P <> nil) then
    Dec(Used, Old.MemSize(P));
  Result := Old.FreeMem(P);
end;

function LimFreeMemSize(P: Pointer; Size: PtrUInt): PtrUInt;
begin
  if (Limit > 0) and (P <> nil) then
    Dec(Used, Old.MemSize(P));
  Result := Old.FreeMemSize(P, Size);
end;

function LimReAllocMem(var P: Pointer; Size: PtrUInt): Pointer;
var
  OldSize: PtrInt;
begin
  if Limit > 0 then
  begin
    if P <> nil then
      OldSize := Old.MemSize(P)
    else
      OldSize := 0;
    if (PtrInt(Size) > OldSize) and (Used - OldSize + PtrInt(Size) > Limit) then
      Refuse;
    Result := Old.ReAllocMem(P, Size);
    Dec(Used, OldSize);
    if Result <> nil then
      Inc(Used, Old.MemSize(Result));
  end
  else
    Result := Old.ReAllocMem(P, Size);
end;

procedure PspMemLimitBegin(ALimit: PtrInt);
begin
  Used := 0;
  Exceeded := False;
  Limit := ALimit;
end;

procedure PspMemLimitEnd;
begin
  Limit := 0;
end;

function PspMemLimitExceeded: Boolean;
begin
  Result := Exceeded;
end;

function PspMemLimitUsed: PtrInt;
begin
  Result := Used;
end;

var
  Wrapped: TMemoryManager;

initialization
  GetMemoryManager(Old);
  Wrapped := Old;
  Wrapped.GetMem := @LimGetMem;
  Wrapped.AllocMem := @LimAllocMem;
  Wrapped.FreeMem := @LimFreeMem;
  Wrapped.FreeMemSize := @LimFreeMemSize;
  Wrapped.ReAllocMem := @LimReAllocMem;
  SetMemoryManager(Wrapped);
end.
