unit Shop.Persistence.Tests;
interface
uses blaise.testing;
type
  TPersistenceTests = class(TTestCase)
  published
    procedure TestNewPetType;
    procedure TestFactoriesAndTransactionRequired;
    procedure TestRepositoryRegistration;
    procedure TestProvidedRepositoryIsUsed;
  end;
implementation
uses Shop.Persistence, Shop.Repository;
type
  TOwnerProbe = class(TObject, IOwnerRepository)
    Inserted: IOwner;
    procedure Insert(const Entity: IOwner); procedure Update(const Entity: IOwner); procedure Delete(const Entity: IOwner);
    function FindById(Id: Int64): IOwner; function FindByLastName(const Prefix: string): TOwnerArray;
  end;
procedure TOwnerProbe.Insert(const Entity: IOwner); begin Inserted := Entity; end;
procedure TOwnerProbe.Update(const Entity: IOwner); begin end;
procedure TOwnerProbe.Delete(const Entity: IOwner); begin end;
function TOwnerProbe.FindById(Id: Int64): IOwner; begin Result := Inserted; end;
function TOwnerProbe.FindByLastName(const Prefix: string): TOwnerArray; begin SetLength(Result,0); end;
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
procedure TPersistenceTests.TestRepositoryRegistration;
var Service: TPersistenceService; Owners: IRepository<IOwner>; Pets: IRepository<IPet>;
  Owner: IOwner; Pet: IPet; Raised: Boolean;
begin
  Service := TPersistenceService.Create(); RegisterShopRepositories(Service);
  Owners := Service.GetRepository<IOwner>(); Pets := Service.GetRepository<IPet>();
  Owner := NewOwner(); Pet := NewPet(); Raised := False;
  try Owners.Insert(Owner); except on E: ERepositoryTransaction do Raised := True; end;
  AssertTrue('owner repository dispatch', Raised); Raised := False;
  try Pets.Insert(Pet); except on E: ERepositoryTransaction do Raised := True; end;
  AssertTrue('pet repository dispatch', Raised);
end;
procedure TPersistenceTests.TestProvidedRepositoryIsUsed;
var Service: TPersistenceService; Probe: TOwnerProbe; Owners: IOwnerRepository;
  Writes: IRepository<IOwner>; Owner: IOwner;
begin
  Service := TPersistenceService.Create(); Probe := TOwnerProbe.Create(); Owners := Probe;
  RegisterShopRepositories(Service, Owners, NewPetRepository(), NewVisitRepository(), NewPetTypeRepository(), NewVetRepository());
  Writes := Service.GetRepository<IOwner>(); Owner := NewOwner(); Writes.Insert(Owner);
  AssertTrue('write reaches the supplied repository', Owners.FindById(0) = Owner);
end;
initialization
  RegisterTest(TPersistenceTests);
end.
