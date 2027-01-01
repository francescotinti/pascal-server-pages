program TestRunner;

uses
  blaise.testing,
  blaise.testing.runner.text,
  Password.Tests,
  Qr.Tests,
  Oidc.Tests,
  Translate.Tests,
  Paths.Tests,
  RateLimit.Tests,
  Script.Tests,
  Engine.Tests,
  Http.Tests,
  Utf8.Tests,
  Cache.Tests,
  Session.Tests,
  Db.Tests,
  Number.Tests,
  Upload.Tests,
  Image.Tests,
  Beans.Tests,
  Controller.Tests,
  Config.Tests,
  Migrate.Tests,
  Log.Tests,
  Valid.Tests,
  Orm.Tests;

begin
  Halt(RunAll());
end.
