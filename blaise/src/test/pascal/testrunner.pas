program TestRunner;

uses
  blaise.testing,
  blaise.testing.runner.text,
  Password.Tests,
  Translate.Tests,
  Paths.Tests,
  RateLimit.Tests;

begin
  Halt(RunAll());
end.
