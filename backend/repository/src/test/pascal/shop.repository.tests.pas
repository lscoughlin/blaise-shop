unit Shop.Repository.Tests;
interface
uses blaise.testing;
type
  TRepositoryTests = class(TTestCase)
  published
    procedure TestStagedValues;
    procedure TestGeneratedIdentity;
    procedure TestMissingTransaction;
    procedure TestGenericProbe;
    procedure TestCommitFailureClearsBoundary;
    procedure TestRollbackClearsBoundary;
    procedure TestOverlappingFibres;
    procedure TestBeginFailureClearsBoundary;
    procedure TestRollbackFailureClearsBoundary;
  end;
implementation
uses Shop.Repository, SysUtils, Sql.Client, Sql.Driver, Sql.Types, Sql.Test.Driver, async.fibers;
type
  TFailSession = class(TSqlFakeSession)
    FailBegin, FailRollback: Boolean;
    procedure BeginTx(const Options: TSqlTxOptions; const Operation: TSqlOperation); override;
    procedure Rollback(const Operation: TSqlOperation); override;
  end;
  TFailConnector = class(TSqlFakeConnector)
    FailBegin, FailRollback: Boolean;
    function Open(const Operation: TSqlOperation): TSqlDriverSession; override;
  end;
  TTrackedProbe = class(TObject, IPersistable)
    Commits, Rollbacks: Int;
    function IsDirty: Boolean;
    procedure CommitFields;
    procedure RollbackFields;
  end;
  TGenericProbe = class(TObject, IRepository<string>)
    procedure Insert(const Entity: string);
    procedure Update(const Entity: string);
    procedure Delete(const Entity: string);
  end;
  TIntProbe = class(TObject, IRepository<Int64>)
    procedure Insert(const Entity: Int64);
    procedure Update(const Entity: Int64);
    procedure Delete(const Entity: Int64);
  end;
var StringWritten: string; IntWritten: Int64;
  FibreAcquire: TAcquireConnection; FibreFirst, FibreSecond: TSqlTransaction;
  FibreFirstStable, FibreSecondStable: Boolean; FibreFailures: Int;
procedure TFailSession.BeginTx(const Options: TSqlTxOptions; const Operation: TSqlOperation);
begin
  if FailBegin then raise Exception.Create('scripted begin failure');
  inherited BeginTx(Options, Operation);
end;
procedure TFailSession.Rollback(const Operation: TSqlOperation);
begin
  if FailRollback then raise Exception.Create('scripted rollback failure');
  inherited Rollback(Operation);
end;
function TFailConnector.Open(const Operation: TSqlOperation): TSqlDriverSession;
var Session: TFailSession;
begin
  LogCall(1, fckOpen, '', 'scripted'); Session := TFailSession.Create(Self, 1);
  Session.FailBegin := FailBegin; Session.FailRollback := FailRollback; Result := Session;
end;
procedure FirstFibre(P: Pointer);
var Boundary: TRepositoryTransaction;
begin
  try
    Boundary := TRepositoryTransaction.Create(FibreAcquire, SqlNoDeadline());
    FibreFirst := RequireTransaction(); FiberYield();
    FibreFirstStable := RequireTransaction() = FibreFirst; Boundary.Rollback();
  except on E: Exception do FibreFailures := FibreFailures + 1; end;
end;
procedure SecondFibre(P: Pointer);
var Boundary: TRepositoryTransaction;
begin
  try
    Boundary := TRepositoryTransaction.Create(FibreAcquire, SqlNoDeadline());
    FibreSecond := RequireTransaction(); FiberYield();
    FibreSecondStable := RequireTransaction() = FibreSecond; Boundary.Rollback();
  except on E: Exception do FibreFailures := FibreFailures + 1; end;
end;
function TTrackedProbe.IsDirty: Boolean; begin Result := False; end;
procedure TTrackedProbe.CommitFields; begin Commits := Commits + 1; end;
procedure TTrackedProbe.RollbackFields; begin Rollbacks := Rollbacks + 1; end;
procedure TGenericProbe.Insert(const Entity: string); begin StringWritten := Entity; end;
procedure TGenericProbe.Update(const Entity: string); begin end;
procedure TGenericProbe.Delete(const Entity: string); begin end;
procedure TIntProbe.Insert(const Entity: Int64); begin IntWritten := Entity; end;
procedure TIntProbe.Update(const Entity: Int64); begin end;
procedure TIntProbe.Delete(const Entity: Int64); begin end;
procedure TRepositoryTests.TestGenericProbe;
var Repo: IRepository<string>; IntRepo: IRepository<Int64>; Service: TPersistenceService; Raised: Boolean;
begin
  Repo := TGenericProbe.Create(); Repo.Insert('ok');
  Service := TPersistenceService.Create();
  Service.RegisterRepository<string>(Repo);
  IntRepo := TIntProbe.Create(); Service.RegisterRepository<Int64>(IntRepo);
  Repo := Service.GetRepository<string>(); Repo.Insert('mapped');
  IntRepo := Service.GetRepository<Int64>(); IntRepo.Insert(42);
  AssertEquals('string registration', 'mapped', StringWritten);
  AssertEquals('integer registration', 42, IntWritten);
  Raised := False;
  try Service.GetRepository<Boolean>(); except on E: ERepositoryRegistration do Raised := True; end;
  AssertTrue('unregistered entity rejected', Raised);
  Raised := False;
  try Service.RegisterRepository<string>(Repo); except on E: ERepositoryRegistration do Raised := True; end;
  AssertTrue('duplicate entity rejected', Raised);
end;
procedure TRepositoryTests.TestStagedValues;
var V: ValueHolder<string>;
begin
  V := ValueHolder<string>.Create(function(const A, B: string): Boolean begin Result := A = B; end);
  V.Load('a', False); AssertFalse('loaded clean', V.IsDirty());
  V.Assign('b'); AssertTrue('edit', V.IsDirty()); V.Stage();
  AssertFalse('staged clean', V.IsDirty()); V.Assign('a');
  AssertTrue('return to committed requires update', V.IsDirty()); V.Stage();
  V.Assign('c'); V.Commit(); AssertTrue('post-write edit remains dirty', V.IsDirty());
  V.Assign('a'); AssertFalse('last staged value committed', V.IsDirty());
  V.AssignNull(); AssertTrue('null differs from empty or text', V.IsDirty());
  V.Stage(); V.Rollback(); AssertTrue('rollback preserves edit', V.IsDirty());
end;
procedure TRepositoryTests.TestGeneratedIdentity;
var V: ValueHolder<Int64>;
begin
  V := ValueHolder<Int64>.Create(function(const A, B: Int64): Boolean begin Result := A = B; end);
  V.Assign(7); V.StageGenerated(); V.Rollback(); AssertTrue('generated identity restored', V.IsNull);
end;
procedure TRepositoryTests.TestMissingTransaction;
var Raised: Boolean;
begin
  Raised := False;
  try RequireTransaction(); except on E: ERepositoryTransaction do Raised := True; end;
  AssertTrue('transaction required', Raised);
end;
procedure TRepositoryTests.TestCommitFailureClearsBoundary;
var Connector: TSqlFakeConnector; Acquire: TAcquireConnection; Boundary: TRepositoryTransaction;
  Tracked: TTrackedProbe; Entity: IPersistable; Raised: Boolean;
begin
  Connector := TSqlFakeConnector.Create(nil);
  Acquire := function(const Operation: TSqlOperation): TSqlConnection
    begin Result := SqlConnect(Connector, Operation); end;
  Boundary := TRepositoryTransaction.Create(Acquire, SqlNoDeadline());
  Tracked := TTrackedProbe.Create(); Entity := Tracked; RegisterWrittenEntity(Entity);
  Connector.LastSession().LoseCommitAck := True; Raised := False;
  try Boundary.Commit(); except on E: Exception do Raised := True; end;
  AssertTrue('commit failure propagated', Raised);
  AssertEquals('no baseline promotion', 0, Tracked.Commits);
  AssertEquals('staged state discarded', 1, Tracked.Rollbacks);
  Raised := False;
  try RequireTransaction(); except on E: ERepositoryTransaction do Raised := True; end;
  AssertTrue('binding cleared after commit failure', Raised);
  AssertTrue('uncertain session discarded', Connector.KindCount(fckDiscard) > 0);
  Boundary := TRepositoryTransaction.Create(Acquire, SqlNoDeadline()); Boundary.Rollback();
end;
procedure TRepositoryTests.TestRollbackClearsBoundary;
var Connector: TSqlFakeConnector; Acquire: TAcquireConnection; Boundary: TRepositoryTransaction;
  Current: TSqlTransaction; Tracked: TTrackedProbe; Entity: IPersistable; Raised: Boolean;
begin
  Connector := TSqlFakeConnector.Create(nil);
  Acquire := function(const Operation: TSqlOperation): TSqlConnection
    begin Result := SqlConnect(Connector, Operation); end;
  Boundary := TRepositoryTransaction.Create(Acquire, SqlNoDeadline()); Current := RequireTransaction();
  Raised := False;
  try TRepositoryTransaction.Create(Acquire, SqlNoDeadline()); except on E: ERepositoryTransaction do Raised := True; end;
  AssertTrue('nested transaction rejected', Raised); AssertTrue('owner remains bound', RequireTransaction() = Current);
  Tracked := TTrackedProbe.Create(); Entity := Tracked; RegisterWrittenEntity(Entity); Boundary.Rollback();
  AssertEquals('rollback discards staged state', 1, Tracked.Rollbacks);
  Raised := False; try RequireTransaction(); except on E: ERepositoryTransaction do Raised := True; end;
  AssertTrue('binding cleared after rollback', Raised);
end;
procedure TRepositoryTests.TestOverlappingFibres;
var Connector: TSqlFakeConnector;
begin
  Connector := TSqlFakeConnector.Create(nil);
  FibreAcquire := function(const Operation: TSqlOperation): TSqlConnection
    begin Result := SqlConnect(Connector, Operation); end;
  FibreFirst := nil; FibreSecond := nil; FibreFailures := 0;
  FibreFirstStable := False; FibreSecondStable := False;
  try
    SpawnFiber(@FirstFibre, nil); SpawnFiber(@SecondFibre, nil); RunScheduler();
    AssertEquals('fibres finish without failure', 0, FibreFailures);
    AssertTrue('each fibre retains its binding', FibreFirstStable and FibreSecondStable);
    AssertTrue('transactions are distinct', (FibreFirst <> nil) and (FibreSecond <> nil) and (FibreFirst <> FibreSecond));
  finally ResetScheduler(); FibreAcquire := nil; end;
end;
procedure TRepositoryTests.TestBeginFailureClearsBoundary;
var Connector: TFailConnector; Acquire: TAcquireConnection; Raised: Boolean;
begin
  Connector := TFailConnector.Create(nil); Connector.FailBegin := True;
  Acquire := function(const Operation: TSqlOperation): TSqlConnection begin Result := SqlConnect(Connector, Operation); end;
  Raised := False; try TRepositoryTransaction.Create(Acquire, SqlNoDeadline()); except on E: Exception do Raised := True; end;
  AssertTrue('begin failure propagated', Raised);
  Raised := False; try RequireTransaction(); except on E: ERepositoryTransaction do Raised := True; end;
  AssertTrue('begin did not leave binding', Raised);
  AssertTrue('failed begin connection closed', Connector.KindCount(fckDiscard) > 0);
end;
procedure TRepositoryTests.TestRollbackFailureClearsBoundary;
var Connector: TFailConnector; Acquire: TAcquireConnection; Boundary: TRepositoryTransaction;
  Tracked: TTrackedProbe; Entity: IPersistable; Raised: Boolean;
begin
  Connector := TFailConnector.Create(nil); Connector.FailRollback := True;
  Acquire := function(const Operation: TSqlOperation): TSqlConnection begin Result := SqlConnect(Connector, Operation); end;
  Boundary := TRepositoryTransaction.Create(Acquire, SqlNoDeadline());
  Tracked := TTrackedProbe.Create(); Entity := Tracked; RegisterWrittenEntity(Entity);
  Raised := False; try Boundary.Rollback(); except on E: Exception do Raised := True; end;
  AssertTrue('rollback failure propagated', Raised); AssertEquals('staged state discarded', 1, Tracked.Rollbacks);
  Raised := False; try RequireTransaction(); except on E: ERepositoryTransaction do Raised := True; end;
  AssertTrue('rollback failure clears binding', Raised);
  AssertTrue('failed rollback connection closed', Connector.KindCount(fckDiscard) > 0);
end;
initialization
  RegisterTest(TRepositoryTests);
end.
