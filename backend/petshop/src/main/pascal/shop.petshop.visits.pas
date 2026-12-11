unit Shop.Petshop.Visits;

interface

uses Shop.Petshop.Shared, Shop.Resource, Json.Types, Shop.Persistence, Shop.Repository;

type
  TVisits = class(TResource)
  private
    FPets: IPetRepository;
  public
    constructor Create(Persistence: TPersistenceService; const Pets: IPetRepository);
    function Bind(Routing: TRouting): IWebResource; override;
    procedure Insert(Request: THttpRequest; Response: THttpResponse);
  end;

function VisitJson(const Visit: IVisit): TJSONObject;

implementation

constructor TVisits.Create(Persistence: TPersistenceService; const Pets: IPetRepository);
begin
  inherited Create(Persistence);
  FPets := Pets;
end;

function VisitJson(const Visit: IVisit): TJSONObject;
begin
  Result := EntityJson(Visit.Id);
  Result.Add('date', ClientDate(Visit.Date));
  Result.Add('description', Visit.Description);
end;

function TVisits.Bind(Routing: TRouting): IWebResource;
begin
  Routing.Post('', @Self.Insert);
  Result := Self;
end;

procedure TVisits.Insert(Request: THttpRequest; Response: THttpResponse);
begin
  Self.PersistenceService.Invoke(
    procedure(Event: TPersistenceEvent)
    var Value: IVisit; Pet: IPet; Body: TJSONObject;
    begin
      Pet := FPets.FindByOwnerAndId(PathId(Request, 'ownerId'), PathId(Request, 'petId'));
      if Pet = nil then raise EMissing.Create('Pet not found for owner');
      Value := NewVisit();
      Value.PetId := Pet.Id;
      Body := RequestJson(Request);
      Value.Date := DateField(Body, 'date', False);
      Value.Description := TextField(Body, 'description', 255);
      Event.Insert(Value);
    end);
  Response.StatusCode := 204;
end;

end.
