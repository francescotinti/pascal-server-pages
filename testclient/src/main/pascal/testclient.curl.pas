(* Requests written the way curl takes them, for the tests that were shell scripts: the options of a
   curl command line ("-d", "name=value", "-H", "X-Name: value") become one request of a TTestBrowser,
   so a script is ported line by line and what the server receives stays what curl sent. Only what
   those scripts used:
     -d TEXT, --data-binary TEXT   the body; several are joined with "&"
     --data-urlencode NAME=VALUE   the same, with the value encoded
     -F NAME=VALUE                 a field of a multipart form
     -F NAME=@FILE[;type=T][;filename=N]   a file of a multipart form
     -H "Name: value"              a header
     -X METHOD, -I (HEAD)          the method
     -o FILE                       the body is not wanted (TCurlRequest.BodyWanted)
   The cookies are the ones of the browser. *)
unit testclient.curl;

interface

uses
  SysUtils, StrUtils, Generics.Collections, IO.Files, testclient.http, testclient.browser, testclient.site;

type
  TCurlRequest = class
  public
    Method, ContentType, Body: string;
    { "Name: value" lines, in the order given }
    Headers: TList<string>;
    { False after -o: the caller does not look at the body }
    BodyWanted: Boolean;
    { how many options and values the command line had }
    OptionCount: Int;
    constructor Create;
  end;

{ Reads the options; a file named by -F is read now. An option it does not know raises an exception:
  better than a request that silently differs from the one meant. }
function ParseCurl(const Options: array of string): TCurlRequest;
{ The same, with the options in a list. }
function ParseCurlList(Options: TList<string>): TCurlRequest;
{ Sends the request with the cookies of the browser (and remembers the ones it gets). }
function CurlSend(Browser: TTestBrowser; const Path: string; Request: TCurlRequest): TTestResponse;
{ The type curl declares for a file from the end of its name; '' when it knows none. }
function CurlFileType(const FileName: string): string;
{ A value as --data-urlencode sends it: letters, digits and -._~ as they are, the rest %XX. }
function CurlEncode(const Text: string): string;

implementation

const
  Boundary = '------------------------testclientcurl4f1c9a27';

constructor TCurlRequest.Create;
begin
  Method := 'GET';
  ContentType := '';
  Body := '';
  Headers := TList<string>.Create();
  BodyWanted := True;
  OptionCount := 0;
end;

function CurlFileType(const FileName: string): string;
const
  Endings: array[0..9] of string = ('.gif', '.jpg', '.jpeg', '.png', '.svg', '.txt', '.htm', '.html', '.pdf', '.xml');
  Types: array[0..9] of string = ('image/gif', 'image/jpeg', 'image/jpeg', 'image/png', 'image/svg+xml',
    'text/plain', 'text/html', 'text/html', 'application/pdf', 'application/xml');
var
  Index: Int;
  Lower: string;
begin
  Result := '';
  Lower := LowerAscii(FileName);
  for Index := 0 to 9 do
    if EndsStr(Endings[Index], Lower) then
      Exit(Types[Index]);
end;

function CurlEncode(const Text: string): string;
const
  Digits = '0123456789ABCDEF';
var
  Builder: TStringBuilder;
  Index, Code: Int;
begin
  Builder := TStringBuilder.Create();
  for Index := 0 to Length(Text) - 1 do
  begin
    Code := Text[Index];
    if ((Code >= 48) and (Code <= 57)) or ((Code >= 65) and (Code <= 90)) or ((Code >= 97) and (Code <= 122))
        or (Code = 45) or (Code = 46) or (Code = 95) or (Code = 126) then
      Builder.Append(Copy(Text, Index, 1))
    else
      Builder.Append('%' + Copy(Digits, Code div 16, 1) + Copy(Digits, Code mod 16, 1));
  end;
  Result := Builder.ToString();
end;

{ The name of a file without its folders. }
function BaseName(const Path: string): string;
var
  Index: Int;
begin
  Result := Path;
  for Index := Length(Path) - 1 downto 0 do
    if Path[Index] = 47 then
      Exit(Copy(Path, Index + 1, Length(Path)));
end;

{ A name between the quotes of Content-Disposition, as curl writes it. }
function QuotedName(const Name: string): string;
begin
  Result := ReplaceAll(Name, '"', '%22');
  Result := ReplaceAll(Result, #13, '%0D');
  Result := ReplaceAll(Result, #10, '%0A');
end;

{ One part of a multipart form from the value of -F. }
function FormPart(const Value: string): string;
var
  Split, Stop, Next: Int;
  Name, Content, Path, FileName, FileType, Rest, Word: string;
begin
  Split := Pos('=', Value);
  if Split < 0 then
    raise Exception.Create('-F wants NAME=VALUE, not "' + Value + '"');
  Name := Copy(Value, 0, Split);
  Content := Copy(Value, Split + 1, Length(Value));
  Result := '--' + Boundary + #13#10 + 'Content-Disposition: form-data; name="' + QuotedName(Name) + '"';
  if not StartsStr('@', Content) then
    Exit(Result + #13#10#13#10 + Content + #13#10);
  Stop := Pos(';', Content);
  if Stop < 0 then
    Stop := Length(Content);
  Path := Copy(Content, 1, Stop - 1);
  Rest := Copy(Content, Stop + 1, Length(Content));
  FileName := BaseName(Path);
  FileType := '';
  while Rest <> '' do
  begin
    Next := Pos(';', Rest);
    if Next < 0 then
      Next := Length(Rest);
    Word := Copy(Rest, 0, Next);
    Rest := Copy(Rest, Next + 1, Length(Rest));
    if StartsStr('type=', Word) then
      FileType := Copy(Word, 5, Length(Word))
    else if StartsStr('filename=', Word) then
      FileName := Copy(Word, 9, Length(Word))
    else
      raise Exception.Create('-F: "' + Word + '" is neither type= nor filename=');
  end;
  if GetFileKind(Path) <> fkFile then
    raise Exception.Create('-F: there is no file ' + Path);
  if FileType = '' then
    FileType := CurlFileType(FileName);
  if FileType = '' then
    FileType := CurlFileType(Path);
  if FileType = '' then
    FileType := 'application/octet-stream';
  Result := Result + '; filename="' + QuotedName(FileName) + '"' + #13#10 + 'Content-Type: ' + FileType + #13#10#13#10 + FileText(Path) + #13#10;
end;

function ParseCurl(const Options: array of string): TCurlRequest;
var
  List: TList<string>;
  Index: Int;
begin
  List := TList<string>.Create();
  for Index := 0 to High(Options) do
    List.Add(Options[Index]);
  Result := ParseCurlList(List);
end;

function ParseCurlList(Options: TList<string>): TCurlRequest;
var
  Index, Split: Int;
  Option, Value, Data, Parts, Method: string;
  HasData, HasParts, Head: Boolean;
begin
  Result := TCurlRequest.Create();
  Result.OptionCount := Options.Count;
  Data := '';
  Parts := '';
  HasData := False;
  HasParts := False;
  Head := False;
  Method := '';
  Index := 0;
  while Index < Options.Count do
  begin
    Option := Options[Index];
    Index := Index + 1;
    if Option = '-I' then
    begin
      Head := True;
      Continue;
    end;
    if Index >= Options.Count then
      raise Exception.Create('the option ' + Option + ' has no value');
    Value := Options[Index];
    Index := Index + 1;
    if (Option = '-d') or (Option = '--data-binary') or (Option = '--data-urlencode') then
    begin
      if Option = '--data-urlencode' then
      begin
        Split := Pos('=', Value);
        if Split < 0 then
          Value := CurlEncode(Value)
        else
          Value := Copy(Value, 0, Split + 1) + CurlEncode(Copy(Value, Split + 1, Length(Value)));
      end;
      if HasData then
        Data := Data + '&';
      Data := Data + Value;
      HasData := True;
    end
    else if Option = '-F' then
    begin
      Parts := Parts + FormPart(Value);
      HasParts := True;
    end
    else if Option = '-H' then
    begin
      if StartsStr('content-type:', LowerAscii(Value)) then
        Result.ContentType := Trim(Copy(Value, 13, Length(Value)))
      else
        Result.Headers.Add(Value);
    end
    else if Option = '-X' then
      Method := Value
    else if Option = '-o' then
      Result.BodyWanted := False
    else
      raise Exception.Create('an option of curl this unit does not know: ' + Option);
  end;
  if HasData and HasParts then
    raise Exception.Create('-d and -F do not go together');
  if HasData then
  begin
    Result.Body := Data;
    if Result.ContentType = '' then
      Result.ContentType := 'application/x-www-form-urlencoded';
  end;
  if HasParts then
  begin
    Result.Body := Parts + '--' + Boundary + '--' + #13#10;
    Result.ContentType := 'multipart/form-data; boundary=' + Boundary;
  end;
  Result.Method := Method;
  if Method = '' then
  begin
    if Head then
      Result.Method := 'HEAD'
    else if HasData or HasParts then
      Result.Method := 'POST'
    else
      Result.Method := 'GET';
  end;
end;

function CurlSend(Browser: TTestBrowser; const Path: string; Request: TCurlRequest): TTestResponse;
var
  Index, Split: Int;
  Line: string;
begin
  Browser.WithHeader('Accept', '*/*');
  for Index := 0 to Request.Headers.Count - 1 do
  begin
    Line := Request.Headers[Index];
    Split := Pos(':', Line);
    if Split < 0 then
      raise Exception.Create('-H wants "Name: value", not "' + Line + '"');
    Browser.WithHeader(Copy(Line, 0, Split), Trim(Copy(Line, Split + 1, Length(Line))));
  end;
  Result := Browser.Send(Request.Method, Path, Request.ContentType, Request.Body);
end;

end.
