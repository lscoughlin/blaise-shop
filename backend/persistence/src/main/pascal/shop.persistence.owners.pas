unit Shop.Persistence.Owners;

interface

uses Shop.Repository, Shop.Persistence;

function NewOwner: IOwner;
function NewOwnerRepository: IOwnerRepository;
function OwnerRepositoryEntry(const Repository: IOwnerRepository): TRepositoryEntry;

implementation

uses Sql.Client, Sql.Types, SysUtils, Shop.Persistence.Shared;

type
  TOwnerWriteAdapter = class(TObject, IRepository<IOwner>)
    Repository: IOwnerRepository;
    procedure Insert(const Entity: IOwner); procedure Update(const Entity: IOwner); procedure Delete(const Entity: IOwner);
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

procedure TOwnerWriteAdapter.Insert(const Entity: IOwner); begin Repository.Insert(Entity); end;
procedure TOwnerWriteAdapter.Update(const Entity: IOwner); begin Repository.Update(Entity); end;
procedure TOwnerWriteAdapter.Delete(const Entity: IOwner); begin Repository.Delete(Entity); end;

function OwnerRepositoryEntry(const Repository: IOwnerRepository): TRepositoryEntry;
var
  Adapter: TOwnerWriteAdapter;
  Writes: IRepository<IOwner>;
begin
  Adapter := TOwnerWriteAdapter.Create();
  Adapter.Repository := Repository;
  Writes := Adapter;
  Result := TRepositoryEntry<IOwner>.Create(Writes);
end;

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

end.
