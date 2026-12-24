(* The checks of a live test: each has a title, and what was expected of it either held or did not.
   A failed expectation does not stop the test: the checks after it still run, as in a story where
   one wrong page does not hide what the others do. Every check prints one line, "ok   TITLE" or
   "FAIL TITLE" followed by what was expected and what came instead. *)
unit testclient.checks;

interface

uses
  SysUtils, StrUtils, Generics.Collections;

type
  TCheckLog = class
  private
    FTitle: string;
    FOpen, FWrong: Boolean;
    FCount, FFailed: Int;
    FDetails, FFailures: TList<string>;
    procedure CloseCheck;
  public
    { no lines on the output: for the tests of this unit }
    Quiet: Boolean;
    constructor Create;
    { Starts a check: what is expected from now on belongs to it. }
    procedure Check(const Title: string);
    { The open check has failed; Detail says what was expected and what came instead. }
    procedure Fail(const Detail: string);
    { Closes the last check. '' when every check held, otherwise the titles of the failed ones,
      one per line. }
    function Finish: string;
    property Count: Int read FCount;
    property Failed: Int read FFailed;
  end;

{ The checks of the whole program so far, and how many of them failed. }
function TotalChecks: Int;
function TotalFailedChecks: Int;

{ Text cut to a length that fits a line of the report, with the line ends made visible. }
function ShortText(const Text: string; Limit: Int): string;

implementation

var
  GChecks: Int = 0;
  GFailedChecks: Int = 0;

function TotalChecks: Int;
begin
  Result := GChecks;
end;

function TotalFailedChecks: Int;
begin
  Result := GFailedChecks;
end;

function ShortText(const Text: string; Limit: Int): string;
begin
  Result := Text;
  if Length(Result) > Limit then
    Result := Copy(Result, 0, Limit) + '… (' + IntToStr(Length(Text)) + ' bytes)';
  Result := ReplaceAll(ReplaceAll(Result, #13, ''), #10, '\n');
end;

constructor TCheckLog.Create;
begin
  FTitle := '';
  FOpen := False;
  FWrong := False;
  FCount := 0;
  FFailed := 0;
  Quiet := False;
  FDetails := TList<string>.Create();
  FFailures := TList<string>.Create();
end;

procedure TCheckLog.CloseCheck;
var
  Index: Int;
begin
  if not FOpen then
    Exit;
  FOpen := False;
  FCount := FCount + 1;
  GChecks := GChecks + 1;
  if not FWrong then
  begin
    if not Quiet then
      WriteLn('ok   ' + FTitle);
    Exit;
  end;
  FFailed := FFailed + 1;
  GFailedChecks := GFailedChecks + 1;
  FFailures.Add(FTitle);
  if Quiet then
    Exit;
  WriteLn('FAIL ' + FTitle);
  for Index := 0 to FDetails.Count - 1 do
    WriteLn('     ' + FDetails[Index]);
end;

procedure TCheckLog.Check(const Title: string);
begin
  Self.CloseCheck();
  FTitle := Title;
  FOpen := True;
  FWrong := False;
  FDetails.Clear();
end;

procedure TCheckLog.Fail(const Detail: string);
begin
  if not FOpen then
    Self.Check('(outside any check)');
  FWrong := True;
  FDetails.Add(Detail);
end;

function TCheckLog.Finish: string;
var
  Index: Int;
begin
  Self.CloseCheck();
  Result := '';
  for Index := 0 to FFailures.Count - 1 do
  begin
    if Result <> '' then
      Result := Result + #10;
    Result := Result + FFailures[Index];
  end;
end;

end.
