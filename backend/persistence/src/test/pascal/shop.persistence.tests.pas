unit Shop.Persistence.Tests;
interface
uses blaise.testing;
type
  TPersistenceTests = class(TTestCase)
  published
    procedure TestNewPetType;
  end;
implementation
uses Shop.Persistence, Shop.Repository;
procedure TPersistenceTests.TestNewPetType;
var Item: IPetType; Tracked: IPersistable;
begin
  Item := NewPetType(); Item.Name := 'cat';
  AssertEquals('name', 'cat', Item.Name);
  AssertTrue('new value dirty', Item.IsDirty());
  Tracked := Item; AssertTrue('parent interface dispatch', Tracked.IsDirty());
end;
initialization
  RegisterTest(TPersistenceTests);
end.
