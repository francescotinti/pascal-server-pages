{ Le opzioni del server: quelle della riga di comando, precedute da quelle del file indicato con
  --config (le prime vincono, perché chi le legge prende l'ultima). Stesse regole e stessi
  messaggi della versione per Free Pascal (src/pspserve.pas).

  Il file è un .ini: la sezione [psp] ha le stesse voci della riga di comando senza i due
  trattini ("port = 8080" diventa "--port=8080"; "dev = 1" diventa "--dev", "dev = 0" nulla);
  la sezione [db] ha una riga "nome = file o indirizzo" per base di dati. Una riga che comincia
  con ; è un commento. }
unit pspconfig;

interface

uses
  SysUtils, StrUtils, Generics.Collections;

{ Le opzioni raccolte, nell'ordine in cui valgono. Solleva un'eccezione se un file di
  configurazione manca o contiene qualcosa che non va. }
function PspCollectArgs: TList<String>;
{ Le opzioni di un file di configurazione, aggiunte ad Args come argomenti. }
procedure PspReadConfig(const FileName: string; Args: TList<String>);
{ Il valore di --nome=valore (l'ultimo); Default se non c'è. }
function PspArgValue(Args: TList<String>; const Name, Default: string): string;
{ Vero se c'è --nome. }
function PspArgFlag(Args: TList<String>; const Name: string): Boolean;
{ Il nome di un argomento: "--port=8080" e "--dev" danno "port" e "dev"; '' se non comincia
  con due trattini. }
function PspArgName(const Argument: string): string;
{ Vero per le opzioni senza valore. }
function PspIsFlagName(const Name: string): Boolean;
{ Vero se l'indirizzo di una base di dati ha una parola d'ordine dopo il nome dell'utente
  (postgres://utente:parola@…). }
function PspUrlHasPassword(const Target: string): Boolean;

implementation

uses
  IO.Files, psppaths, pspdb;

const
  FlagNames: array[0..6] of string = ('dev', 'quiet', 'trust-proxy', 'help', 'no-migrate', 'migrate-status', 'compress');

function PspIsFlagName(const Name: string): Boolean;
var
  Index: Int;
begin
  Result := False;
  for Index := 0 to High(FlagNames) do
    if FlagNames[Index] = Name then
      Result := True;
end;

function PspArgName(const Argument: string): string;
var
  Equal: Int;
begin
  Result := '';
  if not StartsStr('--', Argument) then
    Exit;
  Equal := Pos('=', Argument);
  if Equal < 0 then
    Result := Copy(Argument, 2, Length(Argument) - 2)
  else
    Result := Copy(Argument, 2, Equal - 2);
end;

function PspArgValue(Args: TList<String>; const Name, Default: string): string;
var
  Index: Int;
  Prefix: string;
begin
  Result := Default;
  Prefix := '--' + Name + '=';
  for Index := 0 to Args.Count - 1 do
    if StartsStr(Prefix, Args[Index]) then
      Result := Copy(Args[Index], Length(Prefix), Length(Args[Index]) - Length(Prefix));
end;

function PspArgFlag(Args: TList<String>; const Name: string): Boolean;
var
  Index: Int;
begin
  Result := False;
  for Index := 0 to Args.Count - 1 do
    if Args[Index] = '--' + Name then
      Result := True;
end;

function PspUrlHasPassword(const Target: string): Boolean;
var
  Start, At, Position: Int;
begin
  Result := False;
  Start := Pos('://', Target);
  if Start < 0 then
    Exit;
  Start := Start + 3;
  At := -1;
  for Position := Start to Length(Target) - 1 do
    if Target[Position] = Ord('@') then
      At := Position;
  for Position := Start to At - 1 do
    if Target[Position] = Ord(':') then
      Result := True;
end;

{ Vero se dopo i due punti c'è davvero qualcosa. }
function PasswordIsNotEmpty(const Target: string): Boolean;
var
  Start, At, Position, Colon: Int;
begin
  Result := False;
  Start := Pos('://', Target);
  if Start < 0 then
    Exit;
  Start := Start + 3;
  At := -1;
  for Position := Start to Length(Target) - 1 do
    if Target[Position] = Ord('@') then
      At := Position;
  Colon := -1;
  for Position := Start to At - 1 do
    if (Target[Position] = Ord(':')) and (Colon < 0) then
      Colon := Position;
  Result := (Colon >= 0) and (At > Colon + 1);
end;

{ Le righe del file, senza spazi attorno. }
function TrimmedLines(const Text: string): TList<String>;
var
  Start, Position: Int;
begin
  Result := TList<String>.Create();
  Start := 0;
  for Position := 0 to Length(Text) - 1 do
    if Text[Position] = 10 then
    begin
      Result.Add(Trim(Copy(Text, Start, Position - Start)));
      Start := Position + 1;
    end;
  if Start < Length(Text) then
    Result.Add(Trim(Copy(Text, Start, Length(Text) - Start)));
end;

procedure PspReadConfig(const FileName: string; Args: TList<String>);
var
  Lines, DbArgs, PspArgs, Seen: TList<String>;
  Index, Equal: Int;
  Line, Section, Key, Value, Lower, Marker: string;
  Warned, MailWarned: Boolean;
begin
  if GetFileKind(FileName, True) <> fkFile then
    raise Exception.Create('File di configurazione inesistente: ' + FileName);
  Lines := TrimmedLines(PspReadFile(FileName));
  DbArgs := TList<String>.Create();
  PspArgs := TList<String>.Create();
  { di una voce ripetuta nella stessa sezione vale la prima, come in un file .ini }
  Seen := TList<String>.Create();
  Section := '';
  Warned := False;
  MailWarned := False;
  for Index := 0 to Lines.Count - 1 do
  begin
    Line := Lines[Index];
    if (Line = '') or (Line[0] = Ord(';')) then
      Continue;
    if (Line[0] = Ord('[')) and (Line[Length(Line) - 1] = Ord(']')) then
    begin
      Section := LowerCase(Trim(Copy(Line, 1, Length(Line) - 2)));
      Continue;
    end;
    Equal := Pos('=', Line);
    if Equal < 0 then
    begin
      Key := Line;
      Value := '';
    end
    else
    begin
      Key := Trim(Copy(Line, 0, Equal));
      Value := Trim(Copy(Line, Equal + 1, Length(Line) - Equal - 1));
    end;
    if Key = '' then
      Continue;
    Marker := Section + #10 + LowerCase(Key);
    if Seen.IndexOf(Marker) >= 0 then
      Continue;
    Seen.Add(Marker);
    if Section = 'db' then
    begin
      { [db]: nome = file oppure nome = postgres://… o mysql://…, una riga per base di dati }
      DbArgs.Add('--db=' + Key + '=' + Value);
      { una parola d'ordine in un file che altri utenti possono leggere: lo si dice, una volta }
      if PspDbIsUrl(Value) and PasswordIsNotEmpty(Value) and not Warned and ((GetPermissions(FileName) and 63) <> 0) then
      begin
        Warned := True;
        WriteLn(StdErr, 'attenzione: ' + FileName + ' contiene la parola d''ordine di una base di dati ed è leggibile da altri utenti (chmod 600)');
      end;
    end
    else if Section = 'migrations' then
      { [migrations]: nome della base = cartella dei suoi file SQL numerati }
      PspArgs.Add('--migrations=' + Key + '=' + Value)
    else if Section = 'psp' then
    begin
      Key := LowerCase(Key);
      if Key = 'config' then
        raise Exception.Create('Configurazione: "config" non è ammessa dentro il file');
      if PspIsFlagName(Key) then
      begin
        Lower := LowerCase(Value);
        if (Lower = '1') or (Lower = 'true') or (Lower = 'yes') or (Lower = 'on') or (Lower = 'si') then
          PspArgs.Add('--' + Key)
        else if not ((Lower = '0') or (Lower = 'false') or (Lower = 'no') or (Lower = 'off')) then
          raise Exception.Create('Configurazione: ' + Key + ' vuole 1 o 0, trovato "' + Value + '"');
      end
      else
      begin
        PspArgs.Add('--' + Key + '=' + Value);
        { la parola d'ordine del relay della posta in un file che altri possono leggere }
        if (Key = 'mail') and PasswordIsNotEmpty(Value) and not MailWarned and ((GetPermissions(FileName) and 63) <> 0) then
        begin
          MailWarned := True;
          WriteLn(StdErr, 'attenzione: ' + FileName + ' contiene la parola d''ordine della posta ed è leggibile da altri utenti (chmod 600)');
        end;
      end;
    end;
  end;
  { prima le basi di dati, poi il resto: l'ordine della versione per Free Pascal }
  for Index := 0 to DbArgs.Count - 1 do
    Args.Add(DbArgs[Index]);
  for Index := 0 to PspArgs.Count - 1 do
    Args.Add(PspArgs[Index]);
end;

function PspCollectArgs: TList<String>;
var
  Index: Int;
  Argument: string;
begin
  Result := TList<String>.Create();
  for Index := 1 to ParamCount() do
  begin
    Argument := ParamStr(Index);
    if StartsStr('--config=', Argument) then
      PspReadConfig(Copy(Argument, 9, Length(Argument) - 9), Result);
  end;
  for Index := 1 to ParamCount() do
  begin
    Argument := ParamStr(Index);
    if StartsStr('--config=', Argument) then
      Continue;
    Result.Add(Argument);
    { la riga di comando di un processo la legge chiunque sulla macchina (ps) }
    if StartsStr('--db=', Argument) and (Pos('://', Argument) >= 0) and PspUrlHasPassword(Argument) then
      WriteLn(StdErr, 'attenzione: la parola d''ordine di una base di dati è sulla riga di comando, visibile agli altri '
        + 'utenti della macchina: va nel file di configurazione (permessi 600) o in PSP_DB_<NOME>_PASSWORD');
    if StartsStr('--mail=', Argument) and PspUrlHasPassword(Argument) then
      WriteLn(StdErr, 'attenzione: la parola d''ordine della posta è sulla riga di comando, visibile agli altri '
        + 'utenti della macchina: va in un file (--mail-password-file, permessi 600) o in PSP_MAIL_PASSWORD');
  end;
end;

end.
