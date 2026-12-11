unit Shop.Persistence.Shared;

interface

uses Shop.Repository, Sql.Types;

function StringHolder: ValueHolder<string>;
function IntHolder: ValueHolder<Int64>;
function P1(const A: TSqlParam): TSqlParamArray;
function P2(const A, B: TSqlParam): TSqlParamArray;
function P3(const A, B, C: TSqlParam): TSqlParamArray;
function P4(const A, B, C, D: TSqlParam): TSqlParamArray;
function P5(const A, B, C, D, E: TSqlParam): TSqlParamArray;

implementation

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

end.
