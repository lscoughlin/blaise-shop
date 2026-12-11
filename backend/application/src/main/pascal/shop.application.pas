unit Shop.Application;

interface

uses Blaise.Di, Blaise.Di.Observer, Async.Executors, Http2.HttpServer, Http2.Server,
  Shop.Config, Shop.Http, Shop.Resource;

type
  TShopRegister = reference to procedure(Builder: TContainerBuilder);
  TShopBind = reference to procedure(Container: TContainer; Routing: TRouting);

  TShopApplication = class
  private
    FIo: TThreadPool;
    FWorkers: TThreadPool;
    FContainer: TContainer;
    FServer: THttpServer;
  public
    procedure Start(Config: TShopConfig; RegisterServices: TShopRegister;
      BindResources: TShopBind; DiObserver: IContainerObserver;
      HttpObserver: IHttpRequestObserver);
    function BoundPort(): Int;
    function Snapshot(): TServerStats;
    function Drain(Milliseconds: Int64): Boolean;
    procedure ForceStop;
    procedure ReleaseServices;
  end;

implementation

uses Http2.Negotiation, Http2.Server.Builder, Http2.Tls.Builder;

procedure TShopApplication.Start(Config: TShopConfig; RegisterServices: TShopRegister;
  BindResources: TShopBind; DiObserver: IContainerObserver;
  HttpObserver: IHttpRequestObserver);
var
  Services: TContainerBuilder;
  Routing: TRouting;
  Router: IRouter;
  Tls: TTlsContextBuilder;
  Builder: THttpServerBuilder;
begin
  Services := ContainerBuilder();
  Services.WithObserver(DiObserver);
  RegisterServices(Services);
  FContainer := Services.Build();
  Router := NewRouter(Routing);
  BindResources(FContainer, Routing);

  FIo := TThreadPool.Create(1, 0);
  FWorkers := TThreadPool.Create(Int32(Config.Workers), 256);
  Tls := ServerTlsBuilder();
  Tls.WithCertificate(Config.CertificateFile, Config.PrivateKeyFile);
  Builder := HttpServerBuilder();
  Builder.WithIOExecutor(FIo).WithHandlerExecutor(FWorkers)
    .WithTls(Tls).WithNegotiation(hnHttp1FallbackWithoutAlpn).WithListen(Config.Listen)
    .WithHttpHandler(NewHttpHandler(Config.MaxBodyBytes, Router, HttpObserver));
  FServer := Builder.Build();
  FServer.Start();
end;

function TShopApplication.BoundPort(): Int;
begin
  Result := Int(FServer.BoundPort());
end;

function TShopApplication.Snapshot(): TServerStats;
begin
  Result := FServer.Snapshot();
end;

function TShopApplication.Drain(Milliseconds: Int64): Boolean;
begin
  Result := (FServer = nil) or FServer.Stop(Milliseconds);
end;

procedure TShopApplication.ForceStop;
begin
  if FServer <> nil then FServer.StopNow();
end;

procedure TShopApplication.ReleaseServices;
begin
  FServer := nil;
  if FWorkers <> nil then FWorkers.Shutdown();
  if FIo <> nil then FIo.Shutdown();
  FWorkers := nil;
  FIo := nil;
  FContainer := nil;
end;

end.
