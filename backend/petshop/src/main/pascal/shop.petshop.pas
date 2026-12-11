unit Shop.Petshop;

interface

uses Shop.Persistence, Shop.Repository, Shop.Resource;

type
  TPetshopServices = class
    Acquire: TAcquireConnection;
    Repositories: TPersistenceService;
    Owners: IOwnerRepository;
    Pets: IPetRepository;
    Visits: IVisitRepository;
    PetTypes: IPetTypeRepository;
    Vets: IVetRepository;
  end;

procedure BindPetshop(Routing: TRouting; Services: TPetshopServices);

implementation

uses SysUtils, DateUtils, Streams, Json.Types, Json.Reader, Generics.Collections, Sql.Types;

type
  EValidation = class(Exception)
    FieldName: string;
    constructor Create(const Field, Text: string);
  end;

  EMissing = class(Exception);

  TTransactionFilter = class(IWebFilter)
    Acquire: TAcquireConnection;
    procedure Filter(Request: THttpRequest; Response: THttpResponse; Next: HandlerMethod);
  end;

  TResource = class(IWebResource)
  protected
    Services: TPetshopServices;
    procedure AttachTransaction(Routing: TRouting);
    function Pet(OwnerId, PetId: Int64): IPet;
    function Owner(Id: Int64): IOwner;
    function PetJson(const Value: IPet): TJSONObject;
    function OwnerJson(const Value: IOwner): TJSONObject;
  public
    constructor Create(Dependencies: TPetshopServices);
    function Bind(Routing: TRouting): IWebResource; virtual; abstract;
  end;
  TOwners = class(TResource)
    function Bind(Routing: TRouting): IWebResource; override;
    procedure Search(Request: THttpRequest; Response: THttpResponse);
    procedure Load(Request: THttpRequest; Response: THttpResponse);
    procedure Insert(Request: THttpRequest; Response: THttpResponse);
    procedure Update(Request: THttpRequest; Response: THttpResponse);
  end;
  TPets = class(TResource)
    function Bind(Routing: TRouting): IWebResource; override;
    procedure Load(Request: THttpRequest; Response: THttpResponse);
    procedure Insert(Request: THttpRequest; Response: THttpResponse);
    procedure Update(Request: THttpRequest; Response: THttpResponse);
    procedure ReadFields(const Body: TJSONObject; const Value: IPet);
  end;
  TVisits = class(TResource)
    function Bind(Routing: TRouting): IWebResource; override;
    procedure Insert(Request: THttpRequest; Response: THttpResponse);
  end;
  TPetTypes = class(TResource)
    function Bind(Routing: TRouting): IWebResource; override;
    procedure List(Request: THttpRequest; Response: THttpResponse);
  end;
  TVets = class(TResource)
    function Bind(Routing: TRouting): IWebResource; override;
    procedure List(Request: THttpRequest; Response: THttpResponse);
  end;

constructor EValidation.Create(const Field, Text: string);
begin
  inherited Create(Text);
  FieldName := Field;
end;

procedure Respond(Response: THttpResponse; Status: Int; Value: TJSONData);
begin
  Response.StatusCode := Status;
  Response.SetHeader('Content-Type', 'application/json; charset=utf-8');
  Response.Body := TMemoryInputStream.Create(Value.AsJSON());
end;

procedure Fail(Response: THttpResponse; Status: Int; const Field, MessageText: string);
var
  Fields, Value, ErrorData: TJSONObject;
begin
  Value := TJSONObject.Create();
  Fields := TJSONObject.Create();
  if Field <> '' then
  begin
    ErrorData := TJSONObject.Create();
    ErrorData.Add('field', Field);
    ErrorData.Add('message', MessageText);
    Fields.Add(Field, ErrorData);
  end;
  Value.Add('fieldErrors', Fields);
  Value.Add('message', MessageText);
  Respond(Response, Status, Value);
end;

procedure TTransactionFilter.Filter(Request: THttpRequest; Response: THttpResponse;
  Next: HandlerMethod);
var Transaction: TRepositoryTransaction;
begin
  Transaction := TRepositoryTransaction.Create(Acquire, SqlNoDeadline());
  try
    try
      Next(Request, Response);
    except
      on E: EValidation do Fail(Response, 400, E.FieldName, E.Message);
      on E: EMissing do Fail(Response, 404, '', E.Message);
    end;
  except
    try Transaction.Rollback() except end;
    raise;
  end;
  if Response.StatusCode < 400 then Transaction.Commit()
  else Transaction.Rollback();
end;

function RequestJson(Request: THttpRequest): TJSONObject;
var
  Bytes: TMemoryOutputStream;
  Buffer: array[0..4095] of Byte;
  Count: Int;
  Value: TJSONData;
begin
  Bytes := TMemoryOutputStream.Create();
  if Request.Body <> nil then
    repeat
      Count := Request.Body.Read(@Buffer[0], Length(Buffer));
      if Count <= 0 then Break;
      Bytes.Write(@Buffer[0], Count);
    until False;
  try
    Value := GetJSON(Bytes.ToString());
  except
    raise EValidation.Create('', 'Expected a JSON object');
  end;
  if (Value = nil) or (Value.JSONType <> jtObject) then
    raise EValidation.Create('', 'Expected a JSON object');
  Result := TJSONObject(Value);
end;

function Digits(const Text: string): Boolean;
var I: Int;
begin
  if Text = '' then Exit(False);
  for I := 0 to Length(Text) - 1 do
    if (Text[I] < '0') or (Text[I] > '9') then Exit(False);
  Result := True;
end;

function PositiveId(const Text, Field: string): Int64;
begin
  if not Digits(Text) or not TryStrToInt64(Text, Result) or (Result < 1) then
    raise EValidation.Create(Field, 'Expected a positive integer');
end;

function PathId(Request: THttpRequest; const Field: string): Int64;
var Text: string;
begin
  if not Request.Parameters.TryGetValue(Field, Text) then
    raise EValidation.Create(Field, 'Missing route parameter');
  Result := PositiveId(Text, Field);
end;

function TextField(Body: TJSONObject; const Field: string; MaxLength: Int): string;
var Value: TJSONData;
begin
  Value := Body.Find(Field);
  if (Value = nil) or (Value.JSONType <> jtString) then
    raise EValidation.Create(Field, 'Expected a string');
  Result := Trim(Value.AsString);
  if (Result = '') or (Length(Result) > MaxLength) then
    raise EValidation.Create(Field, 'Value is empty or too long');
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

function DateField(Body: TJSONObject; const Field: string; Optional: Boolean): string;
var
  Value: TJSONData;
  Text, YearText, MonthText, DayText: string;
  Year, Month, Day: Int;
begin
  Value := Body.Find(Field);
  if Optional and ((Value = nil) or Value.IsNull()) then Exit('');
  Text := TextField(Body, Field, 10);
  if (Length(Text) <> 10) or (Text[4] <> '/') or (Text[7] <> '/') then
    raise EValidation.Create(Field, 'Expected a date in YYYY/MM/DD format');
  YearText := Copy(Text, 0, 4);
  MonthText := Copy(Text, 5, 2);
  DayText := Copy(Text, 8, 2);
  if not Digits(YearText) or not Digits(MonthText) or not Digits(DayText) then
    raise EValidation.Create(Field, 'Expected a valid date');
  Year := StrToInt(YearText);
  Month := StrToInt(MonthText);
  Day := StrToInt(DayText);
  if (Year < 1) or (Month < 1) or (Month > 12) or
    (Day < 1) or (Day > DaysInMonth(Year, Month)) then
    raise EValidation.Create(Field, 'Expected a valid date');
  Result := YearText + '-' + MonthText + '-' + DayText;
end;

function ClientDate(const ISO: string): string;
begin
  Result := Copy(ISO, 0, 4) + '/' + Copy(ISO, 5, 2) + '/' + Copy(ISO, 8, 2);
end;

function EntityJson(Id: Int64): TJSONObject;
begin
  Result := TJSONObject.Create();
  Result.Add('id', Id);
  Result.Add('isNew', False);
end;

function NamedJson(Id: Int64; const Name: string): TJSONObject;
begin
  Result := EntityJson(Id);
  Result.Add('name', Name);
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

constructor TResource.Create(Dependencies: TPetshopServices);
begin
  Services := Dependencies;
end;

procedure TResource.AttachTransaction(Routing: TRouting);
var Filter: TTransactionFilter;
begin
  Filter := TTransactionFilter.Create();
  Filter.Acquire := Services.Acquire;
  Routing.Filter('', Filter);
  Routing.Filter('/{routeTail:.*}', Filter);
end;

function TResource.Owner(Id: Int64): IOwner;
begin
  Result := Services.Owners.FindById(Id);
  if Result = nil then raise EMissing.Create('Owner not found');
end;

function TResource.Pet(OwnerId, PetId: Int64): IPet;
begin
  Result := Services.Pets.FindByOwnerAndId(OwnerId, PetId);
  if Result = nil then raise EMissing.Create('Pet not found for owner');
end;

function VisitJson(const Visit: IVisit): TJSONObject;
begin
  Result := EntityJson(Visit.Id);
  Result.Add('date', ClientDate(Visit.Date));
  Result.Add('description', Visit.Description);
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

function TResource.PetJson(const Value: IPet): TJSONObject;
var Kind: IPetType; Visit: IVisit; VisitsJson: TJSONArray;
begin
  Kind := Services.PetTypes.FindById(Value.TypeId);
  VisitsJson := TJSONArray.Create();
  for Visit in Services.Visits.FindByPet(Value.Id) do VisitsJson.Add(VisitJson(Visit));
  Result := ProjectPet(Value, Kind, VisitsJson);
end;

function TResource.OwnerJson(const Value: IOwner): TJSONObject;
var Owners: TOwnerArray; Pets: TPetArray; Visits: TVisitArray; Types: TPetTypeArray;
    Json: TJSONArray;
begin
  SetLength(Owners, 1);
  Owners[0] := Value;
  Pets := Services.Pets.FindByOwner(Value.Id);
  Visits := Services.Visits.FindByOwner(Value.Id);
  Types := Services.PetTypes.FindAll();
  Json := ProjectOwners(Owners, Pets, Visits, Types);
  Result := TJSONObject(Json.Extract(0));
end;

function TOwners.Bind(Routing: TRouting): IWebResource;
begin
  AttachTransaction(Routing);
  Routing.Get('/api/owners', procedure(Request: THttpRequest; Response: THttpResponse)
    begin Self.Search(Request, Response); end);
  Routing.Get('/api/owner/{ownerId}', procedure(Request: THttpRequest; Response: THttpResponse)
    begin Self.Load(Request, Response); end);
  Routing.Post('/api/owners', procedure(Request: THttpRequest; Response: THttpResponse)
    begin Self.Insert(Request, Response); end);
  Routing.Put('/api/owners/{ownerId}', procedure(Request: THttpRequest; Response: THttpResponse)
    begin Self.Update(Request, Response); end);
  Routing.Route('/api/owners/{ownerId}/pets', TPets.Create(Services));
  Result := Self;
end;

procedure TOwners.Search(Request: THttpRequest; Response: THttpResponse);
var Prefix: string; Owners: TOwnerArray; Pets: TPetArray; Visits: TVisitArray;
    Types: TPetTypeArray;
begin
  Prefix := '';
  Request.Query.TryGetValue('lastName', Prefix);
  Owners := Services.Owners.FindByLastName(Prefix);
  if Length(Owners) = 0 then
  begin
    Respond(Response, 200, TJSONArray.Create());
    Exit;
  end;
  Pets := Services.Pets.FindByOwnerPrefix(Prefix);
  Visits := Services.Visits.FindByOwnerPrefix(Prefix);
  Types := Services.PetTypes.FindAll();
  Respond(Response, 200, ProjectOwners(Owners, Pets, Visits, Types));
end;

procedure TOwners.Load(Request: THttpRequest; Response: THttpResponse);
begin
  Respond(Response, 200, OwnerJson(Owner(PathId(Request, 'ownerId'))));
end;

procedure TOwners.Insert(Request: THttpRequest; Response: THttpResponse);
var Value: IOwner; Writes: IRepository<IOwner>; Registry: TPersistenceService;
begin
  Value := NewOwner();
  OwnerFields(RequestJson(Request), Value);
  Registry := Services.Repositories;
  Writes := Registry.GetRepository<IOwner>();
  Writes.Insert(Value);
  Respond(Response, 201, OwnerJson(Value));
end;

procedure TOwners.Update(Request: THttpRequest; Response: THttpResponse);
var Value: IOwner; Writes: IRepository<IOwner>; Registry: TPersistenceService;
begin
  Value := Owner(PathId(Request, 'ownerId'));
  OwnerFields(RequestJson(Request), Value);
  Registry := Services.Repositories;
  Writes := Registry.GetRepository<IOwner>();
  Writes.Update(Value);
  Respond(Response, 200, OwnerJson(Value));
end;

function TPets.Bind(Routing: TRouting): IWebResource;
begin
  AttachTransaction(Routing);
  Routing.Post('', procedure(Request: THttpRequest; Response: THttpResponse)
    begin Self.Insert(Request, Response); end);
  Routing.Get('/{petId}', procedure(Request: THttpRequest; Response: THttpResponse)
    begin Self.Load(Request, Response); end);
  Routing.Put('/{petId}', procedure(Request: THttpRequest; Response: THttpResponse)
    begin Self.Update(Request, Response); end);
  Routing.Route('/{petId}/visits', TVisits.Create(Services));
  Result := Self;
end;

procedure TPets.ReadFields(const Body: TJSONObject; const Value: IPet);
var BirthDate: string; Kind: Int64;
begin
  Value.Name := TextField(Body, 'name', 255);
  Kind := TypeId(Body);
  if Services.PetTypes.FindById(Kind) = nil then
    raise EValidation.Create('typeId', 'Pet type not found');
  Value.TypeId := Kind;
  BirthDate := DateField(Body, 'birthDate', True);
  if BirthDate = '' then Value.ClearBirthDate()
  else Value.BirthDate := BirthDate;
end;

procedure TPets.Load(Request: THttpRequest; Response: THttpResponse);
begin
  Respond(Response, 200, PetJson(Pet(PathId(Request, 'ownerId'), PathId(Request, 'petId'))));
end;

procedure TPets.Insert(Request: THttpRequest; Response: THttpResponse);
var Value: IPet; Writes: IRepository<IPet>; Registry: TPersistenceService;
begin
  Value := NewPet();
  Value.OwnerId := Owner(PathId(Request, 'ownerId')).Id;
  ReadFields(RequestJson(Request), Value);
  Registry := Services.Repositories;
  Writes := Registry.GetRepository<IPet>();
  Writes.Insert(Value);
  Response.StatusCode := 204;
end;

procedure TPets.Update(Request: THttpRequest; Response: THttpResponse);
var Value: IPet; Writes: IRepository<IPet>; Registry: TPersistenceService;
begin
  Value := Pet(PathId(Request, 'ownerId'), PathId(Request, 'petId'));
  ReadFields(RequestJson(Request), Value);
  Registry := Services.Repositories;
  Writes := Registry.GetRepository<IPet>();
  Writes.Update(Value);
  Response.StatusCode := 204;
end;

function TVisits.Bind(Routing: TRouting): IWebResource;
begin
  AttachTransaction(Routing);
  Routing.Post('', procedure(Request: THttpRequest; Response: THttpResponse)
    begin Self.Insert(Request, Response); end);
  Result := Self;
end;

procedure TVisits.Insert(Request: THttpRequest; Response: THttpResponse);
var Value: IVisit; Body: TJSONObject; Writes: IRepository<IVisit>; Registry: TPersistenceService;
begin
  Value := NewVisit();
  Value.PetId := Pet(PathId(Request, 'ownerId'), PathId(Request, 'petId')).Id;
  Body := RequestJson(Request);
  Value.Date := DateField(Body, 'date', False);
  Value.Description := TextField(Body, 'description', 255);
  Registry := Services.Repositories;
  Writes := Registry.GetRepository<IVisit>();
  Writes.Insert(Value);
  Response.StatusCode := 204;
end;

function TPetTypes.Bind(Routing: TRouting): IWebResource;
begin
  AttachTransaction(Routing);
  Routing.Get('/api/pettypes', procedure(Request: THttpRequest; Response: THttpResponse)
    begin Self.List(Request, Response); end);
  Result := Self;
end;

procedure TPetTypes.List(Request: THttpRequest; Response: THttpResponse);
var Value: IPetType; Json: TJSONArray;
begin
  Json := TJSONArray.Create();
  for Value in Services.PetTypes.FindAll() do Json.Add(NamedJson(Value.Id, Value.Name));
  Respond(Response, 200, Json);
end;

function TVets.Bind(Routing: TRouting): IWebResource;
begin
  AttachTransaction(Routing);
  Routing.Get('/api/vets', procedure(Request: THttpRequest; Response: THttpResponse)
    begin Self.List(Request, Response); end);
  Result := Self;
end;

procedure TVets.List(Request: THttpRequest; Response: THttpResponse);
var
  Value: IVet;
  Specialty: ISpecialty;
  Json, SpecialtiesJson: TJSONArray;
  VetJson: TJSONObject;
begin
  Json := TJSONArray.Create();
  for Value in Services.Vets.FindAll() do
  begin
    VetJson := EntityJson(Value.Id);
    VetJson.Add('firstName', Value.FirstName);
    VetJson.Add('lastName', Value.LastName);
    SpecialtiesJson := TJSONArray.Create();
    for Specialty in Services.Vets.FindSpecialties(Value.Id) do
      SpecialtiesJson.Add(NamedJson(Specialty.Id, Specialty.Name));
    VetJson.Add('specialties', SpecialtiesJson);
    Json.Add(VetJson);
  end;
  Respond(Response, 200, Json);
end;

procedure BindPetshop(Routing: TRouting; Services: TPetshopServices);
begin
  Routing.Route('', TOwners.Create(Services));
  Routing.Route('', TPetTypes.Create(Services));
  Routing.Route('', TVets.Create(Services));
end;

end.
