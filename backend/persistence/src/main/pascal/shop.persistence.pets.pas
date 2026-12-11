unit Shop.Persistence.Pets;

interface

uses Shop.Repository, Shop.Persistence;

function NewPet: IPet;
function NewPetRepository: IPetRepository;
function PetRepositoryEntry(const Repository: IPetRepository): TRepositoryEntry;

implementation

uses Sql.Client, Sql.Types, SysUtils, Shop.Persistence.Shared;

type
  TPetWriteAdapter = class(TObject, IRepository<IPet>)
    Repository: IPetRepository;
    procedure Insert(const Entity: IPet); procedure Update(const Entity: IPet); procedure Delete(const Entity: IPet);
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

procedure TPetWriteAdapter.Insert(const Entity: IPet); begin Repository.Insert(Entity); end;
procedure TPetWriteAdapter.Update(const Entity: IPet); begin Repository.Update(Entity); end;
procedure TPetWriteAdapter.Delete(const Entity: IPet); begin Repository.Delete(Entity); end;

function PetRepositoryEntry(const Repository: IPetRepository): TRepositoryEntry;
var
  Adapter: TPetWriteAdapter;
  Writes: IRepository<IPet>;
begin
  Adapter := TPetWriteAdapter.Create();
  Adapter.Repository := Repository;
  Writes := Adapter;
  Result := TRepositoryEntry<IPet>.Create(Writes);
end;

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

end.
