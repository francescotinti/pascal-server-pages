(* The program under test: started on a port that is free, with its output in a file, and stopped the
   way a service manager stops it (SIGTERM). *)
unit testclient.site;

interface

uses
  SysUtils, StrUtils, Classes, Streams, Generics.Collections, IO.Process, IO.Files, Net.Sockets, testclient.http;

type
  ETestSite = class(Exception);

  TTestSite = class
  private
    FExecutable, FOutputFile: string;
    FOptions: TList<string>;
    FProcess: TSubprocess;
    FPort, FExitCode: Int;
  public
    { The option that tells the program its port: "--port=" by default, '' when it takes none. }
    PortOption: string;
    constructor Create(const Executable, OutputFile: string);
    { One argument of the command line, as it is ("--root=/a/folder"). }
    procedure Option(const Text: string);
    { A variable of the program's environment, on top of the ones of this program. }
    procedure Environment(const Name, Value: string);
    { Starts the program; raises ETestSite when it cannot run. }
    procedure Start;
    { Waits until GET Path gets an answer, whatever its status. False when the program ended or
      TimeoutMs went by first. }
    function WaitReady(const Path: string; TimeoutMs: Int): Boolean;
    function Running: Boolean;
    { SIGTERM, then waits for the end; the exit status (the one of the first stop, afterwards). }
    function Stop: Int;
    { What the program has written so far, output and errors together. }
    function Output: string;
    property Port: Int read FPort;
    property Executable: string read FExecutable;
  end;

{ A TCP port of 127.0.0.1 that nobody is listening on right now. }
function FreePort: Int;
{ The whole content of a file; '' when it is not there. }
function FileText(const FileName: string): string;
procedure PutFile(const FileName, Content: string);
{ The names of the files of a folder (not of its subfolders), in byte order; none when it is not there. }
function FilesIn(const Folder: string): TList<string>;
procedure PauseMs(Milliseconds: Int);

implementation

function c_usleep(Micros: UInt32): Int32; external name 'usleep';

procedure PauseMs(Milliseconds: Int);
begin
  c_usleep(UInt32(Milliseconds * 1000));
end;

function FreePort: Int;
var
  Handle: Int;
  Port: UInt16;
begin
  Handle := TcpListenEphemeral(INADDR_LOOPBACK, 1, Port);
  if Handle < 0 then
    raise ETestSite.Create('no free port on 127.0.0.1');
  Net.Sockets.Close(Handle);
  Result := Port;
end;

function FileText(const FileName: string): string;
begin
  Result := '';
  if GetFileKind(FileName) = fkFile then
    Result := ReadFile(FileName);
end;

procedure PutFile(const FileName, Content: string);
var
  Stream: TFileOutputStream;
begin
  ForceDirectories(ExtractFileDir(FileName));
  Stream := TFileOutputStream.Create(FileName);
  if Length(Content) > 0 then
    Stream.Write(Pointer(Content), Length(Content));
  Stream.Close();
end;

function FilesIn(const Folder: string): TList<string>;
var
  Entries: TList<TDirEntry>;
  Index: Int;
begin
  Result := TList<string>.Create();
  if GetFileKind(Folder) <> fkDirectory then
    Exit;
  Entries := ListDirectory(Folder);
  for Index := 0 to Entries.Count - 1 do
    if Entries[Index].Kind = fkFile then
      Result.Add(Entries[Index].Name);
end;

constructor TTestSite.Create(const Executable, OutputFile: string);
begin
  FExecutable := Executable;
  FOutputFile := OutputFile;
  FOptions := TList<string>.Create();
  { the output goes to a file through the shell, which then becomes the program (exec): the
    process we stop is the program itself, and a talkative one never fills a pipe }
  FProcess := TSubprocess.Create('/bin/sh');
  FPort := FreePort();
  FExitCode := -1;
  PortOption := '--port=';
end;

procedure TTestSite.Option(const Text: string);
begin
  FOptions.Add(Text);
end;

procedure TTestSite.Environment(const Name, Value: string);
var
  Variables: TDictionary<string, string>;
begin
  Variables := FProcess.Environment;
  Variables.SetItem(Name, Value);
end;

procedure TTestSite.Start;
var
  Index: Int;
begin
  if GetFileKind(FExecutable) <> fkFile then
    raise ETestSite.Create('there is no program ' + FExecutable + ': compile it first');
  ForceDirectories(ExtractFileDir(FOutputFile));
  FProcess.Args.Add('-c');
  FProcess.Args.Add('output="$1"; shift; exec "$@" > "$output" 2>&1');
  FProcess.Args.Add('sh');
  FProcess.Args.Add(FOutputFile);
  FProcess.Args.Add(FExecutable);
  for Index := 0 to FOptions.Count - 1 do
    FProcess.Args.Add(FOptions[Index]);
  if PortOption <> '' then
    FProcess.Args.Add(PortOption + IntToStr(FPort));
  FProcess.Start();
end;

function TTestSite.Running: Boolean;
begin
  Result := (FExitCode < 0) and FProcess.Running();
end;

function TTestSite.WaitReady(const Path: string; TimeoutMs: Int): Boolean;
var
  Waited: Int;
  Raw, Problem: string;
begin
  Waited := 0;
  while Waited <= TimeoutMs do
  begin
    if not Self.Running() then
      Exit(False);
    if Exchange(FPort, 'GET ' + Path + ' HTTP/1.1' + #13#10 + 'Host: 127.0.0.1' + #13#10
        + 'Connection: close' + #13#10#13#10, False, 5000, Raw, Problem) then
      Exit(True);
    PauseMs(50);
    Waited := Waited + 50;
  end;
  Result := False;
end;

function TTestSite.Stop: Int;
begin
  if FExitCode < 0 then
  begin
    if FProcess.Running() then
      FProcess.Terminate();
    FExitCode := FProcess.WaitForExit();
  end;
  Result := FExitCode;
end;

function TTestSite.Output: string;
begin
  Result := FileText(FOutputFile);
end;

end.
