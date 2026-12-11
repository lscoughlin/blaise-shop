unit Shop.Persistence;

interface

uses Shop.Repository;

type
  IOwner = interface(IPersistable)
    function GetId: Int64; procedure SetId(Value: Int64);
    function GetFirstName: string; procedure SetFirstName(const Value: string);
    function GetLastName: string; procedure SetLastName(const Value: string);
    function GetAddress: string; procedure SetAddress(const Value: string);
    function GetCity: string; procedure SetCity(const Value: string);
    function GetTelephone: string; procedure SetTelephone(const Value: string);
    property Id: Int64 read GetId write SetId;
    property FirstName: string read GetFirstName write SetFirstName;
    property LastName: string read GetLastName write SetLastName;
    property Address: string read GetAddress write SetAddress;
    property City: string read GetCity write SetCity;
    property Telephone: string read GetTelephone write SetTelephone;
  end;
  IPet = interface(IPersistable)
    function GetId: Int64; procedure SetId(Value: Int64);
    function GetOwnerId: Int64; procedure SetOwnerId(Value: Int64);
    function GetTypeId: Int64; procedure SetTypeId(Value: Int64);
    function GetName: string; procedure SetName(const Value: string);
    function GetBirthDate: string; procedure SetBirthDate(const Value: string);
    function BirthDateIsNull: Boolean; procedure ClearBirthDate;
    property Id: Int64 read GetId write SetId;
    property OwnerId: Int64 read GetOwnerId write SetOwnerId;
    property TypeId: Int64 read GetTypeId write SetTypeId;
    property Name: string read GetName write SetName;
    property BirthDate: string read GetBirthDate write SetBirthDate;
  end;
  IVisit = interface(IPersistable)
    function GetId: Int64; procedure SetId(Value: Int64);
    function GetPetId: Int64; procedure SetPetId(Value: Int64);
    function GetDate: string; procedure SetDate(const Value: string);
    function GetDescription: string; procedure SetDescription(const Value: string);
    property Id: Int64 read GetId write SetId;
    property PetId: Int64 read GetPetId write SetPetId;
    property Date: string read GetDate write SetDate;
    property Description: string read GetDescription write SetDescription;
  end;
  IPetType = interface(IPersistable)
    function GetId: Int64; procedure SetId(Value: Int64);
    function GetName: string; procedure SetName(const Value: string);
    property Id: Int64 read GetId write SetId;
    property Name: string read GetName write SetName;
  end;
  IVet = interface(IPersistable)
    function GetId: Int64; procedure SetId(Value: Int64);
    function GetFirstName: string; procedure SetFirstName(const Value: string);
    function GetLastName: string; procedure SetLastName(const Value: string);
    property Id: Int64 read GetId write SetId;
    property FirstName: string read GetFirstName write SetFirstName;
    property LastName: string read GetLastName write SetLastName;
  end;
  ISpecialty = interface(IPersistable)
    function GetId: Int64; procedure SetId(Value: Int64);
    function GetName: string; procedure SetName(const Value: string);
    property Id: Int64 read GetId write SetId;
    property Name: string read GetName write SetName;
  end;
  TOwnerArray = array of IOwner;
  TPetArray = array of IPet;
  TVisitArray = array of IVisit;
  TPetTypeArray = array of IPetType;
  TVetArray = array of IVet;
  TSpecialtyArray = array of ISpecialty;
  IOwnerRepository = interface
    procedure Insert(const Entity: IOwner); procedure Update(const Entity: IOwner); procedure Delete(const Entity: IOwner);
    function FindById(Id: Int64): IOwner;
    function FindByLastName(const Prefix: string): TOwnerArray;
  end;
  IPetRepository = interface
    procedure Insert(const Entity: IPet); procedure Update(const Entity: IPet); procedure Delete(const Entity: IPet);
    function FindByOwnerAndId(OwnerId, PetId: Int64): IPet;
    function FindByOwner(OwnerId: Int64): TPetArray;
    function FindByOwnerPrefix(const Prefix: string): TPetArray;
  end;
  IVisitRepository = interface
    procedure Insert(const Entity: IVisit); procedure Update(const Entity: IVisit); procedure Delete(const Entity: IVisit);
    function FindByPet(PetId: Int64): TVisitArray;
    function FindByOwner(OwnerId: Int64): TVisitArray;
    function FindByOwnerPrefix(const Prefix: string): TVisitArray;
  end;
  IPetTypeRepository = interface
    procedure Insert(const Entity: IPetType); procedure Update(const Entity: IPetType); procedure Delete(const Entity: IPetType);
    function FindById(Id: Int64): IPetType;
    function FindAll: TPetTypeArray;
  end;
  IVetRepository = interface
    procedure Insert(const Entity: IVet); procedure Update(const Entity: IVet); procedure Delete(const Entity: IVet);
    function FindAll: TVetArray;
    function FindSpecialties(VetId: Int64): TSpecialtyArray;
  end;

function NewOwner: IOwner;
function NewOwnerRepository: IOwnerRepository;
function NewPet: IPet;
function NewPetRepository: IPetRepository;
function NewVisit: IVisit;
function NewVisitRepository: IVisitRepository;
function NewVet: IVet;
function NewVetRepository: IVetRepository;
procedure RegisterShopRepositories(const Service: TPersistenceService); overload;
procedure RegisterShopRepositories(const Service: TPersistenceService;
  const Owners: IOwnerRepository; const Pets: IPetRepository; const Visits: IVisitRepository;
  const Types: IPetTypeRepository; const Vets: IVetRepository); overload;
function NewPetType: IPetType;
function NewPetTypeRepository: IPetTypeRepository;

implementation

uses Sql.Client, Sql.Types, SysUtils;

type
  TOwnerWriteAdapter = class(TObject, IRepository<IOwner>)
    Repository: IOwnerRepository;
    procedure Insert(const Entity: IOwner); procedure Update(const Entity: IOwner); procedure Delete(const Entity: IOwner);
  end;
  TPetWriteAdapter = class(TObject, IRepository<IPet>)
    Repository: IPetRepository;
    procedure Insert(const Entity: IPet); procedure Update(const Entity: IPet); procedure Delete(const Entity: IPet);
  end;
  TVisitWriteAdapter = class(TObject, IRepository<IVisit>)
    Repository: IVisitRepository;
    procedure Insert(const Entity: IVisit); procedure Update(const Entity: IVisit); procedure Delete(const Entity: IVisit);
  end;
  TPetTypeWriteAdapter = class(TObject, IRepository<IPetType>)
    Repository: IPetTypeRepository;
    procedure Insert(const Entity: IPetType); procedure Update(const Entity: IPetType); procedure Delete(const Entity: IPetType);
  end;
  TVetWriteAdapter = class(TObject, IRepository<IVet>)
    Repository: IVetRepository;
    procedure Insert(const Entity: IVet); procedure Update(const Entity: IVet); procedure Delete(const Entity: IVet);
  end;
  TVet = class(TPersistable, IVet)
  private
    FId: ValueHolder<Int64>; FFirstName, FLastName: ValueHolder<string>;
  public
    constructor Create;
    function IsDirty: Boolean; procedure CommitFields; procedure RollbackFields;
    function GetId: Int64; procedure SetId(Value: Int64);
    function GetFirstName: string; procedure SetFirstName(const Value: string);
    function GetLastName: string; procedure SetLastName(const Value: string);
    procedure Load(Id: Int64; const FirstName, LastName: string);
    procedure StageInsert(Id: Int64); procedure StageUpdate;
  end;
  TSpecialty = class(TPersistable, ISpecialty)
  private
    FId: ValueHolder<Int64>; FName: ValueHolder<string>;
  public
    constructor Create;
    function IsDirty: Boolean; procedure CommitFields; procedure RollbackFields;
    function GetId: Int64; procedure SetId(Value: Int64);
    function GetName: string; procedure SetName(const Value: string);
    procedure Load(Id: Int64; const Name: string);
  end;
  TVetRepository = class(TObject, IVetRepository, IRepository<IVet>)
    procedure Insert(const Entity: IVet); procedure Update(const Entity: IVet); procedure Delete(const Entity: IVet);
    function FindAll: TVetArray; function FindSpecialties(VetId: Int64): TSpecialtyArray;
  end;
  TPet = class(TPersistable, IPet)
  private
    FId, FOwnerId, FTypeId: ValueHolder<Int64>;
    FName, FBirthDate: ValueHolder<string>;
  public
    constructor Create;
    function IsDirty: Boolean; procedure CommitFields; procedure RollbackFields;
    function GetId: Int64; procedure SetId(Value: Int64);
    function GetOwnerId: Int64; procedure SetOwnerId(Value: Int64);
    function GetTypeId: Int64; procedure SetTypeId(Value: Int64);
    function GetName: string; procedure SetName(const Value: string);
    function GetBirthDate: string; procedure SetBirthDate(const Value: string);
    function BirthDateIsNull: Boolean; procedure ClearBirthDate;
    procedure Load(Id, OwnerId, TypeId: Int64; const Name, BirthDate: string; DateNull: Boolean);
    procedure StageInsert(Id: Int64); procedure StageUpdate;
  end;
  TPetRepository = class(TObject, IPetRepository, IRepository<IPet>)
    procedure Insert(const Entity: IPet); procedure Update(const Entity: IPet); procedure Delete(const Entity: IPet);
    function FindByOwnerAndId(OwnerId, PetId: Int64): IPet;
    function FindByOwner(OwnerId: Int64): TPetArray;
    function FindByOwnerPrefix(const Prefix: string): TPetArray;
  end;
  TVisit = class(TPersistable, IVisit)
  private
    FId, FPetId: ValueHolder<Int64>;
    FDate, FDescription: ValueHolder<string>;
  public
    constructor Create;
    function IsDirty: Boolean; procedure CommitFields; procedure RollbackFields;
    function GetId: Int64; procedure SetId(Value: Int64);
    function GetPetId: Int64; procedure SetPetId(Value: Int64);
    function GetDate: string; procedure SetDate(const Value: string);
    function GetDescription: string; procedure SetDescription(const Value: string);
    procedure Load(Id, PetId: Int64; const VisitDate, Description: string);
    procedure StageInsert(Id: Int64); procedure StageUpdate;
  end;
  TVisitRepository = class(TObject, IVisitRepository, IRepository<IVisit>)
    procedure Insert(const Entity: IVisit); procedure Update(const Entity: IVisit); procedure Delete(const Entity: IVisit);
    function FindByPet(PetId: Int64): TVisitArray;
    function FindByOwner(OwnerId: Int64): TVisitArray;
    function FindByOwnerPrefix(const Prefix: string): TVisitArray;
  end;
  TOwner = class(TPersistable, IOwner)
  private
    FId: ValueHolder<Int64>;
    FFirstName, FLastName, FAddress, FCity, FTelephone: ValueHolder<string>;
  public
    constructor Create;
    function IsDirty: Boolean; procedure CommitFields; procedure RollbackFields;
    function GetId: Int64; procedure SetId(Value: Int64);
    function GetFirstName: string; procedure SetFirstName(const Value: string);
    function GetLastName: string; procedure SetLastName(const Value: string);
    function GetAddress: string; procedure SetAddress(const Value: string);
    function GetCity: string; procedure SetCity(const Value: string);
    function GetTelephone: string; procedure SetTelephone(const Value: string);
    procedure Load(Id: Int64; const FirstName, LastName, Address, City, Telephone: string);
    procedure StageInsert(Id: Int64);
    procedure StageUpdate;
  end;
  TOwnerRepository = class(TObject, IOwnerRepository, IRepository<IOwner>)
    procedure Insert(const Entity: IOwner);
    procedure Update(const Entity: IOwner);
    procedure Delete(const Entity: IOwner);
    function FindById(Id: Int64): IOwner;
    function FindByLastName(const Prefix: string): TOwnerArray;
  end;
  TPetType = class(TPersistable, IPetType)
  private
    FId: ValueHolder<Int64>;
    FName: ValueHolder<string>;
  public
    constructor Create;
    function IsDirty: Boolean; procedure CommitFields; procedure RollbackFields;
    function GetId: Int64; procedure SetId(Value: Int64);
    function GetName: string; procedure SetName(const Value: string);
    procedure Load(Id: Int64; const Name: string);
    procedure StageInsert(Id: Int64);
    procedure StageUpdate;
  end;
  TPetTypeRepository = class(TObject, IPetTypeRepository, IRepository<IPetType>)
    procedure Insert(const Entity: IPetType);
    procedure Update(const Entity: IPetType);
    procedure Delete(const Entity: IPetType);
    function FindById(Id: Int64): IPetType;
    function FindAll: TPetTypeArray;
  end;

function EqualInt64(const Left, Right: Int64): Boolean;
begin Result := Left = Right; end;
function EqualString(const Left, Right: string): Boolean;
begin Result := Left = Right; end;

function StringHolder: ValueHolder<string>;
begin Result := ValueHolder<string>.Create(function(const Left, Right: string): Boolean begin Result := Left = Right; end); end;
function IntHolder: ValueHolder<Int64>;
begin Result := ValueHolder<Int64>.Create(function(const Left, Right: Int64): Boolean begin Result := Left = Right; end); end;
function P1(const A: TSqlParam): TSqlParamArray;
begin SetLength(Result,1); Result[0] := A; end;
function P2(const A, B: TSqlParam): TSqlParamArray;
begin SetLength(Result,2); Result[0] := A; Result[1] := B; end;
function P3(const A, B, C: TSqlParam): TSqlParamArray;
begin SetLength(Result,3); Result[0] := A; Result[1] := B; Result[2] := C; end;
function P4(const A, B, C, D: TSqlParam): TSqlParamArray;
begin SetLength(Result,4); Result[0] := A; Result[1] := B; Result[2] := C; Result[3] := D; end;
function P5(const A, B, C, D, E: TSqlParam): TSqlParamArray;
begin SetLength(Result,5); Result[0] := A; Result[1] := B; Result[2] := C; Result[3] := D; Result[4] := E; end;

procedure TOwnerWriteAdapter.Insert(const Entity: IOwner); begin Repository.Insert(Entity); end;
procedure TOwnerWriteAdapter.Update(const Entity: IOwner); begin Repository.Update(Entity); end;
procedure TOwnerWriteAdapter.Delete(const Entity: IOwner); begin Repository.Delete(Entity); end;
procedure TPetWriteAdapter.Insert(const Entity: IPet); begin Repository.Insert(Entity); end;
procedure TPetWriteAdapter.Update(const Entity: IPet); begin Repository.Update(Entity); end;
procedure TPetWriteAdapter.Delete(const Entity: IPet); begin Repository.Delete(Entity); end;
procedure TVisitWriteAdapter.Insert(const Entity: IVisit); begin Repository.Insert(Entity); end;
procedure TVisitWriteAdapter.Update(const Entity: IVisit); begin Repository.Update(Entity); end;
procedure TVisitWriteAdapter.Delete(const Entity: IVisit); begin Repository.Delete(Entity); end;
procedure TPetTypeWriteAdapter.Insert(const Entity: IPetType); begin Repository.Insert(Entity); end;
procedure TPetTypeWriteAdapter.Update(const Entity: IPetType); begin Repository.Update(Entity); end;
procedure TPetTypeWriteAdapter.Delete(const Entity: IPetType); begin Repository.Delete(Entity); end;
procedure TVetWriteAdapter.Insert(const Entity: IVet); begin Repository.Insert(Entity); end;
procedure TVetWriteAdapter.Update(const Entity: IVet); begin Repository.Update(Entity); end;
procedure TVetWriteAdapter.Delete(const Entity: IVet); begin Repository.Delete(Entity); end;

procedure RegisterShopRepositories(const Service: TPersistenceService;
  const Owners: IOwnerRepository; const Pets: IPetRepository; const Visits: IVisitRepository;
  const Types: IPetTypeRepository; const Vets: IVetRepository);
var OwnerAdapter: TOwnerWriteAdapter; PetAdapter: TPetWriteAdapter;
  VisitAdapter: TVisitWriteAdapter; TypeAdapter: TPetTypeWriteAdapter; VetAdapter: TVetWriteAdapter;
  OwnerWrites: IRepository<IOwner>; PetWrites: IRepository<IPet>; VisitWrites: IRepository<IVisit>;
  TypeWrites: IRepository<IPetType>; VetWrites: IRepository<IVet>;
begin
  if (Owners = nil) or (Pets = nil) or (Visits = nil) or (Types = nil) or (Vets = nil) then
    raise ERepositoryRegistration.Create('Cannot register nil shop repositories');
  OwnerAdapter := TOwnerWriteAdapter.Create(); OwnerAdapter.Repository := Owners; OwnerWrites := OwnerAdapter;
  PetAdapter := TPetWriteAdapter.Create(); PetAdapter.Repository := Pets; PetWrites := PetAdapter;
  VisitAdapter := TVisitWriteAdapter.Create(); VisitAdapter.Repository := Visits; VisitWrites := VisitAdapter;
  TypeAdapter := TPetTypeWriteAdapter.Create(); TypeAdapter.Repository := Types; TypeWrites := TypeAdapter;
  VetAdapter := TVetWriteAdapter.Create(); VetAdapter.Repository := Vets; VetWrites := VetAdapter;
  Service.RegisterRepository<IOwner>(OwnerWrites); Service.RegisterRepository<IPet>(PetWrites);
  Service.RegisterRepository<IVisit>(VisitWrites); Service.RegisterRepository<IPetType>(TypeWrites);
  Service.RegisterRepository<IVet>(VetWrites);
end;
procedure RegisterShopRepositories(const Service: TPersistenceService);
begin
  RegisterShopRepositories(Service, NewOwnerRepository(), NewPetRepository(), NewVisitRepository(), NewPetTypeRepository(), NewVetRepository());
end;

constructor TVet.Create; begin inherited Create(); FId := IntHolder(); FFirstName := StringHolder(); FLastName := StringHolder(); end;
function TVet.IsDirty: Boolean; begin Result := FId.IsDirty() or FFirstName.IsDirty() or FLastName.IsDirty(); end;
procedure TVet.CommitFields; begin FId.Commit(); FFirstName.Commit(); FLastName.Commit(); end;
procedure TVet.RollbackFields; begin FId.Rollback(); FFirstName.Rollback(); FLastName.Rollback(); end;
function TVet.GetId: Int64; begin Result := FId.Value; end;
procedure TVet.SetId(Value: Int64); begin FId.Assign(Value); end;
function TVet.GetFirstName: string; begin Result := FFirstName.Value; end;
procedure TVet.SetFirstName(const Value: string); begin FFirstName.Assign(Value); end;
function TVet.GetLastName: string; begin Result := FLastName.Value; end;
procedure TVet.SetLastName(const Value: string); begin FLastName.Assign(Value); end;
procedure TVet.Load(Id: Int64; const FirstName, LastName: string); begin FId.Load(Id,False); FFirstName.Load(FirstName,False); FLastName.Load(LastName,False); end;
procedure TVet.StageUpdate; begin FFirstName.Stage(); FLastName.Stage(); end;
procedure TVet.StageInsert(Id: Int64); begin FId.Assign(Id); FId.StageGenerated(); StageUpdate(); end;
constructor TSpecialty.Create; begin inherited Create(); FId := IntHolder(); FName := StringHolder(); end;
function TSpecialty.IsDirty: Boolean; begin Result := FId.IsDirty() or FName.IsDirty(); end;
procedure TSpecialty.CommitFields; begin FId.Commit(); FName.Commit(); end;
procedure TSpecialty.RollbackFields; begin FId.Rollback(); FName.Rollback(); end;
function TSpecialty.GetId: Int64; begin Result := FId.Value; end;
procedure TSpecialty.SetId(Value: Int64); begin FId.Assign(Value); end;
function TSpecialty.GetName: string; begin Result := FName.Value; end;
procedure TSpecialty.SetName(const Value: string); begin FName.Assign(Value); end;
procedure TSpecialty.Load(Id: Int64; const Name: string); begin FId.Load(Id,False); FName.Load(Name,False); end;
function NewVetRepository: IVetRepository; begin Result := TVetRepository.Create(); end;
function NewVet: IVet; begin Result := TVet.Create(); end;
function TVetRepository.FindAll: TVetArray;
var Rows: TSqlRowSet; Row: TSqlRow; Id: Int64; FirstName, LastName: string; Item: TVet; N: Int; Args: TSqlParamArray;
begin
  SetLength(Result,0); SetLength(Args,0); Rows := RequireTransaction().Query('select id,first_name,last_name from vets order by last_name,first_name,id',Args);
  try for Row in Rows do begin
    if not Row.ReadInt64('id',Id) then raise Exception.Create('Missing vet id');
    if not Row.ReadString('first_name',FirstName) then raise Exception.Create('Missing vet first name');
    if not Row.ReadString('last_name',LastName) then raise Exception.Create('Missing vet last name');
    Item := TVet.Create(); Item.Load(Id,FirstName,LastName); N := Length(Result); SetLength(Result,N+1); Result[N] := Item; Row.Free();
  end; finally Rows.Close(); end;
end;
function TVetRepository.FindSpecialties(VetId: Int64): TSpecialtyArray;
var Rows: TSqlRowSet; Row: TSqlRow; Id: Int64; Name: string; Item: TSpecialty; N: Int; Args: TSqlParamArray;
begin
  SetLength(Result,0); Args := P1(SqlParam('vet',SqlInt64(VetId))); Rows := RequireTransaction().Query('select s.id,s.name from specialties s join vet_specialties vs on vs.specialty_id=s.id where vs.vet_id=:vet order by s.name,s.id',Args);
  try for Row in Rows do begin
    if not Row.ReadInt64('id',Id) then raise Exception.Create('Missing specialty id');
    if not Row.ReadString('name',Name) then raise Exception.Create('Missing specialty name');
    Item := TSpecialty.Create(); Item.Load(Id,Name); N := Length(Result); SetLength(Result,N+1); Result[N] := Item; Row.Free();
  end; finally Rows.Close(); end;
end;
procedure TVetRepository.Insert(const Entity: IVet);
var Rows: TSqlRowSet; Row: TSqlRow; Id: Int64; Found: Boolean; Args: TSqlParamArray;
begin
  Found := False; Args := P2(SqlParam('first',SqlText(Entity.FirstName)),SqlParam('last',SqlText(Entity.LastName))); Rows := RequireTransaction().Query('insert into vets(first_name,last_name) values (:first,:last) returning id',Args);
  try for Row in Rows do begin Found := Row.ReadInt64('id',Id); Row.Free(); end; finally Rows.Close(); end;
  if not Found then raise Exception.Create('Insert did not return a vet id'); TVet(Entity).StageInsert(Id); RegisterWrittenEntity(Entity);
end;
procedure TVetRepository.Update(const Entity: IVet);
var Item: TVet; Sql: string; Args: TSqlParamArray; N: Int; Outcome: TSqlCommandResult;
begin
  RequireTransaction(); Item := TVet(Entity); Sql := ''; SetLength(Args,0);
  if Item.FFirstName.IsDirty() then begin Sql := 'first_name=:first'; SetLength(Args,Length(Args)+1); Args[Length(Args)-1] := SqlParam('first',SqlText(Entity.FirstName)); end;
  if Item.FLastName.IsDirty() then begin if Sql <> '' then Sql := Sql+','; Sql := Sql+'last_name=:last'; SetLength(Args,Length(Args)+1); Args[Length(Args)-1] := SqlParam('last',SqlText(Entity.LastName)); end;
  if Sql = '' then Exit; N := Length(Args); SetLength(Args,N+1); Args[N] := SqlParam('id',SqlInt64(Entity.Id)); Outcome := RequireTransaction().Exec('update vets set '+Sql+' where id=:id',Args);
  if Outcome.HasRowsAffected and (Outcome.RowsAffected = 0) then raise Exception.Create('Vet not found');
  if Item.FFirstName.IsDirty() then Item.FFirstName.Stage(); if Item.FLastName.IsDirty() then Item.FLastName.Stage(); RegisterWrittenEntity(Entity);
end;
procedure TVetRepository.Delete(const Entity: IVet); var Args: TSqlParamArray; begin Args := P1(SqlParam('id',SqlInt64(Entity.Id))); RequireTransaction().Exec('delete from vets where id=:id',Args); end;

constructor TPet.Create;
begin inherited Create(); FId := IntHolder(); FOwnerId := IntHolder(); FTypeId := IntHolder(); FName := StringHolder(); FBirthDate := StringHolder(); end;
function TPet.IsDirty: Boolean; begin Result := FId.IsDirty() or FOwnerId.IsDirty() or FTypeId.IsDirty() or FName.IsDirty() or FBirthDate.IsDirty(); end;
procedure TPet.CommitFields; begin FId.Commit(); FOwnerId.Commit(); FTypeId.Commit(); FName.Commit(); FBirthDate.Commit(); end;
procedure TPet.RollbackFields; begin FId.Rollback(); FOwnerId.Rollback(); FTypeId.Rollback(); FName.Rollback(); FBirthDate.Rollback(); end;
function TPet.GetId: Int64; begin Result := FId.Value; end;
procedure TPet.SetId(Value: Int64); begin FId.Assign(Value); end;
function TPet.GetOwnerId: Int64; begin Result := FOwnerId.Value; end;
procedure TPet.SetOwnerId(Value: Int64); begin FOwnerId.Assign(Value); end;
function TPet.GetTypeId: Int64; begin Result := FTypeId.Value; end;
procedure TPet.SetTypeId(Value: Int64); begin FTypeId.Assign(Value); end;
function TPet.GetName: string; begin Result := FName.Value; end;
procedure TPet.SetName(const Value: string); begin FName.Assign(Value); end;
function TPet.GetBirthDate: string; begin Result := FBirthDate.Value; end;
procedure TPet.SetBirthDate(const Value: string); begin FBirthDate.Assign(Value); end;
function TPet.BirthDateIsNull: Boolean; begin Result := FBirthDate.IsNull; end;
procedure TPet.ClearBirthDate; begin FBirthDate.AssignNull(); end;
procedure TPet.Load(Id, OwnerId, TypeId: Int64; const Name, BirthDate: string; DateNull: Boolean);
begin FId.Load(Id, False); FOwnerId.Load(OwnerId, False); FTypeId.Load(TypeId, False); FName.Load(Name, False); FBirthDate.Load(BirthDate, DateNull); end;
procedure TPet.StageUpdate; begin FOwnerId.Stage(); FTypeId.Stage(); FName.Stage(); FBirthDate.Stage(); end;
procedure TPet.StageInsert(Id: Int64); begin FId.Assign(Id); FId.StageGenerated(); StageUpdate(); end;
function NewPet: IPet; begin Result := TPet.Create(); end;
function NewPetRepository: IPetRepository; begin Result := TPetRepository.Create(); end;

constructor TVisit.Create;
begin inherited Create(); FId := IntHolder(); FPetId := IntHolder(); FDate := StringHolder(); FDescription := StringHolder(); end;
function TVisit.IsDirty: Boolean; begin Result := FId.IsDirty() or FPetId.IsDirty() or FDate.IsDirty() or FDescription.IsDirty(); end;
procedure TVisit.CommitFields; begin FId.Commit(); FPetId.Commit(); FDate.Commit(); FDescription.Commit(); end;
procedure TVisit.RollbackFields; begin FId.Rollback(); FPetId.Rollback(); FDate.Rollback(); FDescription.Rollback(); end;
function TVisit.GetId: Int64; begin Result := FId.Value; end;
procedure TVisit.SetId(Value: Int64); begin FId.Assign(Value); end;
function TVisit.GetPetId: Int64; begin Result := FPetId.Value; end;
procedure TVisit.SetPetId(Value: Int64); begin FPetId.Assign(Value); end;
function TVisit.GetDate: string; begin Result := FDate.Value; end;
procedure TVisit.SetDate(const Value: string); begin FDate.Assign(Value); end;
function TVisit.GetDescription: string; begin Result := FDescription.Value; end;
procedure TVisit.SetDescription(const Value: string); begin FDescription.Assign(Value); end;
procedure TVisit.Load(Id, PetId: Int64; const VisitDate, Description: string);
begin FId.Load(Id, False); FPetId.Load(PetId, False); FDate.Load(VisitDate, False); FDescription.Load(Description, False); end;
procedure TVisit.StageUpdate; begin FPetId.Stage(); FDate.Stage(); FDescription.Stage(); end;
procedure TVisit.StageInsert(Id: Int64); begin FId.Assign(Id); FId.StageGenerated(); StageUpdate(); end;
function NewVisit: IVisit; begin Result := TVisit.Create(); end;
function NewVisitRepository: IVisitRepository; begin Result := TVisitRepository.Create(); end;

function ReadPet(Row: TSqlRow): IPet;
var Id, OwnerId, TypeId: Int64; Name, BirthDate: string; DateNull: Boolean; Item: TPet;
begin
  if not Row.ReadInt64('id', Id) then raise Exception.Create('Missing pet id');
  if not Row.ReadInt64('owner_id', OwnerId) then raise Exception.Create('Missing pet owner');
  if not Row.ReadInt64('type_id', TypeId) then raise Exception.Create('Missing pet type');
  if not Row.ReadString('name', Name) then raise Exception.Create('Missing pet name');
  BirthDate := ''; DateNull := not Row.ReadString('birth_date', BirthDate);
  Item := TPet.Create(); Item.Load(Id, OwnerId, TypeId, Name, BirthDate, DateNull); Result := Item;
end;
function TPetRepository.FindByOwnerAndId(OwnerId, PetId: Int64): IPet;
var Rows: TSqlRowSet; Row: TSqlRow; Args: TSqlParamArray;
begin
  Result := nil; Args := P2(SqlParam('owner',SqlInt64(OwnerId)),SqlParam('id',SqlInt64(PetId))); Rows := RequireTransaction().Query('select id,owner_id,type_id,name,cast(birth_date as text) as birth_date from pets where owner_id=:owner and id=:id', Args);
  try for Row in Rows do begin Result := ReadPet(Row); Row.Free(); end; finally Rows.Close(); end;
end;
function TPetRepository.FindByOwner(OwnerId: Int64): TPetArray;
var Rows: TSqlRowSet; Row: TSqlRow; N: Int; Args: TSqlParamArray;
begin
  SetLength(Result,0); Args := P1(SqlParam('owner',SqlInt64(OwnerId))); Rows := RequireTransaction().Query('select id,owner_id,type_id,name,cast(birth_date as text) as birth_date from pets where owner_id=:owner order by id', Args);
  try for Row in Rows do begin N := Length(Result); SetLength(Result,N+1); Result[N] := ReadPet(Row); Row.Free(); end; finally Rows.Close(); end;
end;
function TPetRepository.FindByOwnerPrefix(const Prefix: string): TPetArray;
var Rows: TSqlRowSet; Row: TSqlRow; N: Int; Args: TSqlParamArray;
begin
  SetLength(Result,0); Args := P1(SqlParam('prefix',SqlText(Prefix)));
  Rows := RequireTransaction().Query('select p.id,p.owner_id,p.type_id,p.name,cast(p.birth_date as text) as birth_date from pets p join owners o on o.id=p.owner_id where lower(left(o.last_name,char_length(:prefix)))=lower(:prefix) order by p.owner_id,p.id', Args);
  try for Row in Rows do begin N := Length(Result); SetLength(Result,N+1); Result[N] := ReadPet(Row); Row.Free(); end; finally Rows.Close(); end;
end;
function PetDate(const Entity: IPet): TSqlValue;
begin if Entity.BirthDateIsNull() then Result := SqlNull(skText) else Result := SqlText(Entity.BirthDate); end;
procedure TPetRepository.Insert(const Entity: IPet);
var Rows: TSqlRowSet; Row: TSqlRow; Id: Int64; Found: Boolean; Args: TSqlParamArray;
begin
  Found := False; Args := P4(SqlParam('owner',SqlInt64(Entity.OwnerId)),SqlParam('type',SqlInt64(Entity.TypeId)),SqlParam('name',SqlText(Entity.Name)),SqlParam('birth',PetDate(Entity))); Rows := RequireTransaction().Query('insert into pets(owner_id,type_id,name,birth_date) values (:owner,:type,:name,cast(:birth as date)) returning id', Args);
  try for Row in Rows do begin Found := Row.ReadInt64('id',Id); Row.Free(); end; finally Rows.Close(); end;
  if not Found then raise Exception.Create('Insert did not return a pet id');
  TPet(Entity).StageInsert(Id); RegisterWrittenEntity(Entity);
end;
procedure TPetRepository.Update(const Entity: IPet);
var Item: TPet; Sql: string; Args: TSqlParamArray; N: Int; Outcome: TSqlCommandResult;
begin
  RequireTransaction(); Item := TPet(Entity); Sql := ''; SetLength(Args,0);
  if Item.FOwnerId.IsDirty() then begin Sql := 'owner_id=:owner'; SetLength(Args,Length(Args)+1); Args[Length(Args)-1] := SqlParam('owner',SqlInt64(Entity.OwnerId)); end;
  if Item.FTypeId.IsDirty() then begin if Sql <> '' then Sql := Sql+','; Sql := Sql+'type_id=:type'; SetLength(Args,Length(Args)+1); Args[Length(Args)-1] := SqlParam('type',SqlInt64(Entity.TypeId)); end;
  if Item.FName.IsDirty() then begin if Sql <> '' then Sql := Sql+','; Sql := Sql+'name=:name'; SetLength(Args,Length(Args)+1); Args[Length(Args)-1] := SqlParam('name',SqlText(Entity.Name)); end;
  if Item.FBirthDate.IsDirty() then begin if Sql <> '' then Sql := Sql+','; Sql := Sql+'birth_date=cast(:birth as date)'; SetLength(Args,Length(Args)+1); Args[Length(Args)-1] := SqlParam('birth',PetDate(Entity)); end;
  if Sql = '' then Exit; N := Length(Args); SetLength(Args,N+1); Args[N] := SqlParam('id',SqlInt64(Entity.Id));
  Outcome := RequireTransaction().Exec('update pets set '+Sql+' where id=:id',Args);
  if Outcome.HasRowsAffected and (Outcome.RowsAffected = 0) then raise Exception.Create('Pet not found');
  if Item.FOwnerId.IsDirty() then Item.FOwnerId.Stage(); if Item.FTypeId.IsDirty() then Item.FTypeId.Stage();
  if Item.FName.IsDirty() then Item.FName.Stage(); if Item.FBirthDate.IsDirty() then Item.FBirthDate.Stage(); RegisterWrittenEntity(Entity);
end;
procedure TPetRepository.Delete(const Entity: IPet);
var Args: TSqlParamArray; begin Args := P1(SqlParam('id',SqlInt64(Entity.Id))); RequireTransaction().Exec('delete from pets where id=:id', Args); end;

function ReadVisit(Row: TSqlRow): IVisit;
var Id, PetId: Int64; VisitDate, Description: string; Item: TVisit;
begin
  if not Row.ReadInt64('id',Id) then raise Exception.Create('Missing visit id');
  if not Row.ReadInt64('pet_id',PetId) then raise Exception.Create('Missing visit pet');
  if not Row.ReadString('visit_date',VisitDate) then raise Exception.Create('Missing visit date');
  if not Row.ReadString('description',Description) then raise Exception.Create('Missing visit description');
  Item := TVisit.Create(); Item.Load(Id,PetId,VisitDate,Description); Result := Item;
end;
function TVisitRepository.FindByPet(PetId: Int64): TVisitArray;
var Rows: TSqlRowSet; Row: TSqlRow; N: Int; Args: TSqlParamArray;
begin
  SetLength(Result,0); Args := P1(SqlParam('pet',SqlInt64(PetId))); Rows := RequireTransaction().Query('select id,pet_id,cast(visit_date as text) as visit_date,description from visits where pet_id=:pet order by visit_date,id', Args);
  try for Row in Rows do begin N := Length(Result); SetLength(Result,N+1); Result[N] := ReadVisit(Row); Row.Free(); end; finally Rows.Close(); end;
end;
function TVisitRepository.FindByOwner(OwnerId: Int64): TVisitArray;
var Rows: TSqlRowSet; Row: TSqlRow; N: Int; Args: TSqlParamArray;
begin
  SetLength(Result,0); Args := P1(SqlParam('owner',SqlInt64(OwnerId)));
  Rows := RequireTransaction().Query('select v.id,v.pet_id,cast(v.visit_date as text) as visit_date,v.description from visits v join pets p on p.id=v.pet_id where p.owner_id=:owner order by v.pet_id,v.id', Args);
  try for Row in Rows do begin N := Length(Result); SetLength(Result,N+1); Result[N] := ReadVisit(Row); Row.Free(); end; finally Rows.Close(); end;
end;
function TVisitRepository.FindByOwnerPrefix(const Prefix: string): TVisitArray;
var Rows: TSqlRowSet; Row: TSqlRow; N: Int; Args: TSqlParamArray;
begin
  SetLength(Result,0); Args := P1(SqlParam('prefix',SqlText(Prefix)));
  Rows := RequireTransaction().Query('select v.id,v.pet_id,cast(v.visit_date as text) as visit_date,v.description from visits v join pets p on p.id=v.pet_id join owners o on o.id=p.owner_id where lower(left(o.last_name,char_length(:prefix)))=lower(:prefix) order by v.pet_id,v.id', Args);
  try for Row in Rows do begin N := Length(Result); SetLength(Result,N+1); Result[N] := ReadVisit(Row); Row.Free(); end; finally Rows.Close(); end;
end;
procedure TVisitRepository.Insert(const Entity: IVisit);
var Rows: TSqlRowSet; Row: TSqlRow; Id: Int64; Found: Boolean; Args: TSqlParamArray;
begin
  Found := False; Args := P3(SqlParam('pet',SqlInt64(Entity.PetId)),SqlParam('date',SqlText(Entity.Date)),SqlParam('description',SqlText(Entity.Description))); Rows := RequireTransaction().Query('insert into visits(pet_id,visit_date,description) values (:pet,cast(:date as date),:description) returning id', Args);
  try for Row in Rows do begin Found := Row.ReadInt64('id',Id); Row.Free(); end; finally Rows.Close(); end;
  if not Found then raise Exception.Create('Insert did not return a visit id'); TVisit(Entity).StageInsert(Id); RegisterWrittenEntity(Entity);
end;
procedure TVisitRepository.Update(const Entity: IVisit);
var Item: TVisit; Sql: string; Args: TSqlParamArray; N: Int; Outcome: TSqlCommandResult;
begin
  RequireTransaction(); Item := TVisit(Entity); Sql := ''; SetLength(Args,0);
  if Item.FPetId.IsDirty() then begin Sql := 'pet_id=:pet'; SetLength(Args,Length(Args)+1); Args[Length(Args)-1] := SqlParam('pet',SqlInt64(Entity.PetId)); end;
  if Item.FDate.IsDirty() then begin if Sql <> '' then Sql := Sql+','; Sql := Sql+'visit_date=cast(:date as date)'; SetLength(Args,Length(Args)+1); Args[Length(Args)-1] := SqlParam('date',SqlText(Entity.Date)); end;
  if Item.FDescription.IsDirty() then begin if Sql <> '' then Sql := Sql+','; Sql := Sql+'description=:description'; SetLength(Args,Length(Args)+1); Args[Length(Args)-1] := SqlParam('description',SqlText(Entity.Description)); end;
  if Sql = '' then Exit; N := Length(Args); SetLength(Args,N+1); Args[N] := SqlParam('id',SqlInt64(Entity.Id));
  Outcome := RequireTransaction().Exec('update visits set '+Sql+' where id=:id',Args);
  if Outcome.HasRowsAffected and (Outcome.RowsAffected = 0) then raise Exception.Create('Visit not found');
  if Item.FPetId.IsDirty() then Item.FPetId.Stage(); if Item.FDate.IsDirty() then Item.FDate.Stage(); if Item.FDescription.IsDirty() then Item.FDescription.Stage(); RegisterWrittenEntity(Entity);
end;
procedure TVisitRepository.Delete(const Entity: IVisit);
var Args: TSqlParamArray; begin Args := P1(SqlParam('id',SqlInt64(Entity.Id))); RequireTransaction().Exec('delete from visits where id=:id',Args); end;

constructor TOwner.Create;
begin
  inherited Create(); FId := IntHolder(); FFirstName := StringHolder(); FLastName := StringHolder();
  FAddress := StringHolder(); FCity := StringHolder(); FTelephone := StringHolder();
end;
function TOwner.IsDirty: Boolean;
begin Result := FId.IsDirty() or FFirstName.IsDirty() or FLastName.IsDirty() or FAddress.IsDirty() or FCity.IsDirty() or FTelephone.IsDirty(); end;
procedure TOwner.CommitFields;
begin FId.Commit(); FFirstName.Commit(); FLastName.Commit(); FAddress.Commit(); FCity.Commit(); FTelephone.Commit(); end;
procedure TOwner.RollbackFields;
begin FId.Rollback(); FFirstName.Rollback(); FLastName.Rollback(); FAddress.Rollback(); FCity.Rollback(); FTelephone.Rollback(); end;
function TOwner.GetId: Int64; begin Result := FId.Value; end;
procedure TOwner.SetId(Value: Int64); begin FId.Assign(Value); end;
function TOwner.GetFirstName: string; begin Result := FFirstName.Value; end;
procedure TOwner.SetFirstName(const Value: string); begin FFirstName.Assign(Value); end;
function TOwner.GetLastName: string; begin Result := FLastName.Value; end;
procedure TOwner.SetLastName(const Value: string); begin FLastName.Assign(Value); end;
function TOwner.GetAddress: string; begin Result := FAddress.Value; end;
procedure TOwner.SetAddress(const Value: string); begin FAddress.Assign(Value); end;
function TOwner.GetCity: string; begin Result := FCity.Value; end;
procedure TOwner.SetCity(const Value: string); begin FCity.Assign(Value); end;
function TOwner.GetTelephone: string; begin Result := FTelephone.Value; end;
procedure TOwner.SetTelephone(const Value: string); begin FTelephone.Assign(Value); end;
procedure TOwner.Load(Id: Int64; const FirstName, LastName, Address, City, Telephone: string);
begin
  FId.Load(Id, False); FFirstName.Load(FirstName, False); FLastName.Load(LastName, False);
  FAddress.Load(Address, False); FCity.Load(City, False); FTelephone.Load(Telephone, False);
end;
procedure TOwner.StageUpdate;
begin FFirstName.Stage(); FLastName.Stage(); FAddress.Stage(); FCity.Stage(); FTelephone.Stage(); end;
procedure TOwner.StageInsert(Id: Int64);
begin FId.Assign(Id); FId.StageGenerated(); StageUpdate(); end;

function NewOwner: IOwner; begin Result := TOwner.Create(); end;
function NewOwnerRepository: IOwnerRepository; begin Result := TOwnerRepository.Create(); end;
function ReadOwner(Row: TSqlRow): IOwner;
var Id: Int64; FirstName, LastName, Address, City, Telephone: string; Item: TOwner;
begin
  if not Row.ReadInt64('id', Id) then raise Exception.Create('Missing owner id');
  if not Row.ReadString('first_name', FirstName) then raise Exception.Create('Missing first name');
  if not Row.ReadString('last_name', LastName) then raise Exception.Create('Missing last name');
  if not Row.ReadString('address', Address) then raise Exception.Create('Missing address');
  if not Row.ReadString('city', City) then raise Exception.Create('Missing city');
  if not Row.ReadString('telephone', Telephone) then raise Exception.Create('Missing telephone');
  Item := TOwner.Create(); Item.Load(Id, FirstName, LastName, Address, City, Telephone); Result := Item;
end;
function TOwnerRepository.FindById(Id: Int64): IOwner;
var Rows: TSqlRowSet; Row: TSqlRow; Args: TSqlParamArray;
begin
  Result := nil; Args := P1(SqlParam('id', SqlInt64(Id))); Rows := RequireTransaction().Query('select id, first_name, last_name, address, city, telephone from owners where id = :id', Args);
  try for Row in Rows do begin Result := ReadOwner(Row); Row.Free(); end; finally Rows.Close(); end;
end;
function TOwnerRepository.FindByLastName(const Prefix: string): TOwnerArray;
var Rows: TSqlRowSet; Row: TSqlRow; N: Int; Args: TSqlParamArray;
begin
  SetLength(Result, 0);
  Args := P1(SqlParam('prefix', SqlText(Prefix))); Rows := RequireTransaction().Query('select id, first_name, last_name, address, city, telephone from owners where lower(left(last_name, char_length(:prefix))) = lower(:prefix) order by last_name, first_name, id', Args);
  try for Row in Rows do begin N := Length(Result); SetLength(Result, N + 1); Result[N] := ReadOwner(Row); Row.Free(); end; finally Rows.Close(); end;
end;
procedure TOwnerRepository.Insert(const Entity: IOwner);
var Rows: TSqlRowSet; Row: TSqlRow; Id: Int64; Found: Boolean; Args: TSqlParamArray;
begin
  Found := False;
  Args := P5(SqlParam('first',SqlText(Entity.FirstName)),SqlParam('last',SqlText(Entity.LastName)),SqlParam('address',SqlText(Entity.Address)),SqlParam('city',SqlText(Entity.City)),SqlParam('telephone',SqlText(Entity.Telephone)));
  Rows := RequireTransaction().Query('insert into owners(first_name,last_name,address,city,telephone) values (:first,:last,:address,:city,:telephone) returning id',
    Args);
  try for Row in Rows do begin Found := Row.ReadInt64('id', Id); Row.Free(); end; finally Rows.Close(); end;
  if not Found then raise Exception.Create('Insert did not return an owner id');
  TOwner(Entity).StageInsert(Id); RegisterWrittenEntity(Entity);
end;
procedure TOwnerRepository.Update(const Entity: IOwner);
var Item: TOwner; Sql: string; Args: TSqlParamArray; N: Int; Outcome: TSqlCommandResult;
begin
  RequireTransaction();
  Item := TOwner(Entity); Sql := ''; SetLength(Args, 0);
  if Item.FFirstName.IsDirty() then begin Sql := Sql + 'first_name=:first'; SetLength(Args, Length(Args)+1); Args[Length(Args)-1] := SqlParam('first', SqlText(Entity.FirstName)); end;
  if Item.FLastName.IsDirty() then begin if Sql <> '' then Sql := Sql + ','; Sql := Sql + 'last_name=:last'; SetLength(Args, Length(Args)+1); Args[Length(Args)-1] := SqlParam('last', SqlText(Entity.LastName)); end;
  if Item.FAddress.IsDirty() then begin if Sql <> '' then Sql := Sql + ','; Sql := Sql + 'address=:address'; SetLength(Args, Length(Args)+1); Args[Length(Args)-1] := SqlParam('address', SqlText(Entity.Address)); end;
  if Item.FCity.IsDirty() then begin if Sql <> '' then Sql := Sql + ','; Sql := Sql + 'city=:city'; SetLength(Args, Length(Args)+1); Args[Length(Args)-1] := SqlParam('city', SqlText(Entity.City)); end;
  if Item.FTelephone.IsDirty() then begin if Sql <> '' then Sql := Sql + ','; Sql := Sql + 'telephone=:telephone'; SetLength(Args, Length(Args)+1); Args[Length(Args)-1] := SqlParam('telephone', SqlText(Entity.Telephone)); end;
  if Sql = '' then Exit;
  N := Length(Args); SetLength(Args, N+1); Args[N] := SqlParam('id', SqlInt64(Entity.Id));
  Outcome := RequireTransaction().Exec('update owners set ' + Sql + ' where id=:id', Args);
  if Outcome.HasRowsAffected and (Outcome.RowsAffected = 0) then raise Exception.Create('Owner not found');
  if Item.FFirstName.IsDirty() then Item.FFirstName.Stage();
  if Item.FLastName.IsDirty() then Item.FLastName.Stage();
  if Item.FAddress.IsDirty() then Item.FAddress.Stage();
  if Item.FCity.IsDirty() then Item.FCity.Stage();
  if Item.FTelephone.IsDirty() then Item.FTelephone.Stage();
  RegisterWrittenEntity(Entity);
end;
procedure TOwnerRepository.Delete(const Entity: IOwner);
var Args: TSqlParamArray; begin Args := P1(SqlParam('id',SqlInt64(Entity.Id))); RequireTransaction().Exec('delete from owners where id=:id', Args); end;

constructor TPetType.Create;
begin
  inherited Create();
  FId := ValueHolder<Int64>.Create(function(const Left, Right: Int64): Boolean begin Result := Left = Right; end);
  FName := ValueHolder<string>.Create(function(const Left, Right: string): Boolean begin Result := Left = Right; end);
end;
function TPetType.IsDirty: Boolean;
begin Result := FId.IsDirty() or FName.IsDirty(); end;
procedure TPetType.CommitFields;
begin FId.Commit(); FName.Commit(); end;
procedure TPetType.RollbackFields;
begin FId.Rollback(); FName.Rollback(); end;
function TPetType.GetId: Int64;
begin Result := FId.Value; end;
procedure TPetType.SetId(Value: Int64);
begin FId.Assign(Value); end;
function TPetType.GetName: string;
begin Result := FName.Value; end;
procedure TPetType.SetName(const Value: string);
begin FName.Assign(Value); end;
procedure TPetType.Load(Id: Int64; const Name: string);
begin FId.Load(Id, False); FName.Load(Name, False); end;
procedure TPetType.StageInsert(Id: Int64);
begin FId.Assign(Id); FId.StageGenerated(); FName.Stage(); end;
procedure TPetType.StageUpdate;
begin FName.Stage(); end;

function NewPetType: IPetType;
begin Result := TPetType.Create(); end;
function NewPetTypeRepository: IPetTypeRepository;
begin Result := TPetTypeRepository.Create(); end;

function ReadPetType(Row: TSqlRow): IPetType;
var Id: Int64; Name: string; Item: TPetType;
begin
  if not Row.ReadInt64('id', Id) then raise Exception.Create('Missing pet type id');
  if not Row.ReadString('name', Name) then raise Exception.Create('Missing pet type name');
  Item := TPetType.Create(); Item.Load(Id, Name); Result := Item;
end;

function TPetTypeRepository.FindAll: TPetTypeArray;
var Rows: TSqlRowSet; Row: TSqlRow; N: Int; Args: TSqlParamArray;
begin
  SetLength(Result, 0); SetLength(Args,0);
  Rows := RequireTransaction().Query('select id, name from pet_types order by id', Args);
  try
    for Row in Rows do begin
      N := Length(Result); SetLength(Result, N + 1); Result[N] := ReadPetType(Row); Row.Free();
    end;
  finally Rows.Close(); end;
end;

function TPetTypeRepository.FindById(Id: Int64): IPetType;
var Rows: TSqlRowSet; Row: TSqlRow; Args: TSqlParamArray;
begin
  Result := nil;
  Args := P1(SqlParam('id',SqlInt64(Id))); Rows := RequireTransaction().Query('select id, name from pet_types where id = :id', Args);
  try for Row in Rows do begin Result := ReadPetType(Row); Row.Free(); end;
  finally Rows.Close(); end;
end;

procedure TPetTypeRepository.Insert(const Entity: IPetType);
var Rows: TSqlRowSet; Row: TSqlRow; Id: Int64; Found: Boolean; Args: TSqlParamArray;
begin
  Found := False;
  Args := P1(SqlParam('name',SqlText(Entity.Name))); Rows := RequireTransaction().Query('insert into pet_types(name) values (:name) returning id', Args);
  try for Row in Rows do begin Found := Row.ReadInt64('id', Id); Row.Free(); end;
  finally Rows.Close(); end;
  if not Found then raise Exception.Create('Insert did not return a pet type id');
  TPetType(Entity).StageInsert(Id); RegisterWrittenEntity(Entity);
end;

procedure TPetTypeRepository.Update(const Entity: IPetType);
var Args: TSqlParamArray; Item: TPetType; Outcome: TSqlCommandResult;
begin
  RequireTransaction();
  Item := TPetType(Entity);
  if not Item.FName.IsDirty() then Exit;
  Args := P2(SqlParam('name',SqlText(Entity.Name)),SqlParam('id',SqlInt64(Entity.Id))); Outcome := RequireTransaction().Exec('update pet_types set name = :name where id = :id', Args);
  if Outcome.HasRowsAffected and (Outcome.RowsAffected = 0) then raise Exception.Create('Pet type not found');
  Item.StageUpdate(); RegisterWrittenEntity(Entity);
end;

procedure TPetTypeRepository.Delete(const Entity: IPetType);
var Args: TSqlParamArray;
begin
  Args := P1(SqlParam('id',SqlInt64(Entity.Id))); RequireTransaction().Exec('delete from pet_types where id = :id', Args);
end;

end.
