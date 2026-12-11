unit Shop.Config;

interface

uses Sql.Config, SysUtils;

type
  EShopConfig = class(Exception);

  TShopConfig = class
  public
    Listen: string;
    CertificateFile: string;
    PrivateKeyFile: string;
    Workers: Int;
    DrainMs: Int64;
    MaxBodyBytes: Int;
    SlogConfigFile: string;
    ObserveDi: Boolean;
    ObserveSql: Boolean;
    ObserveHttp: Boolean;
    Database: TPoolConfig;
  end;

function LoadShopConfig(const Path: string): TShopConfig;

implementation

uses Classes, Toml.Reader, Toml.Types;

function TextSetting(Table: TTOMLTable; const Name, DefaultValue: string): string;
begin
  Result := DefaultValue;
  if Table.Find(Name) = nil then Exit;
  if not Table.Find(Name).IsString() then
    raise EShopConfig.Create('Expected a string for ' + Name);
  Result := Table.GetString(Name, DefaultValue);
end;

function IntSetting(Table: TTOMLTable; const Name: string;
  DefaultValue, Lower, Upper: Int): Int;
var Value: Int64;
begin
  if Table.Find(Name) = nil then Exit(DefaultValue);
  if not Table.TryGetInt64(Name, Value) then
    raise EShopConfig.Create('Expected an integer for ' + Name);
  if (Value < Lower) or (Value > Upper) then
    raise EShopConfig.Create('Value out of range for ' + Name);
  Result := Int(Value);
end;

function FlagSetting(Table: TTOMLTable; const Name: string): Boolean;
begin
  if Table.Find(Name) = nil then Exit(False);
  if not Table.TryGetBoolean(Name, Result) then
    raise EShopConfig.Create('Expected a boolean for ' + Name);
end;

function Section(Table: TTOMLTable; const Name: string): TTOMLTable;
begin
  Result := Table.FindTable(Name);
  if Result = nil then raise EShopConfig.Create('Missing TOML table ' + Name);
end;

function RelativeTo(const DirectoryName, Name: string): string;
begin
  Result := Name;
  if (Name <> '') and (Name[0] <> '/') then
    Result := ExpandFileName(DirectoryName + '/' + Name);
end;

function LoadShopConfig(const Path: string): TShopConfig;
var
  ConfigText: TStringList;
  Root, Server, Logging, Datasource: TTOMLTable;
  DirectoryName, Name, Password, ConfigValue: string;
  Value: TTOMLData;
  I: Int;
begin
  DirectoryName := ExtractFileDir(ExpandFileName(Path));
  ConfigText := TStringList.Create();
  try
    ConfigText.LoadFromFile(Path);
  except
    raise EShopConfig.Create('Unable to read the application TOML file');
  end;
  try
    Root := GetTOML(ConfigText.Text);
  except
    raise EShopConfig.Create('Invalid application TOML');
  end;
  Server := Section(Root, 'server');
  Datasource := Section(Section(Root, 'datasource'), 'petshop');
  Result := TShopConfig.Create();
  Result.Listen := TextSetting(Server, 'listen', '127.0.0.1:8443');
  Result.CertificateFile := RelativeTo(DirectoryName, TextSetting(Server, 'certificate', ''));
  Result.PrivateKeyFile := RelativeTo(DirectoryName, TextSetting(Server, 'private_key', ''));
  if (Result.Listen = '') or (Result.CertificateFile = '') or (Result.PrivateKeyFile = '') then
    raise EShopConfig.Create('Listener address, certificate, and private key are required');
  Result.Workers := IntSetting(Server, 'workers', 2, 1, 64);
  Result.DrainMs := IntSetting(Server, 'drain_ms', 5000, 0, 60000);
  Result.MaxBodyBytes := IntSetting(Server, 'max_body_bytes', 1048576, 1, 16777216);
  Logging := Root.FindTable('logging');
  if Logging <> nil then
  begin
    Result.SlogConfigFile := RelativeTo(DirectoryName, TextSetting(Logging, 'config', ''));
    Result.ObserveDi := FlagSetting(Logging, 'observe_di');
    Result.ObserveSql := FlagSetting(Logging, 'observe_sql');
    Result.ObserveHttp := FlagSetting(Logging, 'observe_http');
  end
  else if Root.Contains('logging') then
    raise EShopConfig.Create('Expected TOML table logging');
  Result.Database := TPoolConfig.Create();
  for I := 0 to Datasource.Count - 1 do
  begin
    Name := Datasource.Names[I];
    Value := Datasource.ItemsByIndex[I];
    if Value.IsString() then ConfigValue := Value.AsString
    else if Value.IsInteger() then ConfigValue := IntToStr(Value.AsInt64)
    else if Value.IsBoolean() then
    begin
      if Value.AsBoolean then ConfigValue := 'true'
      else ConfigValue := 'false';
    end
    else raise EShopConfig.Create('Datasource values must be strings, integers, or booleans');
    Result.Database.Add(Name, ConfigValue);
  end;
  Password := GetEnvironmentVariable('SHOP_DB_PASSWORD');
  if Password <> '' then
    if Result.Database.ContainsKey('password') then
      Result.Database['password'] := Password
    else
      Result.Database.Add('password', Password);
end;

end.
