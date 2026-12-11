unit Shop.Repository;

interface

uses Generics.Collections, Sql.Client, Sql.Types, SysUtils;

type
  ITrackedField = interface
    function IsDirty: Boolean;
    procedure Commit;
    procedure Rollback;
  end;
  TEqualValues<T> = reference to function(const Left, Right: T): Boolean;

  { The staged value is advanced only after a successful SQL statement. }
  ValueHolder<T> = class(TObject, ITrackedField)
  private
    FCurrent, FStaged, FCommitted: T;
    FCurrentNull, FStagedNull, FCommittedNull, FHasStage, FGenerated: Boolean;
    FEquals: TEqualValues<T>;
    function Same(const Left: T; LeftNull: Boolean; const Right: T; RightNull: Boolean): Boolean;
  public
    constructor Create(const EqualValues: TEqualValues<T>);
    procedure Assign(const Value: T);
    procedure AssignNull;
    procedure Load(const Value: T; IsNull: Boolean);
    procedure Stage;
    procedure StageGenerated;
    procedure Commit;
    procedure Rollback;
    function IsDirty: Boolean;
    property Value: T read FCurrent;
    property IsNull: Boolean read FCurrentNull;
  end;

  IPersistable = interface
    function IsDirty: Boolean;
    procedure CommitFields;
    procedure RollbackFields;
  end;

  TPersistable = class(TObject, IPersistable)
  protected
    FFields: TList<ITrackedField>;
    procedure AddField(const Field: ITrackedField);
  public
    constructor Create;
    function IsDirty: Boolean;
    procedure CommitFields;
    procedure RollbackFields;
  end;

  IRepository<T> = interface
    procedure Insert(const Entity: T);
    procedure Update(const Entity: T);
    procedure Delete(const Entity: T);
  end;

  ERepositoryRegistration = class(Exception);
  TRepositoryKey<T> = class
    static var Slot: Int;
    static function Key: Pointer;
  end;
  TRepositoryEntry = class
    Key: Pointer;
  end;
  TRepositoryEntry<T> = class(TRepositoryEntry)
    Value: IRepository<T>;
  end;
  { Registrations are configured before this service is shared by requests. }
  TPersistenceService = class
  private
    FRepositories: TList<TRepositoryEntry>;
  public
    constructor Create;
    procedure RegisterRepository<T>(const Repository: IRepository<T>);
    function GetRepository<T>: IRepository<T>;
  end;

  TAcquireConnection = reference to function(const Operation: TSqlOperation): TSqlConnection;

  ERepositoryTransaction = class(Exception);

  { A boundary is owned by one request fibre. Finish exactly once. }
  TRepositoryTransaction = class
  private
    FConnection: TSqlConnection;
    FTransaction: TSqlTransaction;
    FFinished: Boolean;
    FEntities: TList<IPersistable>;
    procedure Release;
  public
    constructor Create(const Acquire: TAcquireConnection; const Operation: TSqlOperation);
    procedure Commit;
    procedure Rollback;
  end;

function RequireTransaction: TSqlTransaction;
procedure RegisterWrittenEntity(const Entity: IPersistable);

implementation

threadvar CurrentTransaction: TSqlTransaction;
threadvar CurrentBoundary: TRepositoryTransaction;

type TRepositoryImplementationMarker = class end;

static function TRepositoryKey<T>.Key: Pointer;
begin Result := @Slot; end;

constructor TPersistenceService.Create;
begin inherited Create(); FRepositories := TList<TRepositoryEntry>.Create(); end;

procedure TPersistenceService.RegisterRepository<T>(const Repository: IRepository<T>);
var I: Int; Entry: TRepositoryEntry<T>;
begin
  if Repository = nil then raise ERepositoryRegistration.Create('Cannot register a nil repository');
  for I := 0 to FRepositories.Count - 1 do
    if FRepositories[I].Key = TRepositoryKey<T>.Key() then
      raise ERepositoryRegistration.Create('Repository already registered');
  Entry := TRepositoryEntry<T>.Create();
  Entry.Key := TRepositoryKey<T>.Key(); Entry.Value := Repository;
  FRepositories.Add(Entry);
end;

function TPersistenceService.GetRepository<T>: IRepository<T>;
var I: Int; Entry: TRepositoryEntry<T>; Base: TRepositoryEntry;
begin
  for I := 0 to FRepositories.Count - 1 do
    if FRepositories[I].Key = TRepositoryKey<T>.Key() then
    begin
      Base := FRepositories[I]; Entry := TRepositoryEntry<T>(Base);
      Exit(Entry.Value);
    end;
  raise ERepositoryRegistration.Create('Repository not registered');
end;

constructor ValueHolder<T>.Create(const EqualValues: TEqualValues<T>);
begin
  inherited Create();
  FEquals := EqualValues;
  FCurrentNull := True; FCommittedNull := True; FStagedNull := True;
end;

function ValueHolder<T>.Same(const Left: T; LeftNull: Boolean;
  const Right: T; RightNull: Boolean): Boolean;
begin
  if LeftNull <> RightNull then Exit(False);
  if LeftNull then Exit(True);
  Result := FEquals(Left, Right);
end;

procedure ValueHolder<T>.Assign(const Value: T);
begin FCurrent := Value; FCurrentNull := False; end;
procedure ValueHolder<T>.AssignNull;
begin FCurrentNull := True; end;
procedure ValueHolder<T>.Load(const Value: T; IsNull: Boolean);
begin
  FCurrent := Value; FCommitted := Value;
  FCurrentNull := IsNull; FCommittedNull := IsNull; FHasStage := False;
end;
procedure ValueHolder<T>.Stage;
begin FStaged := FCurrent; FStagedNull := FCurrentNull; FHasStage := True; end;
procedure ValueHolder<T>.StageGenerated;
begin Stage(); FGenerated := True; end;
procedure ValueHolder<T>.Commit;
begin
  if FHasStage then begin FCommitted := FStaged; FCommittedNull := FStagedNull; end;
  FHasStage := False; FGenerated := False;
end;
procedure ValueHolder<T>.Rollback;
begin
  if FGenerated and FHasStage and Same(FCurrent, FCurrentNull, FStaged, FStagedNull) then
  begin FCurrent := FCommitted; FCurrentNull := FCommittedNull; end;
  FHasStage := False; FGenerated := False;
end;
function ValueHolder<T>.IsDirty: Boolean;
begin
  if FHasStage then Result := not Same(FCurrent, FCurrentNull, FStaged, FStagedNull)
  else Result := not Same(FCurrent, FCurrentNull, FCommitted, FCommittedNull);
end;

constructor TPersistable.Create;
begin inherited Create(); FFields := TList<ITrackedField>.Create(); end;
procedure TPersistable.AddField(const Field: ITrackedField);
begin FFields.Add(Field); end;
function TPersistable.IsDirty: Boolean;
var I: Int;
begin
  for I := 0 to FFields.Count - 1 do if FFields[I].IsDirty() then Exit(True);
  Result := False;
end;
procedure TPersistable.CommitFields;
var I: Int;
begin for I := 0 to FFields.Count - 1 do FFields[I].Commit(); end;
procedure TPersistable.RollbackFields;
var I: Int;
begin for I := 0 to FFields.Count - 1 do FFields[I].Rollback(); end;

procedure RegisterWrittenEntity(const Entity: IPersistable);
begin
  RequireTransaction();
  CurrentBoundary.FEntities.Add(Entity);
end;

function RequireTransaction: TSqlTransaction;
begin
  if CurrentTransaction = nil then
    raise ERepositoryTransaction.Create('Repository operation requires a transaction');
  Result := CurrentTransaction;
end;

constructor TRepositoryTransaction.Create(const Acquire: TAcquireConnection;
  const Operation: TSqlOperation);
begin
  inherited Create();
  if CurrentTransaction <> nil then
    raise ERepositoryTransaction.Create('Nested repository transactions are not supported');
  if Acquire = nil then raise ERepositoryTransaction.Create('Missing connection acquisition');
  FConnection := Acquire(Operation);
  if FConnection = nil then raise ERepositoryTransaction.Create('Connection acquisition returned nil');
  try
    FTransaction := FConnection.BeginTransaction(Operation);
    FEntities := TList<IPersistable>.Create();
    CurrentTransaction := FTransaction;
    CurrentBoundary := Self;
  except
    FConnection.Close();
    FConnection := nil;
    raise;
  end;
end;

procedure TRepositoryTransaction.Release;
begin
  CurrentTransaction := nil;
  CurrentBoundary := nil;
  try
    if FTransaction <> nil then FTransaction.Close();
  finally
    FTransaction := nil;
    FFinished := True;
    try
      if FConnection <> nil then FConnection.Close();
    finally
      FConnection := nil;
    end;
  end;
end;

procedure TRepositoryTransaction.Commit;
var I: Int;
begin
  if FFinished then raise ERepositoryTransaction.Create('Transaction already finished');
  try
    try
      FTransaction.Commit();
    except
      for I := 0 to FEntities.Count - 1 do FEntities[I].RollbackFields();
      raise;
    end;
    for I := 0 to FEntities.Count - 1 do FEntities[I].CommitFields();
  finally
    Release();
  end;
end;

procedure TRepositoryTransaction.Rollback;
var I: Int;
begin
  if FFinished then raise ERepositoryTransaction.Create('Transaction already finished');
  try
    try FTransaction.Rollback();
    finally for I := 0 to FEntities.Count - 1 do FEntities[I].RollbackFields(); end;
  finally
    Release();
  end;
end;

end.
