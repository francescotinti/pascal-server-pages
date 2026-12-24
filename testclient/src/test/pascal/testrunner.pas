program TestRunner;

uses
  blaise.testing,
  blaise.testing.runner.text,
  testclient.tests;

begin
  Halt(RunAll());
end.
