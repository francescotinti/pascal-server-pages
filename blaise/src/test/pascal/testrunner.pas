program TestRunner;

uses
  blaise.testing,
  blaise.testing.runner.text,
  Password.Tests,
  Translate.Tests,
  Paths.Tests,
  RateLimit.Tests,
  Script.Tests,
  Engine.Tests,
  Http.Tests,
  Session.Tests,
  Db.Tests,
  Number.Tests,
  Upload.Tests,
  Image.Tests,
  Beans.Tests;

begin
  Halt(RunAll());
end.
