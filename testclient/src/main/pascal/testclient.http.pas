(* HTTP for the live tests: one request, one connection, the whole answer. Small on purpose: the
   request goes out exactly as it was written (a path is not tidied up, so "/../file" reaches the
   server as it is), and the answer keeps every header line, also the repeated ones (two Set-Cookie).
   Plain HTTP on 127.0.0.1 only: the program under test is on this machine. *)
unit testclient.http;

interface

uses
  SysUtils, StrUtils, Generics.Collections, Net.Sockets, testclient.checks;

type
  TTestResponse = class
  private
    function Wrong(const Detail: string): TTestResponse;
  public
    { what was asked, for the reports }
    Method, Path: string;
    Status: Int;
    Reason, Body: string;
    { why there is no answer ('' when there is one) }
    Problem: string;
    HeaderNames, HeaderValues: TList<string>;
    { where the expectations report; nil: they only return }
    Log: TCheckLog;
    constructor Create;
    { The first header with that name ('' when there is none); names compare without case. }
    function Header(const Name: string): string;
    function HeaderCount(const Name: string): Int;
    function HeaderAt(const Name: string; Position: Int): string;
    { Location as a path of this site: "http://127.0.0.1:PORT/a/b" and "/a/b" give "/a/b", a
      relative one is resolved against the path asked. Another host is returned as it is. }
    function Location: string;
    function Contains(const Text: string): Boolean;
    { How many times Text is in the body (occurrences, not lines). }
    function Count(const Text: string): Int;
    { The text between the first Before and the After that follows it; '' when either is missing. }
    function Between(const Before, After: string): string;
    { The value of the hidden field "token" of the first form of the page. }
    function FormToken: string;
    { Expectations: each returns the response, so they chain. }
    function ExpectStatus(Expected: Int): TTestResponse;
    function ExpectText(const Text: string): TTestResponse;
    function ExpectNoText(const Text: string): TTestResponse;
    function ExpectCount(const Text: string; Expected: Int): TTestResponse;
    function ExpectBody(const Expected: string): TTestResponse;
    function ExpectHeader(const Name, Part: string): TTestResponse;
    function ExpectNoHeader(const Name: string): TTestResponse;
    function ExpectRedirect(ExpectedStatus: Int; const ExpectedLocation: string): TTestResponse;
  end;

  (* A connection kept open, for what a browser does not do: a request sent long after the connection
     was made (to a server that is stopping), or more than one on the same connection. *)
  TTestConnection = class
  private
    FHandle: Int;
  public
    constructor Create(Port: Int);
    function Connected: Boolean;
    { Sends the request as it is written and reads one answer; when none comes, Status is 0 and
      Problem says why. }
    function Ask(const Request: string; TimeoutMs: Int): TTestResponse;
    procedure Close;
  end;

{ Reads an answer as it came from the socket. HeadOnly: the request was a HEAD, there is no body
  whatever the headers say. An answer that is not HTTP has Problem set. }
function ParseResponse(const Raw: string; HeadOnly: Boolean): TTestResponse;

{ Sends Request to 127.0.0.1:Port and reads until the answer is whole or the server closes.
  False, with Problem, when there is no connection or the server stays silent for TimeoutMs. }
function Exchange(Port: Int; const Request: string; HeadOnly: Boolean; TimeoutMs: Int;
  out Raw, Problem: string): Boolean;

{ A value as a form sends it: letters, digits and -_.~ as they are, a space as "+", the rest %XX. }
function FormEncode(const Text: string): string;
{ "name=value" pairs (split at the first "=") as the body of a form. }
function FormBody(Fields: TList<string>): string;
{ The first position of Part in Text at or after Start; -1 when there is none. }
function FindFrom(const Text, Part: string; Start: Int): Int;
function LowerAscii(const Text: string): string;
{ How many times Part is in Text (occurrences that do not overlap). }
function CountIn(const Text, Part: string): Int;
{ What is in Text between the first Before and the After that follows it; '' when either is missing. }
function TextBetween(const Text, Before, After: string): string;

implementation

function LowerAscii(const Text: string): string;
var
  Builder: TStringBuilder;
  Index, Value: Int;
begin
  Builder := TStringBuilder.Create();
  for Index := 0 to Length(Text) - 1 do
  begin
    Value := Text[Index];
    if (Value >= 65) and (Value <= 90) then
      Value := Value + 32;
    Builder.AppendByte(Value);
  end;
  Result := Builder.ToString();
end;

function FindFrom(const Text, Part: string; Start: Int): Int;
var
  Index, Offset, Last: Int;
  Same: Boolean;
begin
  Result := -1;
  if (Part = '') or (Start < 0) then
    Exit;
  Last := Length(Text) - Length(Part);
  Index := Start;
  while Index <= Last do
  begin
    if Text[Index] = Part[0] then
    begin
      Same := True;
      Offset := 1;
      while Same and (Offset < Length(Part)) do
      begin
        Same := Text[Index + Offset] = Part[Offset];
        Offset := Offset + 1;
      end;
      if Same then
        Exit(Index);
    end;
    Index := Index + 1;
  end;
end;

function FormEncode(const Text: string): string;
const
  Digits = '0123456789ABCDEF';
var
  Builder: TStringBuilder;
  Index, Value: Int;
  Plain: Boolean;
begin
  Builder := TStringBuilder.Create();
  for Index := 0 to Length(Text) - 1 do
  begin
    Value := Text[Index];
    Plain := ((Value >= 48) and (Value <= 57)) or ((Value >= 65) and (Value <= 90))
      or ((Value >= 97) and (Value <= 122)) or (Value = 45) or (Value = 95) or (Value = 46) or (Value = 126);
    if Plain then
      Builder.AppendByte(Value)
    else if Value = 32 then
      Builder.Append('+')
    else
    begin
      Builder.Append('%');
      Builder.AppendByte(Digits[Value div 16]);
      Builder.AppendByte(Digits[Value mod 16]);
    end;
  end;
  Result := Builder.ToString();
end;

function FormBody(Fields: TList<string>): string;
var
  Builder: TStringBuilder;
  Index, Split: Int;
  Field: string;
begin
  Builder := TStringBuilder.Create();
  for Index := 0 to Fields.Count - 1 do
  begin
    Field := Fields[Index];
    if Index > 0 then
      Builder.Append('&');
    Split := Pos('=', Field);
    if Split < 0 then
      Builder.Append(FormEncode(Field) + '=')
    else
      Builder.Append(FormEncode(Copy(Field, 0, Split)) + '=' + FormEncode(Copy(Field, Split + 1, Length(Field))));
  end;
  Result := Builder.ToString();
end;

{ The body of a chunked answer; Whole says whether the last chunk has arrived. }
function Unchunk(const Text: string; out Whole: Boolean): string;
var
  Builder: TStringBuilder;
  Position, LineEnd, Size, Index, Value: Int;
  SizeText: string;
begin
  Whole := False;
  Builder := TStringBuilder.Create();
  Position := 0;
  while True do
  begin
    LineEnd := FindFrom(Text, #13#10, Position);
    if LineEnd < 0 then
      Break;
    SizeText := Copy(Text, Position, LineEnd - Position);
    Size := 0;
    for Index := 0 to Length(SizeText) - 1 do
    begin
      Value := SizeText[Index];
      if (Value >= 48) and (Value <= 57) then
        Size := Size * 16 + (Value - 48)
      else if (Value >= 97) and (Value <= 102) then
        Size := Size * 16 + (Value - 87)
      else if (Value >= 65) and (Value <= 70) then
        Size := Size * 16 + (Value - 55)
      else
        Break;
    end;
    Position := LineEnd + 2;
    if Size = 0 then
    begin
      Whole := True;
      Break;
    end;
    if Position + Size > Length(Text) then
    begin
      Builder.Append(Copy(Text, Position, Length(Text) - Position));
      Break;
    end;
    Builder.Append(Copy(Text, Position, Size));
    Position := Position + Size + 2;
  end;
  Result := Builder.ToString();
end;

function ParseInto(Response: TTestResponse; const Raw: string; HeadOnly: Boolean): Boolean;
var
  HeadEnd, Position, LineEnd, Split, Wanted: Int;
  Line, LengthText: string;
  Whole: Boolean;
begin
  Result := False;
  HeadEnd := Pos(#13#10#13#10, Raw);
  if (HeadEnd < 0) or not StartsStr('HTTP/', Raw) then
    Exit;
  LineEnd := Pos(#13#10, Raw);
  Line := Copy(Raw, 0, LineEnd);
  Split := Pos(' ', Line);
  if Split < 0 then
    Exit;
  Response.Status := StrToIntDef(Copy(Line, Split + 1, 3), 0);
  Response.Reason := Copy(Line, Split + 5, Length(Line));
  Response.HeaderNames.Clear();
  Response.HeaderValues.Clear();
  Position := LineEnd + 2;
  while Position < HeadEnd do
  begin
    LineEnd := FindFrom(Raw, #13#10, Position);
    Line := Copy(Raw, Position, LineEnd - Position);
    Split := Pos(':', Line);
    if Split > 0 then
    begin
      Response.HeaderNames.Add(Copy(Line, 0, Split));
      Response.HeaderValues.Add(Trim(Copy(Line, Split + 1, Length(Line))));
    end;
    Position := LineEnd + 2;
  end;
  Response.Body := '';
  if HeadOnly or (Response.Status = 204) or (Response.Status = 304) then
    Exit(True);
  Position := HeadEnd + 4;
  if Pos('chunked', LowerAscii(Response.Header('Transfer-Encoding'))) >= 0 then
  begin
    Response.Body := Unchunk(Copy(Raw, Position, Length(Raw) - Position), Whole);
    Exit(Whole);
  end;
  LengthText := Response.Header('Content-Length');
  if LengthText = '' then
  begin
    { no length: the body ends when the server closes, and only the caller knows that }
    Response.Body := Copy(Raw, Position, Length(Raw) - Position);
    Exit(False);
  end;
  Wanted := StrToIntDef(LengthText, 0);
  Response.Body := Copy(Raw, Position, Wanted);
  Result := Length(Raw) - Position >= Wanted;
end;

function ParseResponse(const Raw: string; HeadOnly: Boolean): TTestResponse;
begin
  Result := TTestResponse.Create();
  ParseInto(Result, Raw, HeadOnly);
  if Result.Status = 0 then
    Result.Problem := 'not an HTTP answer: "' + ShortText(Raw, 120) + '"';
end;

function Exchange(Port: Int; const Request: string; HeadOnly: Boolean; TimeoutMs: Int;
  out Raw, Problem: string): Boolean;
var
  Handle: Int;
  Piece: string;
  Probe: TTestResponse;
begin
  Raw := '';
  Problem := '';
  Handle := TcpConnectLocal(UInt16(Port));
  if Handle < 0 then
  begin
    Problem := 'no connection to 127.0.0.1:' + IntToStr(Port);
    Exit(False);
  end;
  Result := True;
  if not SendAll(Handle, Request) then
  begin
    { a server may answer and close before it has read everything (413): what it said is still there }
    Problem := 'the request was not sent whole';
  end;
  Probe := TTestResponse.Create();
  while True do
  begin
    if WaitFd(Handle, False, TimeoutMs) <> 1 then
    begin
      Problem := 'no answer within ' + IntToStr(TimeoutMs) + ' ms';
      Result := False;
      Break;
    end;
    Piece := RecvString(Handle, 65536);
    if Piece = '' then
      Break;
    Raw := Raw + Piece;
    if ParseInto(Probe, Raw, HeadOnly) then
      Break;
  end;
  Net.Sockets.Close(Handle);
  if Result and (Raw <> '') then
    Problem := '';
  if Result and (Raw = '') then
  begin
    if Problem = '' then
      Problem := 'the server closed without an answer';
    Result := False;
  end;
end;

constructor TTestConnection.Create(Port: Int);
begin
  inherited Create();
  FHandle := TcpConnectLocal(UInt16(Port));
end;

function TTestConnection.Connected: Boolean;
begin
  Result := FHandle >= 0;
end;

function TTestConnection.Ask(const Request: string; TimeoutMs: Int): TTestResponse;
var
  Raw, Piece: string;
  Probe: TTestResponse;
begin
  Raw := '';
  if FHandle < 0 then
  begin
    Result := TTestResponse.Create();
    Result.Problem := 'no connection';
    Exit;
  end;
  SendAll(FHandle, Request);
  Probe := TTestResponse.Create();
  while True do
  begin
    if WaitFd(FHandle, False, TimeoutMs) <> 1 then
      Break;
    Piece := RecvString(FHandle, 65536);
    if Piece = '' then
      Break;
    Raw := Raw + Piece;
    if ParseInto(Probe, Raw, False) then
      Break;
  end;
  if Raw = '' then
  begin
    Result := TTestResponse.Create();
    Result.Problem := 'no answer on the kept connection';
    Exit;
  end;
  Result := ParseResponse(Raw, False);
end;

procedure TTestConnection.Close;
begin
  if FHandle >= 0 then
    Net.Sockets.Close(FHandle);
  FHandle := -1;
end;

constructor TTestResponse.Create;
begin
  Method := '';
  Path := '';
  Status := 0;
  Reason := '';
  Body := '';
  Problem := '';
  Log := nil;
  HeaderNames := TList<string>.Create();
  HeaderValues := TList<string>.Create();
end;

function TTestResponse.Wrong(const Detail: string): TTestResponse;
begin
  if Log <> nil then
    Log.Fail(Method + ' ' + Path + ': ' + Detail);
  Result := Self;
end;

function TTestResponse.HeaderAt(const Name: string; Position: Int): string;
var
  Index, Seen: Int;
  Wanted: string;
begin
  Result := '';
  Wanted := LowerAscii(Name);
  Seen := 0;
  for Index := 0 to HeaderNames.Count - 1 do
    if LowerAscii(HeaderNames[Index]) = Wanted then
    begin
      if Seen = Position then
        Exit(HeaderValues[Index]);
      Seen := Seen + 1;
    end;
end;

function TTestResponse.Header(const Name: string): string;
begin
  Result := Self.HeaderAt(Name, 0);
end;

function TTestResponse.HeaderCount(const Name: string): Int;
var
  Index: Int;
  Wanted: string;
begin
  Result := 0;
  Wanted := LowerAscii(Name);
  for Index := 0 to HeaderNames.Count - 1 do
    if LowerAscii(HeaderNames[Index]) = Wanted then
      Result := Result + 1;
end;

function TTestResponse.Location: string;
var
  Value, Folder: string;
  Slash, Index: Int;
begin
  Value := Self.Header('Location');
  if StartsStr('http://127.0.0.1:', Value) or StartsStr('http://localhost:', Value) then
  begin
    Slash := FindFrom(Value, '/', 7);
    if Slash < 0 then
      Exit('/');
    Exit(Copy(Value, Slash, Length(Value) - Slash));
  end;
  if (Value = '') or StartsStr('/', Value) or (Pos('://', Value) >= 0) then
    Exit(Value);
  Folder := Path;
  Slash := Pos('?', Folder);
  if Slash >= 0 then
    Folder := Copy(Folder, 0, Slash);
  Slash := -1;
  for Index := 0 to Length(Folder) - 1 do
    if Folder[Index] = 47 then
      Slash := Index;
  Result := Copy(Folder, 0, Slash + 1) + Value;
end;

function TTestResponse.Contains(const Text: string): Boolean;
begin
  Result := Pos(Text, Body) >= 0;
end;

function CountIn(const Text, Part: string): Int;
var
  Position: Int;
begin
  Result := 0;
  Position := FindFrom(Text, Part, 0);
  while Position >= 0 do
  begin
    Result := Result + 1;
    Position := FindFrom(Text, Part, Position + Length(Part));
  end;
end;

function TextBetween(const Text, Before, After: string): string;
var
  First, Last: Int;
begin
  Result := '';
  First := Pos(Before, Text);
  if First < 0 then
    Exit;
  First := First + Length(Before);
  Last := FindFrom(Text, After, First);
  if Last >= 0 then
    Result := Copy(Text, First, Last - First);
end;

function TTestResponse.Count(const Text: string): Int;
begin
  Result := CountIn(Body, Text);
end;

function TTestResponse.Between(const Before, After: string): string;
begin
  Result := TextBetween(Body, Before, After);
end;

function TTestResponse.FormToken: string;
begin
  Result := Self.Between('name="token" value="', '"');
end;

function TTestResponse.ExpectStatus(Expected: Int): TTestResponse;
begin
  Result := Self;
  if Problem <> '' then
    Exit(Self.Wrong('expected status ' + IntToStr(Expected) + ', but ' + Problem));
  if Status <> Expected then
    Self.Wrong('expected status ' + IntToStr(Expected) + ', got ' + IntToStr(Status) + ' ("'
      + ShortText(Body, 200) + '")');
end;

function TTestResponse.ExpectText(const Text: string): TTestResponse;
begin
  Result := Self;
  if Problem <> '' then
    Exit(Self.Wrong('expected "' + ShortText(Text, 200) + '" in the body, but ' + Problem));
  if not Self.Contains(Text) then
    Self.Wrong('expected "' + ShortText(Text, 200) + '" in the body, got status ' + IntToStr(Status)
      + ' and "' + ShortText(Body, 300) + '"');
end;

function TTestResponse.ExpectNoText(const Text: string): TTestResponse;
begin
  Result := Self;
  if Problem <> '' then
    Exit(Self.Wrong('expected an answer without "' + ShortText(Text, 200) + '", but ' + Problem));
  if Self.Contains(Text) then
    Self.Wrong('"' + ShortText(Text, 200) + '" is in the body and should not be');
end;

function TTestResponse.ExpectCount(const Text: string; Expected: Int): TTestResponse;
var
  Found: Int;
begin
  Result := Self;
  if Problem <> '' then
    Exit(Self.Wrong('expected "' + ShortText(Text, 200) + '" ' + IntToStr(Expected) + ' times, but ' + Problem));
  Found := Self.Count(Text);
  if Found <> Expected then
    Self.Wrong('expected "' + ShortText(Text, 200) + '" ' + IntToStr(Expected) + ' times, found '
      + IntToStr(Found));
end;

function TTestResponse.ExpectBody(const Expected: string): TTestResponse;
begin
  Result := Self;
  if Problem <> '' then
    Exit(Self.Wrong('expected a body of ' + IntToStr(Length(Expected)) + ' bytes, but ' + Problem));
  if Body <> Expected then
    Self.Wrong('the body is not the expected one: expected ' + IntToStr(Length(Expected)) + ' bytes ("'
      + ShortText(Expected, 100) + '"), got ' + IntToStr(Length(Body)) + ' ("' + ShortText(Body, 100) + '")');
end;

function TTestResponse.ExpectHeader(const Name, Part: string): TTestResponse;
var
  Index: Int;
  All: string;
begin
  Result := Self;
  if Problem <> '' then
    Exit(Self.Wrong('expected the header ' + Name + ', but ' + Problem));
  All := '';
  for Index := 0 to Self.HeaderCount(Name) - 1 do
  begin
    if Pos(LowerAscii(Part), LowerAscii(Self.HeaderAt(Name, Index))) >= 0 then
      Exit;
    All := All + ' "' + Self.HeaderAt(Name, Index) + '"';
  end;
  if All = '' then
    Self.Wrong('expected the header ' + Name + ' with "' + Part + '", there is none')
  else
    Self.Wrong('expected the header ' + Name + ' with "' + Part + '", got' + All);
end;

function TTestResponse.ExpectNoHeader(const Name: string): TTestResponse;
begin
  Result := Self;
  if Problem <> '' then
    Exit(Self.Wrong('expected an answer without the header ' + Name + ', but ' + Problem));
  if Self.HeaderCount(Name) > 0 then
    Self.Wrong('the header ' + Name + ' is there and should not be: "' + Self.Header(Name) + '"');
end;

function TTestResponse.ExpectRedirect(ExpectedStatus: Int; const ExpectedLocation: string): TTestResponse;
begin
  Result := Self;
  if Problem <> '' then
    Exit(Self.Wrong('expected a redirect to ' + ExpectedLocation + ', but ' + Problem));
  if (Status <> ExpectedStatus) or (Self.Location() <> ExpectedLocation) then
    Self.Wrong('expected ' + IntToStr(ExpectedStatus) + ' to ' + ExpectedLocation + ', got '
      + IntToStr(Status) + ' to "' + Self.Location() + '"');
end;

end.
