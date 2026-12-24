(* Live tests for a web site: the compiled program is started on a free port and asked what a visitor
   would ask. A test is a published method of a TLiveTestCase; inside it, Check('title') opens a
   check and the expectations that follow belong to it:

     procedure TShopTests.Checkout;
     var
       Site: TTestSite;
       Browser: TTestBrowser;
     begin
       Site := Self.NewSite('./shop');
       Site.Option('--root=../www');
       Self.StartSite(Site, '/');
       Browser := Self.NewBrowser(Site);
       Self.Check('home: the list is empty');
       Browser.Get('/').ExpectStatus(200).ExpectText('Nothing yet');
       Self.Done();
     end;

   A failed expectation fails its check and the test, but the checks after it still run. The sites
   are stopped and the work folders removed when the method ends, however it ends.

   The tests run only when the environment has LIVETEST=1, so the test program of a site can stay
   among the ones "pasbuild test" runs without starting servers at every build. *)
unit testclient;

interface

uses
  SysUtils, StrUtils, Generics.Collections, IO.Files, blaise.testing, blaise.testing.runner.text,
  testclient.checks, testclient.http, testclient.browser, testclient.site;

type
  TLiveTestCase = class(TTestCase)
  private
    FLog: TCheckLog;
    FSites: TList<TTestSite>;
    FFolders: TList<string>;
    FDone: Boolean;
  protected
    procedure TearDown; override;
  public
    function Log: TCheckLog;
    procedure Check(const Title: string);
    { Fails the open check with Detail when Condition is false. }
    procedure Expect(Condition: Boolean; const Detail: string);
    procedure ExpectEquals(const Expected, Actual, What: string);
    procedure ExpectNumber(Expected, Actual: Int; const What: string);
    { A new empty folder under the work root, removed when the test ends (kept with LIVETEST_KEEP=1). }
    function NewFolder(const Name: string): string;
    { The same on a memory disk (/dev/shm) where there is one: for the database of a load test,
      which a disk that syncs slowly would decide instead of the program. With LIVETEST_WORK set,
      or without a memory disk, it is NewFolder. }
    function NewMemoryFolder(const Name: string): string;
    { A program to start; its output goes to a file of its own in a work folder. }
    function NewSite(const Executable: string): TTestSite;
    { Starts the site and waits until GET ReadyPath answers; fails the test when it does not. }
    procedure StartSite(Site: TTestSite; const ReadyPath: string);
    function NewBrowser(Site: TTestSite): TTestBrowser;
    { Closes the checks: fails the test when one of them failed. The last line of a test. }
    procedure Done;
  end;

{ Where the work folders are made: $LIVETEST_WORK, or else what the program set here, or else
  ~/.cache/livetest. }
procedure SetWorkRoot(const Folder: string);
function WorkRoot: string;
{ The folder of the running program (for a test: the target/ of its module). }
function ProgramFolder: string;

{ Runs the registered tests when LIVETEST=1 and returns the exit status; without it says that the
  tests were skipped and returns 0. The last line of the test program: Halt(RunLiveTests()). }
function RunLiveTests: Int;

implementation

function c_getpid: Int32; external name 'getpid';

var
  GWorkRoot: string = '';
  GFolders: Int = 0;

procedure SetWorkRoot(const Folder: string);
begin
  GWorkRoot := Folder;
end;

function WorkRoot: string;
begin
  Result := GetEnvironmentVariable('LIVETEST_WORK');
  if Result = '' then
    Result := GWorkRoot;
  if Result = '' then
    Result := GetEnvironmentVariable('HOME') + '/.cache/livetest';
end;

function ProgramFolder: string;
begin
  Result := ExtractFileDir(ExpandFileName(ParamStr(0)));
end;

function RunLiveTests: Int;
begin
  if GetEnvironmentVariable('LIVETEST') <> '1' then
  begin
    WriteLn('live tests skipped: they start the program and talk to it, run them with LIVETEST=1');
    Exit(0);
  end;
  Result := RunAll();
  if (Result = 0) and (TotalChecks() = 0) then
  begin
    { green without having tried anything is the worst answer a test can give }
    WriteLn('FAILED (no check ran)');
    Exit(1);
  end;
  if (Result = 0) and (TotalFailedChecks() = 0) then
    WriteLn('ALL OK (' + IntToStr(TotalChecks()) + ' checks)')
  else
    WriteLn('FAILED (' + IntToStr(TotalFailedChecks()) + ' of ' + IntToStr(TotalChecks()) + ' checks)');
end;

function TLiveTestCase.Log: TCheckLog;
begin
  if FLog = nil then
  begin
    FLog := TCheckLog.Create();
    FSites := TList<TTestSite>.Create();
    FFolders := TList<string>.Create();
    FDone := False;
  end;
  Result := FLog;
end;

procedure TLiveTestCase.Check(const Title: string);
begin
  Self.Log().Check(Title);
end;

procedure TLiveTestCase.Expect(Condition: Boolean; const Detail: string);
begin
  if not Condition then
    Self.Log().Fail(Detail);
end;

procedure TLiveTestCase.ExpectEquals(const Expected, Actual, What: string);
begin
  if Expected <> Actual then
    Self.Log().Fail(What + ': expected "' + ShortText(Expected, 300) + '", got "' + ShortText(Actual, 300) + '"');
end;

procedure TLiveTestCase.ExpectNumber(Expected, Actual: Int; const What: string);
begin
  if Expected <> Actual then
    Self.Log().Fail(What + ': expected ' + IntToStr(Expected) + ', got ' + IntToStr(Actual));
end;

function TLiveTestCase.NewFolder(const Name: string): string;
begin
  Self.Log();
  GFolders := GFolders + 1;
  Result := WorkRoot() + '/' + Name + '-' + IntToStr(c_getpid()) + '-' + IntToStr(GFolders);
  ForceDirectories(Result);
  FFolders.Add(Result);
end;

function TLiveTestCase.NewSite(const Executable: string): TTestSite;
begin
  Result := TTestSite.Create(Executable, Self.NewFolder('output') + '/output.txt');
  FSites.Add(Result);
end;

procedure TLiveTestCase.StartSite(Site: TTestSite; const ReadyPath: string);
begin
  Site.Start();
  if not Site.WaitReady(ReadyPath, 10000) then
    Self.Fail(Site.Executable + ' does not answer on port ' + IntToStr(Site.Port) + ': "'
      + ShortText(Site.Output(), 600) + '"');
end;

function TLiveTestCase.NewBrowser(Site: TTestSite): TTestBrowser;
begin
  Result := TTestBrowser.Create(Site.Port, Self.Log());
end;

procedure TLiveTestCase.Done;
var
  Failed: string;
begin
  Failed := Self.Log().Finish();
  FDone := True;
  if Failed <> '' then
    Self.Fail('failed checks: ' + ReplaceAll(Failed, #10, '; '));
end;

function TLiveTestCase.NewMemoryFolder(const Name: string): string;
begin
  if (GetEnvironmentVariable('LIVETEST_WORK') <> '') or not DirectoryExists('/dev/shm') then
    Exit(Self.NewFolder(Name));
  Self.Log();
  GFolders := GFolders + 1;
  Result := '/dev/shm/livetest-' + Name + '-' + IntToStr(c_getpid()) + '-' + IntToStr(GFolders);
  ForceDirectories(Result);
  FFolders.Add(Result);
end;

procedure TLiveTestCase.TearDown;
var
  Index: Int;
  Failed: string;
begin
  if FLog = nil then
    Exit;
  for Index := 0 to FSites.Count - 1 do
    FSites[Index].Stop();
  if GetEnvironmentVariable('LIVETEST_KEEP') = '' then
    for Index := 0 to FFolders.Count - 1 do
      DeleteTree(FFolders[Index])
  else
    for Index := 0 to FFolders.Count - 1 do
      WriteLn('kept: ' + FFolders[Index]);
  if not FDone then
  begin
    { the method ended without Done (an exception, or it was forgotten): the checks still count }
    Failed := FLog.Finish();
    if Failed <> '' then
      raise Exception.Create('failed checks: ' + ReplaceAll(Failed, #10, '; '));
  end;
end;

end.
