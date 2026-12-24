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
    { The port to use instead of the free one chosen at creation: a program started again where the
      one before it was listening. Before Start. }
    procedure UsePort(Port: Int);
    { Starts the program; raises ETestSite when it cannot run. }
    procedure Start;
    { Waits until GET Path gets an answer, whatever its status. False when the program ended or
      TimeoutMs went by first. }
    function WaitReady(const Path: string; TimeoutMs: Int): Boolean;
    function Running: Boolean;
    { For a program that ends by itself (a refused start, a command): waits for its end and gives
      the exit status; -1 when TimeoutMs goes by first (the program is left running). }
    function WaitExit(TimeoutMs: Int): Int;
    { The process number of the program; -1 before Start. }
    function Pid: Int;
    { Sends a signal by its name ("HUP", "TERM", "KILL", "USR1"); False when it could not be sent. }
    function Signal(const Name: string): Boolean;
    { The memory the program holds right now (VmRSS of /proc), in kB; -1 where that cannot be read. }
    function MemoryKb: Int;
    { SIGTERM, then waits for the end; the exit status (the one of the first stop, afterwards). }
    function Stop: Int;
    { What the program has written so far, output and errors together. }
    function Output: string;
    property Port: Int read FPort;
    property Executable: string read FExecutable;
  end;

{ A TCP port of 127.0.0.1 that nobody is listening on right now. }
function FreePort: Int;
{ Waits until somebody listens on that port of 127.0.0.1 (a helper program that takes a moment to
  start); False when TimeoutMs goes by first. }
function WaitPort(Port, TimeoutMs: Int): Boolean;
{ The whole content of a file; '' when it is not there. }
function FileText(const FileName: string): string;
procedure PutFile(const FileName, Content: string);
{ The names of the files of a folder (not of its subfolders), in byte order; none when it is not there. }
function FilesIn(const Folder: string): TList<string>;
procedure PauseMs(Milliseconds: Int);
{ Runs a command to its end and gives what it wrote, output and then errors; Arguments[0] is the
  program, looked for in the PATH. ExitCode is -1 when it could not start. }
function CommandOutput(const Arguments: array of string; out ExitCode: Int): string;
{ The same, with the arguments in a list. }
function CommandOutputOf(Arguments: TList<string>; out ExitCode: Int): string;

implementation

function c_usleep(Micros: UInt32): Int32; external name 'usleep';

procedure PauseMs(Milliseconds: Int);
begin
  c_usleep(UInt32(Milliseconds * 1000));
end;

function CommandOutput(const Arguments: array of string; out ExitCode: Int): string;
var
  List: TList<string>;
  Index: Int;
begin
  List := TList<string>.Create();
  for Index := 0 to High(Arguments) do
    List.Add(Arguments[Index]);
  Result := CommandOutputOf(List, ExitCode);
end;

function CommandOutputOf(Arguments: TList<string>; out ExitCode: Int): string;
var
  Command: TSubprocess;
  Index: Int;
  Written, Errors: string;
begin
  Result := '';
  ExitCode := -1;
  if Arguments.Count = 0 then
    Exit;
  try
    { through env, which looks the program up in the PATH }
    Command := TSubprocess.Create('/usr/bin/env');
    for Index := 0 to Arguments.Count - 1 do
      Command.Args.Add(Arguments[Index]);
    Command.Start();
    Command.CloseInput();
    Command.ReadToEnd(Written, Errors);
    ExitCode := Command.WaitForExit();
    Result := Written + Errors;
  except
    on Problem: Exception do
      Result := Problem.Message;
  end;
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

function WaitPort(Port, TimeoutMs: Int): Boolean;
var
  Handle, Waited: Int;
begin
  Waited := 0;
  while Waited <= TimeoutMs do
  begin
    Handle := TcpConnectLocal(UInt16(Port));
    if Handle >= 0 then
    begin
      Net.Sockets.Close(Handle);
      Exit(True);
    end;
    PauseMs(50);
    Waited := Waited + 50;
  end;
  Result := False;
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

procedure TTestSite.UsePort(Port: Int);
begin
  FPort := Port;
end;

function TTestSite.WaitExit(TimeoutMs: Int): Int;
var
  Waited: Int;
begin
  Waited := 0;
  while Self.Running() and (Waited < TimeoutMs) do
  begin
    PauseMs(20);
    Waited := Waited + 20;
  end;
  if Self.Running() then
    Exit(-1);
  if FExitCode < 0 then
    FExitCode := FProcess.WaitForExit();
  Result := FExitCode;
end;

function TTestSite.Pid: Int;
begin
  Result := FProcess.Pid();
end;

function TTestSite.Signal(const Name: string): Boolean;
var
  ExitCode: Int;
begin
  Result := False;
  if not Self.Running() then
    Exit;
  CommandOutput(['kill', '-' + Name, IntToStr(Self.Pid())], ExitCode);
  Result := ExitCode = 0;
end;

function TTestSite.MemoryKb: Int;
var
  ExitCode, Start, Index: Int;
  Status, Digits: string;
begin
  Result := -1;
  if not Self.Running() then
    Exit;
  { through cat: a file of /proc says it is empty, and a plain read stops there }
  { a program just started has no memory of its own for a moment: asked again a few times }
  Start := -1;
  Index := 0;
  while (Start < 0) and (Index < 10) do
  begin
    if Index > 0 then
      PauseMs(20);
    Status := CommandOutput(['cat', '/proc/' + IntToStr(Self.Pid()) + '/status'], ExitCode);
    if ExitCode <> 0 then
      Exit;
    Start := Pos('VmRSS:', Status);
    Index := Index + 1;
  end;
  if Start < 0 then
    Exit;
  Digits := '';
  Index := Start + 6;
  while (Index < Length(Status)) and (Status[Index] <> 10) do
  begin
    if (Status[Index] >= 48) and (Status[Index] <= 57) then
      Digits := Digits + Copy(Status, Index, 1);
    Index := Index + 1;
  end;
  Result := StrToIntDef(Digits, -1);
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
