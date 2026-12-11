unit Shop.Persistence.Tests;
interface
uses blaise.testing;
type
  TPersistenceTests = class(TTestCase)
  published
    procedure TestNewPetType;
    procedure TestFactoriesAndTransactionRequired;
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
procedure TPersistenceTests.TestFactoriesAndTransactionRequired;
var Owner: IOwner; Pet: IPet; Visit: IVisit; Owners: IOwnerRepository; Raised: Boolean;
begin
  Owner := NewOwner(); Owner.FirstName := 'Ada'; Owner.City := 'Paris';
  AssertTrue('new owner dirty', Owner.IsDirty()); AssertEquals('owner city', 'Paris', Owner.City);
  Pet := NewPet(); AssertTrue('birth date starts null', Pet.BirthDateIsNull());
  Pet.BirthDate := '2020-01-02'; AssertFalse('birth date assigned', Pet.BirthDateIsNull());
  Pet.ClearBirthDate(); AssertTrue('birth date cleared', Pet.BirthDateIsNull());
  Visit := NewVisit(); Visit.Description := 'Exam'; AssertEquals('visit description', 'Exam', Visit.Description);
  Owners := NewOwnerRepository(); Raised := False;
  try Owners.Update(Owner); except on E: ERepositoryTransaction do Raised := True; end;
  AssertTrue('writes require transaction', Raised);
end;
initialization
  RegisterTest(TPersistenceTests);
end.
