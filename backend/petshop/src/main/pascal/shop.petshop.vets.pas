unit Shop.Petshop.Vets;

interface

uses Shop.Petshop.Shared, Shop.Resource, Shop.Persistence, Shop.Repository;

type
  TVets = class(TResource)
  private
    FVets: IVetRepository;
  public
    constructor Create(Persistence: TPersistenceService; const Vets: IVetRepository);
    function Bind(Routing: TRouting): IWebResource; override;
    procedure List(Request: THttpRequest; Response: THttpResponse);
  end;

implementation

uses Json.Types;

type TVetSpecialties = array of TSpecialtyArray;

constructor TVets.Create(Persistence: TPersistenceService; const Vets: IVetRepository);
begin
  inherited Create(Persistence);
  FVets := Vets;
end;

function TVets.Bind(Routing: TRouting): IWebResource;
begin
  Routing.Get('/api/vets', @Self.List);
  Result := Self;
end;

procedure TVets.List(Request: THttpRequest; Response: THttpResponse);
var
  Vets: TVetArray;
  Specialties: TVetSpecialties;
  I: Int;
  Value: IVet;
  Specialty: ISpecialty;
  Json, SpecialtiesJson: TJSONArray;
  VetJson: TJSONObject;
begin
  Self.PersistenceService.Invoke(
    procedure(Event: TPersistenceEvent)
    var Index: Int;
    begin
      Vets := FVets.FindAll();
      SetLength(Specialties, Length(Vets));
      for Index := 0 to Length(Vets) - 1 do
        Specialties[Index] := FVets.FindSpecialties(Vets[Index].Id);
    end);
  Json := TJSONArray.Create();
  for I := 0 to Length(Vets) - 1 do
  begin
    Value := Vets[I];
    VetJson := EntityJson(Value.Id);
    VetJson.Add('firstName', Value.FirstName);
    VetJson.Add('lastName', Value.LastName);
    SpecialtiesJson := TJSONArray.Create();
    for Specialty in Specialties[I] do
      SpecialtiesJson.Add(NamedJson(Specialty.Id, Specialty.Name));
    VetJson.Add('specialties', SpecialtiesJson);
    Json.Add(VetJson);
  end;
  Respond(Response, 200, Json);
end;

end.
