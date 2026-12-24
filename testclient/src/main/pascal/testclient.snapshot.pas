(* Recorded answers: a text the program gave is compared, byte for byte, with the one kept in a file
   of the repository; when recording, the file is written instead. What changes from one run to the
   next (the work folder, a port) is replaced by a fixed word first.
     Snapshots := TSnapshots.Create('../../tests/expected', GetEnvironmentVariable('RECORD') = '1');
     Snapshots.Replace(WorkFolder, 'WORK');
     if not Snapshots.Matches('pages/home.txt', Text) then
       Log.Fail(Snapshots.Difference()); *)
unit testclient.snapshot;

interface

uses
  SysUtils, StrUtils, Generics.Collections, IO.Files, testclient.checks, testclient.site;

type
  TSnapshots = class
  private
    FFolder, FDifference: string;
    FRecording: Boolean;
    FActual, FStable: TList<string>;
  public
    constructor Create(const Folder: string; Recording: Boolean);
    { From now on Actual is written as Stable in every text; an Actual already there changes. }
    procedure Replace(const Actual, Stable: string);
    { The text with the replacements made. }
    function Clean(const Text: string): string;
    { True when the cleaned text is what the file Name of the folder holds. When recording it
      writes the file (and its folders) and is always true. }
    function Matches(const Name, Text: string): Boolean;
    { After a Matches that was false: where the two texts part, with the lines around. }
    function Difference: string;
    { What the file holds now ('' when it is not there). }
    function Recorded(const Name: string): string;
    property Recording: Boolean read FRecording;
    property Folder: string read FFolder;
  end;

{ Where Expected and Actual part: the number of the first different line and that line of each. }
function FirstDifference(const Expected, Actual: string): string;

implementation

constructor TSnapshots.Create(const Folder: string; Recording: Boolean);
begin
  FFolder := Folder;
  FRecording := Recording;
  FDifference := '';
  FActual := TList<string>.Create();
  FStable := TList<string>.Create();
end;

procedure TSnapshots.Replace(const Actual, Stable: string);
var
  Index: Int;
begin
  if Actual = '' then
    Exit;
  for Index := 0 to FActual.Count - 1 do
    if FStable[Index] = Stable then
    begin
      FActual[Index] := Actual;
      Exit;
    end;
  FActual.Add(Actual);
  FStable.Add(Stable);
end;

function TSnapshots.Clean(const Text: string): string;
var
  Index: Int;
begin
  Result := Text;
  for Index := 0 to FActual.Count - 1 do
    Result := ReplaceAll(Result, FActual[Index], FStable[Index]);
end;

function TSnapshots.Recorded(const Name: string): string;
begin
  Result := FileText(FFolder + '/' + Name);
end;

function LineAt(const Text: string; Start: Int): string;
var
  Stop: Int;
begin
  Stop := Start;
  while (Stop < Length(Text)) and (Text[Stop] <> 10) do
    Stop := Stop + 1;
  Result := Copy(Text, Start, Stop - Start);
end;

function FirstDifference(const Expected, Actual: string): string;
var
  Index, LineNumber, LineStart: Int;
begin
  Index := 0;
  LineNumber := 1;
  LineStart := 0;
  while (Index < Length(Expected)) and (Index < Length(Actual)) and (Expected[Index] = Actual[Index]) do
  begin
    if Expected[Index] = 10 then
    begin
      LineNumber := LineNumber + 1;
      LineStart := Index + 1;
    end;
    Index := Index + 1;
  end;
  if (Index = Length(Expected)) and (Index = Length(Actual)) then
    Exit('');
  Result := 'line ' + IntToStr(LineNumber) + ': expected "' + ShortText(LineAt(Expected, LineStart), 300)
    + '", got "' + ShortText(LineAt(Actual, LineStart), 300) + '"';
  if LineStart >= Length(Expected) then
    Result := Result + ' (the recorded text ends here, ' + IntToStr(Length(Expected)) + ' bytes; this one has '
      + IntToStr(Length(Actual)) + ')'
  else if LineStart >= Length(Actual) then
    Result := Result + ' (this text ends here, ' + IntToStr(Length(Actual)) + ' bytes; the recorded one has '
      + IntToStr(Length(Expected)) + ')';
end;

function TSnapshots.Matches(const Name, Text: string): Boolean;
var
  Cleaned, FileName, Expected: string;
begin
  Cleaned := Self.Clean(Text);
  FileName := FFolder + '/' + Name;
  FDifference := '';
  if FRecording then
  begin
    ForceDirectories(ExtractFileDir(FileName));
    PutFile(FileName, Cleaned);
    Exit(True);
  end;
  if GetFileKind(FileName) <> fkFile then
  begin
    FDifference := 'nothing is recorded as ' + Name + ' in ' + FFolder;
    Exit(False);
  end;
  Expected := FileText(FileName);
  Result := Expected = Cleaned;
  if not Result then
    FDifference := Name + ', ' + FirstDifference(Expected, Cleaned);
end;

function TSnapshots.Difference: string;
begin
  Result := FDifference;
end;

end.
