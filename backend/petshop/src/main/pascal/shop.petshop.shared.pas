unit Shop.Petshop.Shared;

interface

uses SysUtils, Json.Types, Shop.Repository, Shop.Resource, Slog.Api;

type
  EValidation = class(EHttpError)
    constructor Create(const Field, Text: string);
  end;

  EMissing = class(EHttpError)
    constructor Create(const Text: string);
  end;

  TResource = class(IWebResource)
  protected
    PersistenceService: TPersistenceService;
  public
    constructor Create(Persistence: TPersistenceService);
    function Bind(Routing: TRouting): IWebResource; virtual; abstract;
  end;

procedure Respond(Response: THttpResponse; Status: Int; Value: TJSONData);
procedure RespondFailure(Response: THttpResponse; Logger: TLogger; Error: Exception;
  const Operation: string);
function RequestJson(Request: THttpRequest): TJSONObject;
function Digits(const Text: string): Boolean;
function PositiveId(const Text, Field: string): Int64;
function PathId(Request: THttpRequest; const Field: string): Int64;
function TextField(Body: TJSONObject; const Field: string; MaxLength: Int): string;
function DateField(Body: TJSONObject; const Field: string; Optional: Boolean): string;
function ClientDate(const ISO: string): string;
function EntityJson(Id: Int64): TJSONObject;
function NamedJson(Id: Int64; const Name: string): TJSONObject;

implementation

uses DateUtils, Streams, Json.Reader;

constructor EValidation.Create(const Field, Text: string);
begin
  inherited Create(400, Field, Text);
end;

procedure RespondFailure(Response: THttpResponse; Logger: TLogger; Error: Exception;
  const Operation: string);
var Body: TJSONObject;
begin
  if Logger <> nil then
    try Logger.At(llError).Log(Error, Operation) except end;
  Body := TJSONObject.Create();
  Body.Add('error', 'Internal server error');
  Body.Add('message', 'Internal server error');
  Body.Add('fieldErrors', TJSONObject.Create());
  Respond(Response, 500, Body);
end;

constructor EMissing.Create(const Text: string);
begin
  inherited Create(404, '', Text);
end;

procedure Respond(Response: THttpResponse; Status: Int; Value: TJSONData);
begin
  Response.StatusCode := Status;
  Response.SetHeader('Content-Type', 'application/json; charset=utf-8');
  Response.Body := TMemoryInputStream.Create(Value.AsJSON());
end;

function RequestJson(Request: THttpRequest): TJSONObject;
var
  Bytes: TMemoryOutputStream;
  Buffer: array[0..4095] of Byte;
  Count: Int;
  Value: TJSONData;
begin
  Bytes := TMemoryOutputStream.Create();
  if Request.Body <> nil then
    repeat
      Count := Request.Body.Read(@Buffer[0], Length(Buffer));
      if Count <= 0 then Break;
      Bytes.Write(@Buffer[0], Count);
    until False;
  try
    Value := GetJSON(Bytes.ToString());
  except
    raise EValidation.Create('', 'Expected a JSON object');
  end;
  if (Value = nil) or (Value.JSONType <> jtObject) then
    raise EValidation.Create('', 'Expected a JSON object');
  Result := TJSONObject(Value);
end;

function Digits(const Text: string): Boolean;
var I: Int;
begin
  if Text = '' then Exit(False);
  for I := 0 to Length(Text) - 1 do
    if (Text[I] < '0') or (Text[I] > '9') then Exit(False);
  Result := True;
end;

function PositiveId(const Text, Field: string): Int64;
begin
  if not Digits(Text) or not TryStrToInt64(Text, Result) or (Result < 1) then
    raise EValidation.Create(Field, 'Expected a positive integer');
end;

function PathId(Request: THttpRequest; const Field: string): Int64;
var Text: string;
begin
  if not Request.Parameters.TryGetValue(Field, Text) then
    raise EValidation.Create(Field, 'Missing route parameter');
  Result := PositiveId(Text, Field);
end;

function TextField(Body: TJSONObject; const Field: string; MaxLength: Int): string;
var Value: TJSONData;
begin
  Value := Body.Find(Field);
  if (Value = nil) or (Value.JSONType <> jtString) then
    raise EValidation.Create(Field, 'Expected a string');
  Result := Trim(Value.AsString);
  if (Result = '') or (Length(Result) > MaxLength) then
    raise EValidation.Create(Field, 'Value is empty or too long');
end;

function DateField(Body: TJSONObject; const Field: string; Optional: Boolean): string;
var
  Value: TJSONData;
  Text, YearText, MonthText, DayText: string;
  Year, Month, Day: Int;
begin
  Value := Body.Find(Field);
  if Optional and ((Value = nil) or Value.IsNull()) then Exit('');
  Text := TextField(Body, Field, 10);
  if (Length(Text) <> 10) or (Text[4] <> '/') or (Text[7] <> '/') then
    raise EValidation.Create(Field, 'Expected a date in YYYY/MM/DD format');
  YearText := Copy(Text, 0, 4);
  MonthText := Copy(Text, 5, 2);
  DayText := Copy(Text, 8, 2);
  if not Digits(YearText) or not Digits(MonthText) or not Digits(DayText) then
    raise EValidation.Create(Field, 'Expected a valid date');
  Year := StrToInt(YearText);
  Month := StrToInt(MonthText);
  Day := StrToInt(DayText);
  if (Year < 1) or (Month < 1) or (Month > 12) or
    (Day < 1) or (Day > DaysInMonth(Year, Month)) then
    raise EValidation.Create(Field, 'Expected a valid date');
  Result := YearText + '-' + MonthText + '-' + DayText;
end;

function ClientDate(const ISO: string): string;
begin
  Result := Copy(ISO, 0, 4) + '/' + Copy(ISO, 5, 2) + '/' + Copy(ISO, 8, 2);
end;

function EntityJson(Id: Int64): TJSONObject;
begin
  Result := TJSONObject.Create();
  Result.Add('id', Id);
  Result.Add('isNew', False);
end;

function NamedJson(Id: Int64; const Name: string): TJSONObject;
begin
  Result := EntityJson(Id);
  Result.Add('name', Name);
end;

constructor TResource.Create(Persistence: TPersistenceService);
begin
  inherited Create();
  PersistenceService := Persistence;
end;

end.
