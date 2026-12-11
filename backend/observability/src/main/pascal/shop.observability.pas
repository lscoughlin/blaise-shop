unit Shop.Observability;

interface

uses Blaise.Di.Observer, Shop.Http, Slog.Api, Sql.Observability;

function NewDiLogObserver(Logger: TLogger): IContainerObserver;
function NewHttpLogObserver(Logger: TLogger; IncludeSuccess: Boolean): IHttpRequestObserver;
function NewSqlLogObserver(Logger: TLogger): TSqlObserver;

implementation

uses Async.Fibers, Slog.Context;

const
  DiEvents: array[TContainerEventKind] of string =
    ('build', 'lookup', 'lookup_list', 'initialize_start', 'initialize');
  DiOutcomes: array[TContainerEventOutcome] of string =
    ('pending', 'success', 'missing', 'failed');
  SqlOperations: array[TSqlObservedOperation] of string =
    ('connect', 'pool_acquire', 'pool_lease', 'pool_reset', 'exec', 'query',
     'batch', 'command_set', 'begin', 'commit', 'rollback');
  SqlOutcomes: array[TSqlObservedOutcome] of string =
    ('success', 'failed', 'timed_out', 'cancelled');

type
  TDiLogObserver = class(IContainerObserver)
  private
    FLogger: TLogger;
  public
    constructor Create(Logger: TLogger);
    procedure OnEvent(const Event: TContainerEvent);
  end;

  TRequestLogScope = class
    Context: TLogContext;
    StartNs: Int64;
  end;

  THttpLogObserver = class(IHttpRequestObserver)
  private
    FLogger: TLogger;
    FIncludeSuccess: Boolean;
  public
    constructor Create(Logger: TLogger; IncludeSuccess: Boolean);
    function Start(const RequestId, Method: string): TObject;
    procedure Complete(const Scope: TObject; const RequestId, Method, RouteTemplate: string;
      StatusCode: Int; const FailurePhase: string);
  end;

  TSqlLogState = class(TSqlObserverState)
    RequestId: string;
  end;

  TSqlLogObserver = class(TSqlObserver)
  private
    FLogger: TLogger;
    procedure LogResult(const Phase: string; const Started: TSqlObservationStart;
      const Finished: TSqlObservationResult; State: TSqlObserverState);
  public
    constructor Create(Logger: TLogger);
    function OperationStarted(const Started: TSqlObservationStart): TSqlObserverState; override;
    procedure OperationFinished(const Started: TSqlObservationStart;
      const Finished: TSqlObservationResult; State: TSqlObserverState); override;
    procedure CursorFinished(const Query: TSqlObservationStart;
      const Finished: TSqlCursorResult; State: TSqlObserverState); override;
    procedure PoolStateChanged(const State: TSqlPoolState); override;
  end;

constructor TDiLogObserver.Create(Logger: TLogger);
begin
  FLogger := Logger;
end;

procedure TDiLogObserver.OnEvent(const Event: TContainerEvent);
var Level: TLogLevel;
begin
  Level := llDebug;
  case Event.Outcome of
    ceoMissing: Level := llWarn;
    ceoFailed: Level := llError;
  end;
  FLogger.At(Level).Log('event=%s type=%s qualifier=%s outcome=%s elapsed_ns=%d',
    [DiEvents[Event.Kind], Event.TypeName, Event.Qualifier,
     DiOutcomes[Event.Outcome], Event.ElapsedNs]);
end;

constructor THttpLogObserver.Create(Logger: TLogger; IncludeSuccess: Boolean);
begin
  FLogger := Logger;
  FIncludeSuccess := IncludeSuccess;
end;

function THttpLogObserver.Start(const RequestId, Method: string): TObject;
var Scope: TRequestLogScope;
begin
  Scope := TRequestLogScope.Create();
  Scope.StartNs := MonotonicNowNs();
  Scope.Context := FLogger.Context();
  Scope.Context['request_id'] := RequestId;
  Result := Scope;
end;

procedure THttpLogObserver.Complete(const Scope: TObject;
  const RequestId, Method, RouteTemplate: string; StatusCode: Int;
  const FailurePhase: string);
var
  Level: TLogLevel;
  Duration: Int64;
  FinishContext: TLogContext;
begin
  Level := llDebug;
  if (StatusCode >= 500) or (FailurePhase <> '') then Level := llError
  else if StatusCode >= 400 then Level := llWarn
  else if not FIncludeSuccess then Exit;
  FinishContext := FLogger.Context();
  FinishContext['request_id'] := RequestId;
  Duration := 0;
  if Scope <> nil then Duration := MonotonicNowNs() - TRequestLogScope(Scope).StartNs;
  FLogger.At(Level).Log('method=%s route=%s status=%d elapsed_ns=%d failure_phase=%s',
    [Method, RouteTemplate, StatusCode, Duration, FailurePhase]);
end;

constructor TSqlLogObserver.Create(Logger: TLogger);
begin
  FLogger := Logger;
end;

function TSqlLogObserver.OperationStarted(const Started: TSqlObservationStart): TSqlObserverState;
var State: TSqlLogState;
begin
  State := TSqlLogState.Create();
  CaptureLogContext().TryGetValue('request_id', State.RequestId);
  Result := State;
end;

procedure TSqlLogObserver.LogResult(const Phase: string;
  const Started: TSqlObservationStart; const Finished: TSqlObservationResult;
  State: TSqlObserverState);
var
  Context: TLogContext;
  Level: TLogLevel;
begin
  Context := FLogger.Context();
  Context['request_id'] := '';
  if State <> nil then Context['request_id'] := TSqlLogState(State).RequestId;
  Level := llDebug;
  if Finished.Outcome <> sooSucceeded then Level := llWarn;
  if Finished.OutcomeUnknown or
    ((Started.Operation = sooCommit) and (Finished.Outcome <> sooSucceeded)) then
    Level := llError;
  FLogger.At(Level).Log('phase=%s operation=%s outcome=%s elapsed_ns=%d sqlstate=%s pool_timeout=%d outcome_unknown=%d',
    [Phase, SqlOperations[Started.Operation], SqlOutcomes[Finished.Outcome],
     Finished.ElapsedNs, Finished.SqlState, Ord(Finished.PoolWaitTimedOut),
     Ord(Finished.OutcomeUnknown)]);
end;

procedure TSqlLogObserver.OperationFinished(const Started: TSqlObservationStart;
  const Finished: TSqlObservationResult; State: TSqlObserverState);
begin
  LogResult('operation', Started, Finished, State);
end;

procedure TSqlLogObserver.CursorFinished(const Query: TSqlObservationStart;
  const Finished: TSqlCursorResult; State: TSqlObserverState);
begin
  LogResult('cursor', Query, Finished.Completion, State);
end;

procedure TSqlLogObserver.PoolStateChanged(const State: TSqlPoolState);
var Context: TLogContext;
begin
  Context := FLogger.Context();
  Context['request_id'] := '';
  FLogger.At(llDebug).Log('phase=pool pool=%s used=%d idle=%d pending=%d max=%d',
    [State.PoolName, State.UsedSessions, State.IdleSessions,
     State.PendingRequests, State.MaxSessions]);
end;

function NewDiLogObserver(Logger: TLogger): IContainerObserver;
begin
  Result := TDiLogObserver.Create(Logger);
end;

function NewHttpLogObserver(Logger: TLogger; IncludeSuccess: Boolean): IHttpRequestObserver;
begin
  Result := THttpLogObserver.Create(Logger, IncludeSuccess);
end;

function NewSqlLogObserver(Logger: TLogger): TSqlObserver;
begin
  Result := TSqlLogObserver.Create(Logger);
end;

end.
