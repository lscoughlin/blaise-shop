unit Shop.Persistence.PetTypes;

interface

uses Shop.Repository, Shop.Persistence;

function NewPetType: IPetType;
function NewPetTypeRepository: IPetTypeRepository;
function PetTypeRepositoryEntry(const Repository: IPetTypeRepository): TRepositoryEntry;

implementation

uses Sql.Client, Sql.Types, SysUtils, Shop.Persistence.Shared;

type
  TPetTypeWriteAdapter = class(TObject, IRepository<IPetType>)
    Repository: IPetTypeRepository;
    procedure Insert(const Entity: IPetType); procedure Update(const Entity: IPetType); procedure Delete(const Entity: IPetType);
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

procedure TPetTypeWriteAdapter.Insert(const Entity: IPetType); begin Repository.Insert(Entity); end;
procedure TPetTypeWriteAdapter.Update(const Entity: IPetType); begin Repository.Update(Entity); end;
procedure TPetTypeWriteAdapter.Delete(const Entity: IPetType); begin Repository.Delete(Entity); end;

function PetTypeRepositoryEntry(const Repository: IPetTypeRepository): TRepositoryEntry;
var
  Adapter: TPetTypeWriteAdapter;
  Writes: IRepository<IPetType>;
begin
  Adapter := TPetTypeWriteAdapter.Create();
  Adapter.Repository := Repository;
  Writes := Adapter;
  Result := TRepositoryEntry<IPetType>.Create(Writes);
end;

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
