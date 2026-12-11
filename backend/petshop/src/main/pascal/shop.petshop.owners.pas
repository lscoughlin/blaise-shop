unit Shop.Petshop.Owners;

interface

uses Shop.Petshop.Shared, Shop.Resource, Json.Types, Shop.Persistence, Shop.Repository, Slog.Api;

type
  TOwners = class(TResource)
  private
    FOwners: IOwnerRepository;
    FPets: IPetRepository;
    FVisits: IVisitRepository;
    FPetTypes: IPetTypeRepository;
    FPetResource: IWebResource;
    FLogger: TLogger;
  public
    constructor Create(Persistence: TPersistenceService; const Owners: IOwnerRepository;
      const Pets: IPetRepository; const Visits: IVisitRepository;
      const PetTypes: IPetTypeRepository; const PetResource: IWebResource; Logger: TLogger);
    function Bind(Routing: TRouting): IWebResource; override;
    procedure Search(Request: THttpRequest; Response: THttpResponse);
    procedure Load(Request: THttpRequest; Response: THttpResponse);
    procedure Insert(Request: THttpRequest; Response: THttpResponse);
    procedure Update(Request: THttpRequest; Response: THttpResponse);
  end;

implementation

uses SysUtils, Generics.Collections, Shop.Petshop.Pets, Shop.Petshop.Visits;

constructor TOwners.Create(Persistence: TPersistenceService; const Owners: IOwnerRepository;
  const Pets: IPetRepository; const Visits: IVisitRepository;
  const PetTypes: IPetTypeRepository; const PetResource: IWebResource; Logger: TLogger);
begin
  inherited Create(Persistence);
  FOwners := Owners;
  FPets := Pets;
  FVisits := Visits;
  FPetTypes := PetTypes;
  FPetResource := PetResource;
  FLogger := Logger;
end;

procedure OwnerFields(Body: TJSONObject; const Value: IOwner);
begin
  Value.FirstName := TextField(Body, 'firstName', 255);
  Value.LastName := TextField(Body, 'lastName', 255);
  Value.Address := TextField(Body, 'address', 255);
  Value.City := TextField(Body, 'city', 255);
  Value.Telephone := TextField(Body, 'telephone', 10);
  if not Digits(Value.Telephone) then
    raise EValidation.Create('telephone', 'Enter one to ten digits');
end;

function ProjectOwner(const Value: IOwner; PetsJson: TJSONArray): TJSONObject;
begin
  Result := EntityJson(Value.Id);
  Result.Add('firstName', Value.FirstName);
  Result.Add('lastName', Value.LastName);
  Result.Add('address', Value.Address);
  Result.Add('city', Value.City);
  Result.Add('telephone', Value.Telephone);
  Result.Add('pets', PetsJson);
end;

function Group(Mapping: TDictionary<Int64, TJSONArray>; Id: Int64): TJSONArray;
begin
  if Mapping.TryGetValue(Id, Result) then Exit;
  Result := TJSONArray.Create();
  Mapping.Add(Id, Result);
end;

function ProjectOwners(const Owners: TOwnerArray; const Pets: TPetArray;
  const Visits: TVisitArray; const Types: TPetTypeArray): TJSONArray;
var
  VisitsByPet, PetsByOwner: TDictionary<Int64, TJSONArray>;
  TypesById: TDictionary<Int64, IPetType>;
  Owner: IOwner;
  Pet: IPet;
  Visit: IVisit;
  Kind: IPetType;
  PetData: TJSONObject;
begin
  VisitsByPet := TDictionary<Int64, TJSONArray>.Create();
  PetsByOwner := TDictionary<Int64, TJSONArray>.Create();
  TypesById := TDictionary<Int64, IPetType>.Create();
  for Kind in Types do TypesById.Add(Kind.Id, Kind);
  for Visit in Visits do Group(VisitsByPet, Visit.PetId).Add(VisitJson(Visit));
  for Pet in Pets do
  begin
    Kind := nil;
    TypesById.TryGetValue(Pet.TypeId, Kind);
    PetData := ProjectPet(Pet, Kind, Group(VisitsByPet, Pet.Id));
    Group(PetsByOwner, Pet.OwnerId).Add(PetData);
  end;
  Result := TJSONArray.Create();
  for Owner in Owners do Result.Add(ProjectOwner(Owner, Group(PetsByOwner, Owner.Id)));
end;

function OwnerJson(const Value: IOwner; const Pets: TPetArray;
  const Visits: TVisitArray; const Types: TPetTypeArray): TJSONObject;
var Owners: TOwnerArray; Json: TJSONArray;
begin
  SetLength(Owners, 1);
  Owners[0] := Value;
  Json := ProjectOwners(Owners, Pets, Visits, Types);
  Result := TJSONObject(Json.Extract(0));
end;

function TOwners.Bind(Routing: TRouting): IWebResource;
begin
  Routing.Get('/api/owners', @Self.Search);
  Routing.Get('/api/owner/{ownerId}', @Self.Load);
  Routing.Post('/api/owners', @Self.Insert);
  Routing.Put('/api/owners/{ownerId}', @Self.Update);
  Routing.Route('/api/owners/{ownerId}/pets', FPetResource);
  Result := Self;
end;

procedure TOwners.Search(Request: THttpRequest; Response: THttpResponse);
var
  Prefix: string;
  Owners: TOwnerArray;
  Pets: TPetArray;
  Visits: TVisitArray;
  Types: TPetTypeArray;
begin
  Prefix := '';
  Request.Query.TryGetValue('lastName', Prefix);
  Self.PersistenceService.Invoke(
    procedure(Event: TPersistenceEvent)
    begin
      Owners := FOwners.FindByLastName(Prefix);
      if Length(Owners) = 0 then Exit;
      Pets := FPets.FindByOwnerPrefix(Prefix);
      Visits := FVisits.FindByOwnerPrefix(Prefix);
      Types := FPetTypes.FindAll();
    end);
  Respond(Response, 200, ProjectOwners(Owners, Pets, Visits, Types));
end;

procedure TOwners.Load(Request: THttpRequest; Response: THttpResponse);
var
  Owner: IOwner;
  Pets: TPetArray;
  Visits: TVisitArray;
  Types: TPetTypeArray;
begin
  Self.PersistenceService.Invoke(
    procedure(Event: TPersistenceEvent)
    begin
      Owner := FOwners.FindById(PathId(Request, 'ownerId'));
      if Owner = nil then raise EMissing.Create('Owner not found');
      Pets := FPets.FindByOwner(Owner.Id);
      Visits := FVisits.FindByOwner(Owner.Id);
      Types := FPetTypes.FindAll();
    end);
  Respond(Response, 200, OwnerJson(Owner, Pets, Visits, Types));
end;

procedure TOwners.Insert(Request: THttpRequest; Response: THttpResponse);
var Value: IOwner;
begin
  try
    Self.PersistenceService.Invoke(
      procedure(Event: TPersistenceEvent)
      begin
        Value := NewOwner();
        OwnerFields(RequestJson(Request), Value);
        Event.Insert(Value);
      end);
    Respond(Response, 201, ProjectOwner(Value, TJSONArray.Create()));
  except
    on E: EHttpError do raise;
    on E: Exception do RespondFailure(Response, FLogger, E, 'Owner creation failed');
  end;
end;

procedure TOwners.Update(Request: THttpRequest; Response: THttpResponse);
var
  Owner: IOwner;
  Pets: TPetArray;
  Visits: TVisitArray;
  Types: TPetTypeArray;
begin
  Self.PersistenceService.Invoke(
    procedure(Event: TPersistenceEvent)
    begin
      Owner := FOwners.FindById(PathId(Request, 'ownerId'));
      if Owner = nil then raise EMissing.Create('Owner not found');
      OwnerFields(RequestJson(Request), Owner);
      Event.Update(Owner);
      Pets := FPets.FindByOwner(Owner.Id);
      Visits := FVisits.FindByOwner(Owner.Id);
      Types := FPetTypes.FindAll();
    end);
  Respond(Response, 200, OwnerJson(Owner, Pets, Visits, Types));
end;

end.
