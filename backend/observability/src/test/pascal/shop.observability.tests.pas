unit Shop.Observability.Tests;

interface

uses Blaise.Testing;

type
  TObserverTests = class(TTestCase)
  published
    procedure TestRequestAndSqlCorrelation;
    procedure TestDiMissingAndSqlTimeout;
    procedure TestDiFactoryAndCursorFailures;
    procedure TestGlobalRejectionIsObserved;
  end;

implementation

uses Blaise.Di, Blaise.Di.Observer, Http2.Messages, Http2.Server,
  Http2.Server.Exchange, Http2.Server.Request, Http2.Types, Shop.Http,
  Shop.Observability, Shop.Resource, Slog.Api, Sql.Observability, Streams, SysUtils;

type
  TRecordingLogger = class(TLogger)
    Last: TLogRecord;
    function IsEnabled(Level: TLogLevel): Boolean; override;
    procedure Emit(const Entry: TLogRecord); override;
  end;
  TUnavailable = class
  end;
  TDeny = class(IWebFilter)
    procedure Filter(Request: THttpRequest; Response: THttpResponse; Next: HandlerMethod);
  end;
  TTestWriter = class(IHttpResponseWriter)
    Status: Int;
    function GetBody: IOutputStream;
    procedure SendHeaders(Code: Int); overload;
    procedure SendHeaders(Code: Int; const Headers: THeaderFields); overload;
    procedure SendTrailers(const Trailers: THeaderFields);
    procedure Finish;
  end;

procedure TDeny.Filter(Request: THttpRequest; Response: THttpResponse; Next: HandlerMethod);
begin
  Response.StatusCode := 401;
end;

function TTestWriter.GetBody: IOutputStream;
begin
  Result := nil;
end;

procedure TTestWriter.SendHeaders(Code: Int);
begin
  Status := Code;
end;

procedure TTestWriter.SendHeaders(Code: Int; const Headers: THeaderFields);
begin
  Status := Code;
end;

procedure TTestWriter.SendTrailers(const Trailers: THeaderFields);
begin
end;

procedure TTestWriter.Finish;
begin
end;

function Unavailable(Container: TContainer): TUnavailable;
begin
  raise Exception.Create('private factory details');
end;

function TRecordingLogger.IsEnabled(Level: TLogLevel): Boolean;
begin
  Result := True;
end;

procedure TRecordingLogger.Emit(const Entry: TLogRecord);
begin
  Last := Entry;
end;

procedure TObserverTests.TestRequestAndSqlCorrelation;
var
  Logger: TRecordingLogger;
  Http: IHttpRequestObserver;
  Sql: TSqlObserver;
  Scope: TObject;
  Other: TLogContext;
  Started: TSqlObservationStart;
  Finished: TSqlObservationResult;
  State: TSqlObserverState;
begin
  Logger := TRecordingLogger.Create('capture');
  Http := NewHttpLogObserver(Logger, True);
  Sql := NewSqlLogObserver(Logger);
  Scope := Http.Start('request-a', 'GET');
  Started.Operation := sooCommit;
  State := Sql.OperationStarted(Started);
  Other := Logger.Context();
  Other['request_id'] := 'request-b';
  Finished.Outcome := sooFailed;
  Finished.OutcomeUnknown := True;
  Sql.OperationFinished(Started, Finished, State);
  AssertTrue('completion uses the captured request ID', Logger.Last.Context['request_id'] = 'request-a');
  AssertTrue('commit errors use the error level', Logger.Last.Level = llError);
  AssertTrue('commit operation is recorded', Pos('operation=commit', Logger.Last.Text) >= 0);
  AssertTrue('unknown outcome is recorded', Pos('outcome_unknown=1', Logger.Last.Text) >= 0);
  Other := nil;
  Http.Complete(Scope, 'request-a', 'GET', '/api/owner/{id}', 500, 'dispatch');
  AssertTrue('HTTP outcome has the same request ID', Logger.Last.Context['request_id'] = 'request-a');
  AssertTrue('HTTP error status is recorded', Pos('status=500', Logger.Last.Text) >= 0);
  Scope := nil;
  Sql.OperationFinished(Started, Finished, nil);
  AssertTrue('unassociated operations have no request ID', Logger.Last.Context['request_id'] = '');
end;

procedure TObserverTests.TestDiMissingAndSqlTimeout;
var
  Logger: TRecordingLogger;
  Di: IContainerObserver;
  Sql: TSqlObserver;
  Event: TContainerEvent;
  Started: TSqlObservationStart;
  Finished: TSqlObservationResult;
begin
  Logger := TRecordingLogger.Create('capture');
  Di := NewDiLogObserver(Logger);
  Event.Kind := cekInstanceLookupCompleted;
  Event.Outcome := ceoMissing;
  Event.TypeName := 'MissingService';
  Di.OnEvent(Event);
  AssertTrue('missing registrations use warning level', Logger.Last.Level = llWarn);
  AssertTrue('missing type is recorded', Pos('type=MissingService', Logger.Last.Text) >= 0);
  Sql := NewSqlLogObserver(Logger);
  Started.Operation := sooPoolAcquire;
  Finished.Outcome := sooTimedOut;
  Finished.PoolWaitTimedOut := True;
  Sql.OperationFinished(Started, Finished, nil);
  AssertTrue('pool timeout uses warning level', Logger.Last.Level = llWarn);
  AssertTrue('pool timeout is recorded', Pos('pool_timeout=1', Logger.Last.Text) >= 0);
end;

procedure TObserverTests.TestDiFactoryAndCursorFailures;
var
  Logger: TRecordingLogger;
  Builder: TContainerBuilder;
  Container: TContainer;
  Service: TUnavailable;
  Sql: TSqlObserver;
  Started: TSqlObservationStart;
  Cursor: TSqlCursorResult;
  Raised: Boolean;
begin
  Logger := TRecordingLogger.Create('capture');
  Builder := ContainerBuilder();
  Builder.WithObserver(NewDiLogObserver(Logger));
  Builder.RegisterFactory<TUnavailable>(@Unavailable);
  Container := Builder.Build();
  Raised := False;
  try
    Service := Container.InstanceOf<TUnavailable>();
  except
    on E: Exception do Raised := True;
  end;
  AssertTrue('factory exception survives observation', Raised);
  AssertTrue('failed lookup is an error', Logger.Last.Level = llError);
  AssertTrue('private error stays out of log', Pos('private factory', Logger.Last.Text) < 0);

  Sql := NewSqlLogObserver(Logger);
  Started.Operation := sooQuery;
  Cursor.Completion.Outcome := sooFailed;
  Cursor.Completion.SqlState := '22000';
  Sql.CursorFinished(Started, Cursor, nil);
  AssertTrue('cursor phase is recorded', Pos('phase=cursor', Logger.Last.Text) >= 0);
  AssertTrue('driver SQLSTATE is recorded', Pos('sqlstate=22000', Logger.Last.Text) >= 0);
  Started.Operation := sooRollback;
  Cursor.Completion.Outcome := sooSucceeded;
  Sql.OperationFinished(Started, Cursor.Completion, nil);
  AssertTrue('rollback is recorded', Pos('operation=rollback', Logger.Last.Text) >= 0);
end;

procedure TObserverTests.TestGlobalRejectionIsObserved;
var
  Logger: TRecordingLogger;
  Router: IRouter;
  Routes: TRouting;
  Handler: IHttpHandler;
  Headers: THeaderFields;
  ServerRequest: TServerRequest;
  Writer: TTestWriter;
  Exchange: THttpExchange;
  ReachedHandler: Boolean;
begin
  ReachedHandler := False;
  Logger := TRecordingLogger.Create('capture');
  Router := NewRouter(Routes);
  Routes.Filter('/{path:.*}', TDeny.Create());
  Routes.Get('/api/pettypes',
    procedure(Request: THttpRequest; Response: THttpResponse)
    begin ReachedHandler := True; end);
  Handler := NewHttpHandler(1024, Router, NewHttpLogObserver(Logger, True));
  ServerRequest := TServerRequest.CreateFromValues('GET', 'https', 'localhost',
    '/api/pettypes', Headers, nil);
  Writer := TTestWriter.Create();
  Exchange := THttpExchange.Create(ServerRequest, Writer);
  Handler.Handle(Exchange);
  AssertTrue('auth stops dispatch before the handler', not ReachedHandler);
  AssertTrue('auth response reaches the adapter', Writer.Status = 401);
  AssertTrue('auth rejection is logged', Pos('status=401', Logger.Last.Text) >= 0);
  AssertTrue('auth rejection has a request ID', Logger.Last.Context['request_id'] <> '');
end;

initialization
  RegisterTest(TObserverTests);

end.
