(* A browser for the live tests: it keeps the cookies the site sets and sends them back, fills in
   forms (with the anti-forgery token, once it has been read from a page) and uploads files. It does
   not follow redirects by itself: a test wants to see them. *)
unit testclient.browser;

interface

uses
  SysUtils, StrUtils, Generics.Collections, testclient.checks, testclient.http;

type
  TTestBrowser = class
  private
    FPort: Int;
    FLog: TCheckLog;
    FCookieNames, FCookieValues, FNextHeaders: TList<string>;
    function CookieLine: string;
    function Fields(const Pairs: array of string): TList<string>;
  public
    { the longest silence accepted from the server }
    TimeoutMs: Int;
    { Sent as the field "token" by Post and Upload when the fields do not have one; '' sends none. }
    Token: string;
    constructor Create(Port: Int; Log: TCheckLog);
    function Get(const Path: string): TTestResponse;
    function Head(const Path: string): TTestResponse;
    { A form: "name=value" pairs. }
    function Post(const Path: string; const Pairs: array of string): TTestResponse;
    { A form without fields, the button that deletes or confirms: only the token goes. }
    function Press(const Path: string): TTestResponse;
    { Any request: Body goes as it is, with ContentType when it is not ''. }
    function Send(const Method, Path, ContentType, Body: string): TTestResponse;
    { A form with one file (multipart/form-data). }
    function Upload(const Path: string; const Pairs: array of string;
      const FileField, FileName, FileType, Content: string): TTestResponse;
    { A form whose only field is the file (and the token). }
    function UploadFile(const Path, FileField, FileName, FileType, Content: string): TTestResponse;
    { A header for the next request only; returns the browser, so it chains with the request. }
    function WithHeader(const Name, Value: string): TTestBrowser;
    { GET, then on through the redirects (ten at most) to the page they end at. }
    function GetFollowing(const Path: string): TTestResponse;
    { The page a redirect points to (GET). }
    function Follow(Response: TTestResponse): TTestResponse;
    function Cookie(const Name: string): string;
    procedure SetCookie(const Name, Value: string);
    procedure ClearCookies;
    { Another browser with the same cookies and token and without a log: the same visitor from
      another thread (testclient.load). }
    function Twin: TTestBrowser;
    { What a response's Set-Cookie lines change: the requests do it by themselves. }
    procedure Remember(Response: TTestResponse);
    { "http://127.0.0.1:PORT" plus the path. }
    function Address(const Path: string): string;
    property Port: Int read FPort;
  end;

{ The body of a multipart form with one file; Boundary is the line that separates the parts. }
function MultipartBody(Fields: TList<string>; const FileField, FileName, FileType, Content,
  Boundary: string): string;

implementation

function MultipartBody(Fields: TList<string>; const FileField, FileName, FileType, Content,
  Boundary: string): string;
var
  Builder: TStringBuilder;
  Index, Split: Int;
  Field: string;
begin
  Builder := TStringBuilder.Create();
  for Index := 0 to Fields.Count - 1 do
  begin
    Field := Fields[Index];
    Split := Pos('=', Field);
    if Split < 0 then
      Split := Length(Field);
    Builder.Append('--' + Boundary + #13#10 + 'Content-Disposition: form-data; name="'
      + Copy(Field, 0, Split) + '"' + #13#10#13#10 + Copy(Field, Split + 1, Length(Field)) + #13#10);
  end;
  if FileField <> '' then
  begin
    Builder.Append('--' + Boundary + #13#10 + 'Content-Disposition: form-data; name="' + FileField
      + '"; filename="' + FileName + '"' + #13#10);
    if FileType <> '' then
      Builder.Append('Content-Type: ' + FileType + #13#10);
    Builder.Append(#13#10);
    Builder.Append(Content);
    Builder.Append(#13#10);
  end;
  Builder.Append('--' + Boundary + '--' + #13#10);
  Result := Builder.ToString();
end;

constructor TTestBrowser.Create(Port: Int; Log: TCheckLog);
begin
  FPort := Port;
  FLog := Log;
  TimeoutMs := 30000;
  Token := '';
  FCookieNames := TList<string>.Create();
  FCookieValues := TList<string>.Create();
  FNextHeaders := TList<string>.Create();
end;

function TTestBrowser.Address(const Path: string): string;
begin
  Result := 'http://127.0.0.1:' + IntToStr(FPort);
  if not StartsStr('/', Path) then
    Result := Result + '/';
  Result := Result + Path;
end;

function TTestBrowser.Cookie(const Name: string): string;
var
  Index: Int;
begin
  Result := '';
  for Index := 0 to FCookieNames.Count - 1 do
    if FCookieNames[Index] = Name then
      Exit(FCookieValues[Index]);
end;

procedure TTestBrowser.SetCookie(const Name, Value: string);
var
  Index: Int;
begin
  for Index := 0 to FCookieNames.Count - 1 do
    if FCookieNames[Index] = Name then
    begin
      if Value = '' then
      begin
        FCookieNames.Delete(Index);
        FCookieValues.Delete(Index);
      end
      else
        FCookieValues[Index] := Value;
      Exit;
    end;
  if Value <> '' then
  begin
    FCookieNames.Add(Name);
    FCookieValues.Add(Value);
  end;
end;

function TTestBrowser.Twin: TTestBrowser;
var
  Index: Int;
begin
  Result := TTestBrowser.Create(FPort, nil);
  Result.TimeoutMs := Self.TimeoutMs;
  Result.Token := Self.Token;
  for Index := 0 to FCookieNames.Count - 1 do
    Result.SetCookie(FCookieNames[Index], FCookieValues[Index]);
end;

procedure TTestBrowser.ClearCookies;
begin
  FCookieNames.Clear();
  FCookieValues.Clear();
end;

procedure TTestBrowser.Remember(Response: TTestResponse);
var
  Index, Split, Stop: Int;
  Line, Pair, Rest: string;
begin
  for Index := 0 to Response.HeaderCount('Set-Cookie') - 1 do
  begin
    Line := Response.HeaderAt('Set-Cookie', Index);
    Stop := Pos(';', Line);
    if Stop < 0 then
      Stop := Length(Line);
    Pair := Trim(Copy(Line, 0, Stop));
    Rest := LowerAscii(Copy(Line, Stop, Length(Line)));
    Split := Pos('=', Pair);
    if Split <= 0 then
      Continue;
    { a cookie taken away: no value, no time left, or an expiry at the start of time }
    if (Pos('max-age=0', Rest) >= 0) or (Pos(' 1970 ', Rest) >= 0) or (Pos('-1970 ', Rest) >= 0) then
      Self.SetCookie(Copy(Pair, 0, Split), '')
    else
      Self.SetCookie(Copy(Pair, 0, Split), Copy(Pair, Split + 1, Length(Pair)));
  end;
end;

function TTestBrowser.CookieLine: string;
var
  Index: Int;
begin
  Result := '';
  for Index := 0 to FCookieNames.Count - 1 do
  begin
    if Result <> '' then
      Result := Result + '; ';
    Result := Result + FCookieNames[Index] + '=' + FCookieValues[Index];
  end;
end;

function TTestBrowser.WithHeader(const Name, Value: string): TTestBrowser;
begin
  FNextHeaders.Add(Name + ': ' + Value);
  Result := Self;
end;

function TTestBrowser.Send(const Method, Path, ContentType, Body: string): TTestResponse;
var
  Builder: TStringBuilder;
  Index: Int;
  Target, Raw, Problem, Cookies: string;
  HeadOnly: Boolean;
begin
  Target := Path;
  if not StartsStr('/', Target) then
    Target := '/' + Target;
  Builder := TStringBuilder.Create();
  Builder.Append(Method + ' ' + Target + ' HTTP/1.1' + #13#10);
  Builder.Append('Host: 127.0.0.1:' + IntToStr(FPort) + #13#10);
  Builder.Append('Connection: close' + #13#10);
  Cookies := Self.CookieLine();
  if Cookies <> '' then
    Builder.Append('Cookie: ' + Cookies + #13#10);
  if ContentType <> '' then
    Builder.Append('Content-Type: ' + ContentType + #13#10);
  if (Body <> '') or (Method = 'POST') or (Method = 'PUT') or (Method = 'PATCH') then
    Builder.Append('Content-Length: ' + IntToStr(Length(Body)) + #13#10);
  for Index := 0 to FNextHeaders.Count - 1 do
    Builder.Append(FNextHeaders[Index] + #13#10);
  FNextHeaders.Clear();
  Builder.Append(#13#10);
  Builder.Append(Body);
  HeadOnly := Method = 'HEAD';
  if Exchange(FPort, Builder.ToString(), HeadOnly, TimeoutMs, Raw, Problem) then
    Result := ParseResponse(Raw, HeadOnly)
  else
  begin
    Result := TTestResponse.Create();
    Result.Problem := Problem;
  end;
  Result.Method := Method;
  Result.Path := Target;
  Result.Log := FLog;
  Self.Remember(Result);
end;

function TTestBrowser.Get(const Path: string): TTestResponse;
begin
  Result := Self.Send('GET', Path, '', '');
end;

function TTestBrowser.Head(const Path: string): TTestResponse;
begin
  Result := Self.Send('HEAD', Path, '', '');
end;

function TTestBrowser.Fields(const Pairs: array of string): TList<string>;
var
  Index: Int;
  HasToken: Boolean;
begin
  Result := TList<string>.Create();
  HasToken := False;
  for Index := 0 to Length(Pairs) - 1 do
    if StartsStr('token=', Pairs[Index]) then
      HasToken := True;
  if (Token <> '') and not HasToken then
    Result.Add('token=' + Token);
  for Index := 0 to Length(Pairs) - 1 do
    Result.Add(Pairs[Index]);
end;

function TTestBrowser.Post(const Path: string; const Pairs: array of string): TTestResponse;
begin
  Result := Self.Send('POST', Path, 'application/x-www-form-urlencoded', FormBody(Self.Fields(Pairs)));
end;

function TTestBrowser.UploadFile(const Path, FileField, FileName, FileType, Content: string): TTestResponse;
const
  Boundary = '------------------------testclient7d81b516112482';
var
  Fields: TList<string>;
begin
  Fields := TList<string>.Create();
  if Token <> '' then
    Fields.Add('token=' + Token);
  Result := Self.Send('POST', Path, 'multipart/form-data; boundary=' + Boundary,
    MultipartBody(Fields, FileField, FileName, FileType, Content, Boundary));
end;

function TTestBrowser.Press(const Path: string): TTestResponse;
var
  Fields: TList<string>;
begin
  Fields := TList<string>.Create();
  if Token <> '' then
    Fields.Add('token=' + Token);
  Result := Self.Send('POST', Path, 'application/x-www-form-urlencoded', FormBody(Fields));
end;

function TTestBrowser.Upload(const Path: string; const Pairs: array of string;
  const FileField, FileName, FileType, Content: string): TTestResponse;
const
  Boundary = '------------------------testclient7d81b516112482';
begin
  Result := Self.Send('POST', Path, 'multipart/form-data; boundary=' + Boundary,
    MultipartBody(Self.Fields(Pairs), FileField, FileName, FileType, Content, Boundary));
end;

function TTestBrowser.GetFollowing(const Path: string): TTestResponse;
var
  Hops: Int;
begin
  Result := Self.Get(Path);
  Hops := 0;
  while (Result.Status >= 300) and (Result.Status < 400) and (Result.Header('Location') <> '') and (Hops < 10) do
  begin
    Result := Self.Get(Result.Location());
    Hops := Hops + 1;
  end;
end;

function TTestBrowser.Follow(Response: TTestResponse): TTestResponse;
begin
  Result := Self.Get(Response.Location());
end;

end.
