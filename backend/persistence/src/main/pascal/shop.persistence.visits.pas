unit Shop.Persistence.Visits;

interface

uses Shop.Repository, Shop.Persistence;

function NewVisit: IVisit;
function NewVisitRepository: IVisitRepository;
function VisitRepositoryEntry(const Repository: IVisitRepository): TRepositoryEntry;

implementation

uses Sql.Client, Sql.Types, SysUtils, Shop.Persistence.Shared;

type
  TVisitWriteAdapter = class(TObject, IRepository<IVisit>)
    Repository: IVisitRepository;
    procedure Insert(const Entity: IVisit); procedure Update(const Entity: IVisit); procedure Delete(const Entity: IVisit);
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

procedure TVisitWriteAdapter.Insert(const Entity: IVisit); begin Repository.Insert(Entity); end;
procedure TVisitWriteAdapter.Update(const Entity: IVisit); begin Repository.Update(Entity); end;
procedure TVisitWriteAdapter.Delete(const Entity: IVisit); begin Repository.Delete(Entity); end;

function VisitRepositoryEntry(const Repository: IVisitRepository): TRepositoryEntry;
var
  Adapter: TVisitWriteAdapter;
  Writes: IRepository<IVisit>;
begin
  Adapter := TVisitWriteAdapter.Create();
  Adapter.Repository := Repository;
  Writes := Adapter;
  Result := TRepositoryEntry<IVisit>.Create(Writes);
end;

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

end.
