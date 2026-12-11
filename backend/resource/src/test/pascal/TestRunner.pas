program TestRunner;
uses SysUtils, Streams, Shop.Resource, Shop.Http, Http2.Types, Http2.Messages,
  Http2.Server, Http2.Server.Request, Http2.Server.Exchange;

type
  TState = class
    Log: string;
  end;
  TFilter = class(IWebFilter)
    State: TState;
    Name: string;
    Stop: Boolean;
    procedure Filter(Request: THttpRequest; Response: THttpResponse; Next: HandlerMethod);
  end;
  TResource = class(IWebResource)
    State: TState;
    function Bind(Routing: TRouting): IWebResource;
  end;
  TWriter = class(IHttpResponseWriter)
    Status, Finished: Int;
    Fields: THeaderFields;
    Data: TMemoryOutputStream;
    function GetBody: IOutputStream;
    procedure SendHeaders(Code: Int); overload;
    procedure SendHeaders(Code: Int; const Headers: THeaderFields); overload;
    procedure SendTrailers(const Trailers: THeaderFields);
    procedure Finish;
  end;
  TObserver = class(IHttpRequestObserver)
    Started, Completed: Boolean;
    SeenId, SeenMethod, SeenRoute, SeenPhase: string;
    SeenStatus: Int;
    function Start(const RequestId, Method: string): TObject;
    procedure Complete(const Scope: TObject; const RequestId, Method, RouteTemplate: string; StatusCode: Int; const FailurePhase: string);
  end;

function TObserver.Start(const RequestId, Method: string): TObject;
begin Started := True; SeenId := RequestId; SeenMethod := Method; Result := Self end;
procedure TObserver.Complete(const Scope: TObject; const RequestId, Method, RouteTemplate: string; StatusCode: Int; const FailurePhase: string);
begin Completed := Scope = Self; SeenRoute := RouteTemplate; SeenStatus := StatusCode; SeenPhase := FailurePhase end;

function TWriter.GetBody: IOutputStream; begin Result := Data end;
procedure TWriter.SendHeaders(Code: Int); begin Status := Code end;
procedure TWriter.SendHeaders(Code: Int; const Headers: THeaderFields); begin Status := Code; Fields := Headers end;
procedure TWriter.SendTrailers(const Trailers: THeaderFields); begin end;
procedure TWriter.Finish; begin Finished := Finished+1 end;

procedure TFilter.Filter(Request: THttpRequest; Response: THttpResponse; Next: HandlerMethod);
begin
  State.Log := State.Log + Name;
  if not Stop then Next(Request, Response);
  State.Log := State.Log + LowerCase(Name);
end;
function TResource.Bind(Routing: TRouting): IWebResource;
var F: TFilter; S: TState;
begin
  S := State; F := TFilter.Create(); F.State := S; F.Name := 'L';
  Routing.Filter('/items/{x:.*}', F);
  Routing.Get('/items/{id}', procedure(Request: THttpRequest; Response: THttpResponse)
  begin S.Log := S.Log + Request.Parameters.GetItem('id'); Response.StatusCode := 201 end);
  Routing.Get('/failure', procedure(Request: THttpRequest; Response: THttpResponse)
  begin Response.Body := TMemoryInputStream.Create('discard'); raise Exception.Create('private failure') end);
  Result := Self;
end;
procedure Check(Value: Boolean; const Message: string);
begin if not Value then raise Exception.Create(Message) end;
var Router: IRouter; Routing: TRouting; Global: TFilter; Resource: TResource;
    State: TState; Req: THttpRequest; Res: THttpResponse; Writer: TWriter;
    ServerReq: TServerRequest; Exchange: THttpExchange; Handler: IHttpHandler; Headers: THeaderFields; Input: IInputStream; Observer: TObserver;
begin
  State := TState.Create(); Router := NewRouter(Routing);
  Global := TFilter.Create(); Global.State := State; Global.Name := 'G';
  Routing.Filter('/items/{x:.*}', Global);
  Resource := TResource.Create(); Resource.State := State; Routing.Route('', Resource);
  Req := THttpRequest.Create(); Req.Method := 'GET'; Req.Path := '/items/a%2Fb?id=query'; Res := THttpResponse.Create();
  Router.Dispatch(Req, Res);
  Check(Res.StatusCode = 201, 'route status');
  Check(State.Log = 'GLa/blg', 'filter ordering and decoded parameter');
  Check(Req.Query.GetItem('id') = 'query', 'query separate from path parameters');
  State.Log := ''; Global.Stop := True;
  Req := THttpRequest.Create(); Req.Method := 'GET'; Req.Path := '/items/blocked'; Res := THttpResponse.Create();
  Router.Dispatch(Req, Res); Check(State.Log = 'Gg', 'global early return'); Global.Stop := False;
  State.Log := ''; Req := THttpRequest.Create(); Req.Method := 'POST'; Req.Path := '/items/1'; Res := THttpResponse.Create();
  Router.Dispatch(Req, Res); Check(Res.StatusCode = 405, 'method mismatch');
  Check(State.Log = 'Gg', 'global filters run on method mismatch');
  Req := THttpRequest.Create(); Req.Method := 'GET'; Req.Path := '/missing'; Res := THttpResponse.Create();
  Router.Dispatch(Req, Res); Check(Res.StatusCode = 404, 'missing route');
  Writer := TWriter.Create(); Writer.Data := TMemoryOutputStream.Create();
  ServerReq := TServerRequest.CreateFromValues('GET', 'https', 'localhost', '/items/abc', Headers, nil);
  Observer := TObserver.Create(); Exchange := THttpExchange.Create(ServerReq, Writer); Handler := NewHttpHandler(1048576, Router, Observer);
  Handler.Handle(Exchange); Check(Writer.Status = 201, 'adapter status'); Check(Writer.Finished = 1, 'adapter finish');
  Check(Observer.Started and Observer.Completed, 'observer lifecycle');
  Check((Observer.SeenMethod = 'GET') and (Observer.SeenRoute = '/items/{id}') and (Observer.SeenStatus = 201), 'observer values');
  Headers := Exchange.Response.Headers().ToFields();
  Check((Length(Headers) = 1) and (Headers[0].Name = 'x-request-id'), 'request ID header');
  Writer := TWriter.Create(); Writer.Data := TMemoryOutputStream.Create();
  ServerReq := TServerRequest.CreateFromValues('GET', 'https', 'localhost', '/missing', Headers, nil);
  Exchange := THttpExchange.Create(ServerReq, Writer); Handler.Handle(Exchange);
  Check(Writer.Status = 404, 'adapter missing status'); Check(Writer.Data.ToString() = '{"fieldErrors":{},"message":"Not found"}', 'adapter JSON error');
  Writer := TWriter.Create(); Writer.Data := TMemoryOutputStream.Create();
  ServerReq := TServerRequest.CreateFromValues('GET', 'https', 'localhost', '/failure', Headers, nil);
  Exchange := THttpExchange.Create(ServerReq, Writer); Handler.Handle(Exchange);
  Check(Writer.Status = 500, 'adapter exception status');
  Check(Writer.Data.ToString() = '{"fieldErrors":{},"message":"Internal server error"}', 'adapter sanitized error');
  Writer := TWriter.Create(); Writer.Data := TMemoryOutputStream.Create();
  ServerReq := TServerRequest.CreateFromValues('GET', 'https', 'localhost', '/items/%zz', Headers, nil);
  Exchange := THttpExchange.Create(ServerReq, Writer); Handler.Handle(Exchange);
  Check(Writer.Status = 400, 'malformed path');
  Writer := TWriter.Create(); Writer.Data := TMemoryOutputStream.Create();
  Input := TMemoryInputStream.Create('12345');
  ServerReq := TServerRequest.CreateFromValues('POST', 'https', 'localhost', '/items/abc', Headers, Input);
  Exchange := THttpExchange.Create(ServerReq, Writer); Handler := NewHttpHandler(4, Router, nil); Handler.Handle(Exchange);
  Check(Writer.Status = 413, 'request body limit');
  WriteLn('resource tests passed');
end.
