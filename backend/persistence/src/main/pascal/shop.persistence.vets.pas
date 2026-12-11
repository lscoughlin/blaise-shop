unit Shop.Persistence.Vets;

interface

uses Shop.Repository, Shop.Persistence;

function NewVet: IVet;
function NewVetRepository: IVetRepository;
function VetRepositoryEntry(const Repository: IVetRepository): TRepositoryEntry;

implementation

uses Sql.Client, Sql.Types, SysUtils, Shop.Persistence.Shared;

type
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

procedure TVetWriteAdapter.Insert(const Entity: IVet); begin Repository.Insert(Entity); end;
procedure TVetWriteAdapter.Update(const Entity: IVet); begin Repository.Update(Entity); end;
procedure TVetWriteAdapter.Delete(const Entity: IVet); begin Repository.Delete(Entity); end;

function VetRepositoryEntry(const Repository: IVetRepository): TRepositoryEntry;
var
  Adapter: TVetWriteAdapter;
  Writes: IRepository<IVet>;
begin
  Adapter := TVetWriteAdapter.Create();
  Adapter.Repository := Repository;
  Writes := Adapter;
  Result := TRepositoryEntry<IVet>.Create(Writes);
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

end.
