(* Many visitors at once: a task run a number of times by a few threads. The task is a class of the
   test: Run(Index) does what one visitor does (its own TTestBrowser, created with a nil log) and
   keeps what it saw in a place of its own, one per index. The checks are made afterwards, by the
   thread of the test: the log of the checks is not for several threads. *)
unit testclient.load;

interface

uses
  SysUtils, Classes, Generics.Collections;

type
  TLoadTask = class
  public
    { What the visitor number Index (from 0) does. Called by several threads at once, each index once:
      write only to what belongs to that index. An exception ends that visitor and is counted. }
    procedure Run(Index: Int); virtual; abstract;
  end;

  { One thread takes the indexes First, First + Step, First + 2 * Step… }
  TLoadWorker = class(TThread)
  protected
    procedure Execute; override;
  public
    Task: TLoadTask;
    First, Step, Count, Failed: Int;
  end;

  { Visitors that are at work while the test does something else (stops the program, say). }
  TLoadRun = class
  private
    FWorkers: TList<TLoadWorker>;
  public
    { Waits for all of them; how many ended with an exception. }
    function Wait: Int;
  end;

{ Runs Task.Run(0) … Task.Run(Count - 1), Parallel at a time, and waits for all of them. Returns how
  many ended with an exception. }
function RunParallel(Task: TLoadTask; Count, Parallel: Int): Int;
{ The same without waiting: the visitors start, and Wait of what it returns waits for them. }
function StartParallel(Task: TLoadTask; Count, Parallel: Int): TLoadRun;

implementation

procedure TLoadWorker.Execute;
var
  Index: Int;
begin
  Index := First;
  while Index < Count do
  begin
    try
      Task.Run(Index);
    except
      Failed := Failed + 1;
    end;
    Index := Index + Step;
  end;
end;

function TLoadRun.Wait: Int;
var
  Index: Int;
begin
  Result := 0;
  for Index := 0 to FWorkers.Count - 1 do
  begin
    FWorkers[Index].WaitFor();
    Result := Result + FWorkers[Index].Failed;
  end;
end;

function RunParallel(Task: TLoadTask; Count, Parallel: Int): Int;
begin
  Result := StartParallel(Task, Count, Parallel).Wait();
end;

function StartParallel(Task: TLoadTask; Count, Parallel: Int): TLoadRun;
var
  Workers: TList<TLoadWorker>;
  Worker: TLoadWorker;
  Index: Int;
begin
  Result := TLoadRun.Create();
  if Parallel < 1 then
    Parallel := 1;
  if Parallel > Count then
    Parallel := Count;
  Workers := TList<TLoadWorker>.Create();
  Result.FWorkers := Workers;
  for Index := 0 to Parallel - 1 do
  begin
    Worker := TLoadWorker.Create(True);
    Worker.Task := Task;
    Worker.First := Index;
    Worker.Step := Parallel;
    Worker.Count := Count;
    Worker.Failed := 0;
    Workers.Add(Worker);
  end;
  for Index := 0 to Workers.Count - 1 do
    Workers[Index].Start();
end;

end.
