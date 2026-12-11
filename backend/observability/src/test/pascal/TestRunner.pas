program TestRunner;

uses Blaise.Testing, Blaise.Testing.Runner.Text, Shop.Observability.Tests;

begin
  Halt(RunAll());
end.
