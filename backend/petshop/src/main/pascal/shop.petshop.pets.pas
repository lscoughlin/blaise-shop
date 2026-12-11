unit Shop.Petshop.Pets;

interface

uses Shop.Petshop.Shared, Shop.Resource, Json.Types, Shop.Persistence, Shop.Repository, Slog.Api;

type
  TPets = class(TResource)
  private
    FOwners: IOwnerRepository;
    FPets: IPetRepository;
    FVisits: IVisitRepository;
    FPetTypes: IPetTypeRepository;
    FVisitResource: IWebResource;
    FLogger: TLogger;
  public
    constructor Create(Persistence: TPersistenceService; const Owners: IOwnerRepository;
      const Pets: IPetRepository; const Visits: IVisitRepository;
      const PetTypes: IPetTypeRepository; const VisitResource: IWebResource; Logger: TLogger);
    function Bind(Routing: TRouting): IWebResource; override;
    procedure Load(Request: THttpRequest; Response: THttpResponse);
    procedure Insert(Request: THttpRequest; Response: THttpResponse);
    procedure Update(Request: THttpRequest; Response: THttpResponse);
    procedure ReadFields(const Body: TJSONObject; const Value: IPet);
  end;

function ProjectPet(const Pet: IPet; const Kind: IPetType; VisitsJson: TJSONArray): TJSONObject;

implementation

uses SysUtils, Shop.Petshop.Visits;

constructor TPets.Create(Persistence: TPersistenceService; const Owners: IOwnerRepository;
  const Pets: IPetRepository; const Visits: IVisitRepository;
  const PetTypes: IPetTypeRepository; const VisitResource: IWebResource; Logger: TLogger);
begin
  inherited Create(Persistence);
  FOwners := Owners;
  FPets := Pets;
  FVisits := Visits;
  FPetTypes := PetTypes;
  FVisitResource := VisitResource;
  FLogger := Logger;
end;

function TypeId(Body: TJSONObject): Int64;
var Value: TJSONData;
begin
  Value := Body.Find('typeId');
  if Value <> nil then
    case Value.JSONType of
      jtString: Exit(PositiveId(Value.AsString, 'typeId'));
      jtNumber: Exit(PositiveId(Value.AsJSON(), 'typeId'));
    end;
  raise EValidation.Create('typeId', 'Expected a pet type');
end;

function ProjectPet(const Pet: IPet; const Kind: IPetType; VisitsJson: TJSONArray): TJSONObject;
begin
  Result := NamedJson(Pet.Id, Pet.Name);
  if Pet.BirthDateIsNull() then Result.AddNull('birthDate')
  else Result.Add('birthDate', ClientDate(Pet.BirthDate));
  if Kind = nil then raise Exception.Create('Pet type missing for stored pet');
  Result.Add('type', NamedJson(Kind.Id, Kind.Name));
  Result.Add('visits', VisitsJson);
end;

function PetJson(const Value: IPet; const Kind: IPetType; const Visits: TVisitArray): TJSONObject;
var Visit: IVisit; VisitsJson: TJSONArray;
begin
  VisitsJson := TJSONArray.Create();
  for Visit in Visits do VisitsJson.Add(VisitJson(Visit));
  Result := ProjectPet(Value, Kind, VisitsJson);
end;

function TPets.Bind(Routing: TRouting): IWebResource;
begin
  Routing.Post('', @Self.Insert);
  Routing.Get('/{petId}', @Self.Load);
  Routing.Put('/{petId}', @Self.Update);
  Routing.Route('/{petId}/visits', FVisitResource);
  Result := Self;
end;

procedure TPets.ReadFields(const Body: TJSONObject; const Value: IPet);
var BirthDate: string; Kind: Int64;
begin
  Value.Name := TextField(Body, 'name', 255);
  Kind := TypeId(Body);
  if FPetTypes.FindById(Kind) = nil then
    raise EValidation.Create('typeId', 'Pet type not found');
  Value.TypeId := Kind;
  BirthDate := DateField(Body, 'birthDate', True);
  if BirthDate = '' then Value.ClearBirthDate()
  else Value.BirthDate := BirthDate;
end;

procedure TPets.Load(Request: THttpRequest; Response: THttpResponse);
var
  Pet: IPet;
  Kind: IPetType;
  Visits: TVisitArray;
begin
  Self.PersistenceService.Invoke(
    procedure(Event: TPersistenceEvent)
    begin
      Pet := FPets.FindByOwnerAndId(PathId(Request, 'ownerId'), PathId(Request, 'petId'));
      if Pet = nil then raise EMissing.Create('Pet not found for owner');
      Kind := FPetTypes.FindById(Pet.TypeId);
      Visits := FVisits.FindByPet(Pet.Id);
    end);
  Respond(Response, 200, PetJson(Pet, Kind, Visits));
end;

procedure TPets.Insert(Request: THttpRequest; Response: THttpResponse);
begin
  Self.PersistenceService.Invoke(
    procedure(Event: TPersistenceEvent)
    var Value: IPet; Owner: IOwner;
    begin
      Owner := FOwners.FindById(PathId(Request, 'ownerId'));
      if Owner = nil then raise EMissing.Create('Owner not found');
      Value := NewPet();
      Value.OwnerId := Owner.Id;
      ReadFields(RequestJson(Request), Value);
      Event.Insert(Value);
    end);
  Response.StatusCode := 204;
end;

procedure TPets.Update(Request: THttpRequest; Response: THttpResponse);
begin
  try
    Self.PersistenceService.Invoke(
      procedure(Event: TPersistenceEvent)
      var Value: IPet;
      begin
        Value := FPets.FindByOwnerAndId(PathId(Request, 'ownerId'), PathId(Request, 'petId'));
        if Value = nil then raise EMissing.Create('Pet not found for owner');
        ReadFields(RequestJson(Request), Value);
        Event.Update<IPet>(Value);
      end);
    Response.StatusCode := 204;
  except
    on E: EHttpError do raise;
    on E: Exception do
    begin
      FLogger.At(llError).Log(E, 'Pet update failed');
      Response.StatusCode := 500;
    end;
  end;
end;

end.
