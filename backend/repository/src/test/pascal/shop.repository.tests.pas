unit Shop.Repository.Tests;
interface
uses blaise.testing;
type
  TRepositoryTests = class(TTestCase)
  published
    procedure TestStagedValues;
    procedure TestGeneratedIdentity;
    procedure TestMissingTransaction;
  end;
implementation
uses Shop.Repository, SysUtils;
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
initialization
  RegisterTest(TRepositoryTests);
end.
