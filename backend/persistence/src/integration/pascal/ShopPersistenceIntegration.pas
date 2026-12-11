program ShopPersistenceIntegration;

{ Run against a migrated disposable database with SHOP_PG_HOST, SHOP_PG_PORT,
  SHOP_PG_USER, SHOP_PG_PASSWORD and SHOP_PG_DATABASE set. }
uses SysUtils, Generics.Collections, Sql.Client, Sql.Types, Sql.Pgsql, Pgsql.Proto.Startup,
  Shop.Repository, Shop.Persistence;

type ERollbackProbe = class(Exception);

var Params: TPgsqlConnectionParams; Connector: TPgsqlDriverConnector;
  Acquire: TAcquireConnection; PersistenceService: TPersistenceService;
  Owners: IOwnerRepository; Pets: IPetRepository; Visits: IVisitRepository; Types: IPetTypeRepository; Vets: IVetRepository;
  Owner, OtherOwner: IOwner; Pet, Loaded: IPet; TypeList: TPetTypeArray;
  OwnerList: TOwnerArray; PetList: TPetArray; Visit: IVisit; VisitList: TVisitArray;
  NewType, LoadedType: IPetType; Vet: IVet; VetList: TVetArray; I: Int; VetFound: Boolean;
  OwnerId, PetId: Int64;
  Entries: TList<TRepositoryEntry>;
  QueuedBoth, FlushFailed: Boolean;

procedure Check(Condition: Boolean; const Message: string);
begin if not Condition then raise Exception.Create(Message); end;

begin
  Params.Host := GetEnvironmentVariable('SHOP_PG_HOST');
  Params.Port := StrToInt(GetEnvironmentVariable('SHOP_PG_PORT'));
  Params.User := GetEnvironmentVariable('SHOP_PG_USER');
  Params.Password := GetEnvironmentVariable('SHOP_PG_PASSWORD');
  Params.Database := GetEnvironmentVariable('SHOP_PG_DATABASE');
  Params.SslMode := smDisable; Params.ConnectTimeoutMs := 10000;
  Params.RequireChannelBinding := False;
  Connector := TPgsqlDriverConnector.Create(Params, nil);
  Acquire := function(const Operation: TSqlOperation): TSqlConnection
    begin Result := SqlConnect(Connector, Operation); end;
  Owners := NewOwnerRepository(); Pets := NewPetRepository(); Visits := NewVisitRepository(); Types := NewPetTypeRepository(); Vets := NewVetRepository();
  Entries := TList<TRepositoryEntry>.Create();
  Entries.Add(OwnerRepositoryEntry(Owners));
  Entries.Add(PetRepositoryEntry(Pets));
  PersistenceService := TPersistenceService.Create(Acquire, Entries);
  try
    PersistenceService.Invoke(
      procedure(Event: TPersistenceEvent)
      begin
        TypeList := Types.FindAll(); Check(Length(TypeList) > 0, 'seeded pet type required');
        Owner := NewOwner(); Owner.FirstName := 'Rollback'; Owner.LastName := 'Integration%_Literal';
        Owner.Address := 'Test street'; Owner.City := 'Test'; Owner.Telephone := '123';
        Owners.Insert(Owner); OwnerId := Owner.Id; Check(OwnerId > 0, 'owner id');
        Check(not Owner.IsDirty(), 'owner clean after successful write');
        Owner.City := 'Changed'; Owners.Update(Owner); Owner.City := 'Test'; Owners.Update(Owner);
        Pet := NewPet(); Pet.OwnerId := OwnerId; Pet.TypeId := TypeList[0].Id; Pet.Name := 'Integration';
        Pet.ClearBirthDate(); Pets.Insert(Pet); PetId := Pet.Id;
        Loaded := Pets.FindByOwnerAndId(OwnerId,PetId);
        Check(Loaded <> nil, 'pet readable in transaction'); Check(Loaded.BirthDateIsNull(), 'SQL null round trip');
        Loaded.BirthDate := '2020-01-02'; Pets.Update(Loaded); Loaded.ClearBirthDate(); Pets.Update(Loaded);
        Check(not Loaded.IsDirty(), 'second update staged');
        Visit := NewVisit(); Visit.PetId := PetId; Visit.Date := '2020-02-01'; Visit.Description := 'Integration'; Visits.Insert(Visit);
        OtherOwner := NewOwner(); OtherOwner.FirstName := 'Other'; OtherOwner.LastName := 'IntegrationZZLiteral';
        OtherOwner.Address := 'Test street'; OtherOwner.City := 'Test'; OtherOwner.Telephone := '456'; Owners.Insert(OtherOwner);
        OwnerList := Owners.FindByLastName('integration%_'); PetList := Pets.FindByOwnerPrefix('integration%_');
        VisitList := Visits.FindByOwnerPrefix('integration%_');
        Check((Length(OwnerList) = 1) and (OwnerList[0].Id = OwnerId), 'literal case-insensitive owner prefix');
        Check((Length(PetList) = 1) and (PetList[0].Id = PetId), 'bounded pet query');
        Check((Length(VisitList) = 1) and (VisitList[0].Id = Visit.Id), 'bounded visit prefix query');
        VisitList := Visits.FindByOwner(OwnerId);
        Check((Length(VisitList) = 1) and (VisitList[0].Id = Visit.Id), 'bounded visit owner query');
        NewType := NewPetType(); NewType.Name := 'integration-type'; Types.Insert(NewType);
        LoadedType := Types.FindById(NewType.Id); Check(LoadedType <> nil, 'type insert/read');
        LoadedType.Name := 'integration-type-updated'; Types.Update(LoadedType);
        LoadedType := Types.FindById(NewType.Id); Check(LoadedType.Name = 'integration-type-updated', 'type update/read');
        Types.Delete(LoadedType); Check(Types.FindById(NewType.Id) = nil, 'type delete');
        Vet := NewVet(); Vet.FirstName := 'Integration'; Vet.LastName := 'Veterinarian'; Vets.Insert(Vet);
        Vet.LastName := 'Updated'; Vets.Update(Vet); VetList := Vets.FindAll(); VetFound := False;
        for I := 0 to Length(VetList)-1 do if (VetList[I].Id = Vet.Id) and (VetList[I].LastName = 'Updated') then VetFound := True;
        Check(VetFound, 'vet insert/update/read'); Vets.Delete(Vet);
        raise ERollbackProbe.Create('Abort after writing through multiple repositories');
      end);
    raise Exception.Create('Invoke did not propagate the rollback probe');
  except
    on E: ERollbackProbe do begin end;
  end;
  Check(Owner.Id = 0, 'rolled back generated owner id');
  PersistenceService.Invoke(
    procedure(Event: TPersistenceEvent)
    begin
      Check(Owners.FindById(OwnerId) = nil, 'owner rollback');
      Check(Pets.FindByOwnerAndId(OwnerId,PetId) = nil, 'pet rollback');
    end);

  Owner := NewOwner();
  Owner.FirstName := 'Queued'; Owner.LastName := 'Integration';
  Owner.Address := 'Test street'; Owner.City := 'Before flush'; Owner.Telephone := '123';
  PersistenceService.Invoke(
    procedure(Event: TPersistenceEvent)
    begin
      Event.Insert(Owner);
      Check(Owner.Id = 0, 'insert is queued during the callback');
    end);
  Check(Owner.Id > 0, 'flush assigned owner id before Invoke returned');
  Check(not Owner.IsDirty(), 'Invoke committed the owner baseline');

  Pet := NewPet();
  Pet.OwnerId := Owner.Id; Pet.TypeId := 0; Pet.Name := 'Invalid type';
  Pet.ClearBirthDate();
  QueuedBoth := False;
  FlushFailed := False;
  try
    PersistenceService.Invoke(
      procedure(Event: TPersistenceEvent)
      begin
        Owner.City := 'Uncommitted';
        Event.Update(Owner);
        Event.Insert(Pet);
        QueuedBoth := True;
      end);
  except
    on E: Exception do FlushFailed := True;
  end;
  Check(QueuedBoth and FlushFailed, 'Invoke propagated a flush failure after callback success');
  Check(Owner.IsDirty(), 'rollback preserved the owner edit');
  PersistenceService.Invoke(
    procedure(Event: TPersistenceEvent)
    var Saved: IOwner;
    begin
      Saved := Owners.FindById(Owner.Id);
      Check(Saved.City = 'Before flush', 'flush failure rolled back the preceding owner update');
      Event.Delete(Saved);
    end);
  WriteLn('Shop persistence integration passed');
end.
