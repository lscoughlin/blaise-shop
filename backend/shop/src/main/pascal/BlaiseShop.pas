program BlaiseShop;

uses SysUtils, Async.Fibers, Blaise.Di, Blaise.Di.Observer, Http2.Server,
  Slog.Api, Slog.Config, Slog.Log, Sql.Client, Sql.Config, Sql.Observability,
  Sql.Pgsql, Sql.Pool, Sql.Types, Shop.Application, Shop.Config, Shop.Http,
  Shop.Observability, Shop.Persistence, Shop.Petshop, Shop.Repository, Shop.Resource;

type TSignalHandler = procedure(Number: Int32); cdecl;

function SetSignal(Number: Int32; Handler: TSignalHandler): Pointer;
  cdecl; external 'c' name 'signal';

var StopRequested: Int32;

procedure StopSignal(Number: Int32); cdecl;
begin
  StopRequested := 1;
end;

procedure Health(Request: THttpRequest; Response: THttpResponse);
begin
  Response.StatusCode := 204;
end;

function Main: Int;
var
  App: TShopApplication;
  Config: TShopConfig;
  Logger: TLogger;
  LogFactory: TLogFactory;
  DiObserver: IContainerObserver;
  HttpObserver: IHttpRequestObserver;
  Pool: TSqlPool;
  ObservedPool: TSqlObservedPool;
  Target: TSqlObservationTarget;
  Services: TPetshopServices;
  Acquire: TAcquireConnection;
  Probe: TSqlConnection;
  Operation: TSqlOperation;
  Stats: TServerStats;
  Dropped: Int64;
  Phase: string;
begin
  Result := 0;
  Phase := 'configuration';
  LogFactory := nil;
  App := nil;
  Pool := nil;
  ObservedPool := nil;
  DiObserver := nil;
  HttpObserver := nil;
  Logger := TConsoleLogger.Create('shop', llInfo);
  try
    try
      if ParamCount() <> 1 then
        raise EShopConfig.Create('Usage: blaise-shop /path/to/shop.toml');
      Config := LoadShopConfig(ParamStr(1));
      if Config.SlogConfigFile <> '' then
      begin
        Phase := 'logging configuration';
        LogFactory := StartSlogFromToml(Config.SlogConfigFile);
        Logger := LogFactory.Logger('shop');
        if Config.ObserveDi then
          DiObserver := NewDiLogObserver(LogFactory.Logger('shop.di'));
        if Config.ObserveHttp or Config.ObserveSql then
          HttpObserver := NewHttpLogObserver(LogFactory.Logger('shop.http'), Config.ObserveHttp);
      end;
      Phase := 'database pool';
      Pool := SqlCreatePool(Config.Database);
      Services := TPetshopServices.Create();
      if Config.ObserveSql and (LogFactory <> nil) then
      begin
        Target.SystemName := 'postgresql';
        ObservedPool := TSqlObservedPool.Create(Pool, NewSqlLogObserver(
          LogFactory.Logger('shop.sql')), Target, 'petshop');
        Pool := nil;
        Acquire := function(const RequestOperation: TSqlOperation): TSqlConnection
          begin Result := ObservedPool.Acquire(RequestOperation); end;
      end
      else
        Acquire := function(const RequestOperation: TSqlOperation): TSqlConnection
          begin Result := Pool.Acquire(RequestOperation); end;
      Services.Acquire := Acquire;
      Operation := SqlDeadline(MonotonicNowNs() + 5000000000);
      Probe := Acquire(Operation);
      Probe.Close();
      Probe := nil;

      Phase := 'listener startup';
      SetSignal(2, @StopSignal);
      SetSignal(15, @StopSignal);
      App := TShopApplication.Create();
      App.Start(Config,
        procedure(Builder: TContainerBuilder)
        begin
          Builder.RegisterInstance<IOwnerRepository>(NewOwnerRepository());
          Builder.RegisterInstance<IPetRepository>(NewPetRepository());
          Builder.RegisterInstance<IVisitRepository>(NewVisitRepository());
          Builder.RegisterInstance<IPetTypeRepository>(NewPetTypeRepository());
          Builder.RegisterInstance<IVetRepository>(NewVetRepository());
        end,
        procedure(Container: TContainer; Routing: TRouting)
        begin
          Services.Owners := Container.InstanceOf<IOwnerRepository>();
          Services.Pets := Container.InstanceOf<IPetRepository>();
          Services.Visits := Container.InstanceOf<IVisitRepository>();
          Services.PetTypes := Container.InstanceOf<IPetTypeRepository>();
          Services.Vets := Container.InstanceOf<IVetRepository>();
          Services.Repositories := TPersistenceService.Create();
          RegisterShopRepositories(Services.Repositories, Services.Owners, Services.Pets,
            Services.Visits, Services.PetTypes, Services.Vets);
          Routing.Get('/ready', procedure(Request: THttpRequest; Response: THttpResponse)
            begin Health(Request, Response); end);
          BindPetshop(Routing, Services);
        end, DiObserver, HttpObserver);
      WriteLn('SHOP_READY ', App.BoundPort());
      try Logger.At(llInfo).Log('listener ready port=%d', [App.BoundPort()]) except end;

      Phase := 'shutdown';
      while StopRequested = 0 do Sleep(50);
      if not App.Drain(Config.DrainMs) then
      begin
        Stats := App.Snapshot();
        try Logger.At(llWarn).Log('drain timeout current=%d peak=%d',
          [Stats.CurrentHandlers, Stats.PeakHandlers]) except end;
        App.ForceStop();
      end;
    except
      on E: EShopConfig do
      begin
        WriteLn(StdErr, 'Blaise Shop configuration: ', E.Message);
        Result := 1;
      end;
      on E: Exception do
      begin
        try Logger.At(llError).Log('phase=%s exception_type=%s', [Phase, E.ClassName]) except end;
        WriteLn(StdErr, 'Blaise Shop failed during ', Phase, ' (', E.ClassName, ')');
        Result := 1;
      end;
    end;
  finally
    try
      try
        if App <> nil then App.ReleaseServices();
      finally
        if Services <> nil then Services.Acquire := nil;
        if ObservedPool <> nil then ObservedPool.Close();
        if Pool <> nil then Pool.Close();
      end;
    finally
      if LogFactory <> nil then
        try
          try
            Dropped := LogFactory.Dropped('debug_queue');
            if Dropped > 0 then Logger.At(llWarn).Log('diagnostic_events_dropped=%d', [Dropped]);
          except
          end;
          try LogFactory.Flush() finally LogFactory.Shutdown() end;
        except
          WriteLn(StdErr, 'Blaise Shop could not flush all diagnostics');
        end;
    end;
  end;
end;

begin
  Halt(Main());
end.
