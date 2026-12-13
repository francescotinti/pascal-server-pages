{ Memory per spawned fiber does not come back after the fiber has ended.
  Usage: /usr/bin/time -f "%M KB" ./fiber_leak MODE COUNT
    MODE 0: the parent only sleeps, COUNT / 100 times (control)
    MODE 1: the parent spawns 100 children, then sleeps (FiberSleep(1)) until all of them have
            ended, and repeats until COUNT children have been spawned: at most 100 are alive
            at any time
  The program prints how many children ran to their end.
  Note: the parent must sleep, not yield. With FiberYield (or FiberSleep(0)) in the waiting loop
  the children never get to run and the program does not end. }
program fiber_leak;
uses SysUtils, async.fibers;
const
  Batch = 100;
var
  Mode, Rounds, Finished: Int;
procedure Child(Arg: Pointer);
begin
  Finished := Finished + 1;
end;
procedure Parent(Arg: Pointer);
var
  Spawned, Index: Int;
begin
  Spawned := 0;
  while Spawned < Rounds do
  begin
    if Mode = 1 then
    begin
      for Index := 1 to Batch do
        SpawnFiber(@Child, nil);
      Spawned := Spawned + Batch;
      while Finished < Spawned do
        FiberSleep(1);
    end
    else
    begin
      Spawned := Spawned + Batch;
      FiberSleep(1);
    end;
  end;
  WriteLn('children finished: ', Finished, ' of ', Spawned);
  Halt(0);
end;
begin
  Mode := StrToIntDef(ParamStr(1), 0);
  Rounds := StrToIntDef(ParamStr(2), 100000);
  Finished := 0;
  SpawnFiber(@Parent, nil);
  { one worker: Finished is a plain global, not safe with several }
  RunSchedulerMC(1);
end.
