unit Shop.Petshop.PetTypes;

interface

uses Shop.Petshop.Shared, Shop.Resource, Shop.Persistence, Shop.Repository;

type
  TPetTypes = class(TResource)
  private
    FPetTypes: IPetTypeRepository;
  public
    constructor Create(Persistence: TPersistenceService; const PetTypes: IPetTypeRepository);
    function Bind(Routing: TRouting): IWebResource; override;
    procedure List(Request: THttpRequest; Response: THttpResponse);
  end;

implementation

uses Json.Types;

constructor TPetTypes.Create(Persistence: TPersistenceService; const PetTypes: IPetTypeRepository);
begin
  inherited Create(Persistence);
  FPetTypes := PetTypes;
end;

function TPetTypes.Bind(Routing: TRouting): IWebResource;
begin
  Routing.Get('/api/pettypes', @Self.List);
  Result := Self;
end;

procedure TPetTypes.List(Request: THttpRequest; Response: THttpResponse);
var
  Types: TPetTypeArray;
  Value: IPetType;
  Json: TJSONArray;
begin
  Self.PersistenceService.Invoke(
    procedure(Event: TPersistenceEvent)
    begin
      Types := FPetTypes.FindAll();
    end);
  Json := TJSONArray.Create();
  for Value in Types do Json.Add(NamedJson(Value.Id, Value.Name));
  Respond(Response, 200, Json);
end;

end.
