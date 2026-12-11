unit Shop.Http;

interface

uses Shop.Resource, Http2.Server, Http2.Server.Exchange;

type
  IHttpRequestObserver = interface
    function Start(const RequestId, Method: string): TObject;
    procedure Complete(const Scope: TObject; const RequestId, Method, RouteTemplate: string;
      StatusCode: Int; const FailurePhase: string);
  end;

function NewHttpHandler(MaxBodyBytes: Int; const Router: IRouter; const Observer: IHttpRequestObserver): IHttpHandler;

implementation

uses SysUtils, Streams, Uuid, Json.Types;

type
  EBodyTooLarge = class(Exception);
  THandler = class(IHttpHandler)
    Router: IRouter;
    Observer: IHttpRequestObserver;
    MaxBodyBytes: Int;
    procedure Handle(const Exchange: THttpExchange);
  end;

function ReadBody(const Input: IInputStream; Limit: Int): string;
var Buffer: array[0..8191] of Byte; N, Total: Int; Output: TMemoryOutputStream;
begin
  Output := TMemoryOutputStream.Create(); Total := 0;
  if Input <> nil then begin
    repeat
      N := Input.Read(@Buffer[0], 8192);
      if N <= 0 then Break;
      Total := Total + N;
      if (Limit >= 0) and (Total > Limit) then raise EBodyTooLarge.Create('request body too large');
      Output.Write(@Buffer[0], N);
    until False;
  end;
  Result := Output.ToString();
end;

procedure ErrorResponse(var Res: THttpResponse; Code: Int; const Message: string);
begin
  if Res.Body <> nil then try Res.Body.Close() except on E: Exception do begin end end;
  Res := THttpResponse.Create(); Res.StatusCode := Code;
  Res.SetHeader('Content-Type', 'application/json');
  Res.Body := TMemoryInputStream.Create('{"fieldErrors":{},"message":"' + Message + '"}');
end;

procedure ExpectedErrorResponse(var Res: THttpResponse; Error: EHttpError);
var Body, Fields, FieldError: TJSONObject;
begin
  Body := TJSONObject.Create();
  Fields := TJSONObject.Create();
  if Error.FieldName <> '' then
  begin
    FieldError := TJSONObject.Create();
    FieldError.Add('field', Error.FieldName);
    FieldError.Add('message', Error.Message);
    Fields.Add(Error.FieldName, FieldError);
  end;
  Body.Add('fieldErrors', Fields);
  Body.Add('message', Error.Message);
  if Res.Body <> nil then try Res.Body.Close() except end;
  Res := THttpResponse.Create();
  Res.StatusCode := Error.StatusCode;
  Res.SetHeader('Content-Type', 'application/json; charset=utf-8');
  Res.Body := TMemoryInputStream.Create(Body.AsJSON());
end;

procedure THandler.Handle(const Exchange: THttpExchange);
var Req: THttpRequest; Res: THttpResponse; Scope: TObject; Id, Method, Phase, Data: string; Failed: Boolean;
    U: TUuid; I, Sent, N, SentStatus: Int; Output: IOutputStream; Input: IInputStream;
begin
  U := TUuid.RandomUuid(); Id := U.ToString(); Method := Exchange.Request.Method;
  Req := THttpRequest.Create(); Res := THttpResponse.Create(); Scope := nil; Phase := ''; Failed := False;
  SentStatus := 0;
  Req.Method := Method; Req.Path := Exchange.Request.Path; Req.Headers := Exchange.Request.Headers;
  if Observer <> nil then try Scope := Observer.Start(Id, Method) except end;
  try
    try
      Input := Exchange.Request.Body;
      try Data := ReadBody(Input, Self.MaxBodyBytes) finally if Input <> nil then Input.Close() end;
      Req.Body := TMemoryInputStream.Create(Data);
      Router.Dispatch(Req, Res);
      Data := '';
      if Res.Body <> nil then begin
        try
          if Res.StatusCode <> 204 then Data := ReadBody(Res.Body, -1)
        finally Res.Body.Close() end;
      end;
    except
      on E: EBodyTooLarge do begin Failed := True; ErrorResponse(Res, 413, 'Request body too large') end;
      on E: EBadRequest do begin Failed := True; ErrorResponse(Res, 400, 'Bad request') end;
      on E: EHttpError do begin Failed := True; ExpectedErrorResponse(Res, E) end;
      on E: Exception do begin Failed := True; Phase := 'dispatch'; ErrorResponse(Res, 500, 'Internal server error') end;
    end;
    if Failed then begin
      if Res.Body <> nil then begin
        try Data := ReadBody(Res.Body, -1) finally Res.Body.Close() end;
      end else Data := '';
    end;
    Res.SetHeader('X-Request-ID', Id);
    try
      for I := 0 to Length(Res.Headers)-1 do Exchange.Response.AddHeader(Res.Headers[I].Name, Res.Headers[I].Value);
      Exchange.Response.SendHeaders(Res.StatusCode);
      SentStatus := Res.StatusCode;
      if (Res.StatusCode <> 204) and (Length(Data) > 0) then begin
        Output := Exchange.Response.Body; Sent := 0;
        while Sent < Length(Data) do begin
          N := Output.Write(Pointer(Int64(Pointer(Data))+Sent), Length(Data)-Sent);
          if N <= 0 then raise Exception.Create('short response write');
          Sent := Sent + N;
        end;
        Output.Flush();
      end;
    except on E: Exception do begin Phase := 'write'; raise end end;
    try Exchange.Finish() except on E: Exception do begin Phase := 'close'; raise end end;
  finally
    if Observer <> nil then try Observer.Complete(Scope, Id, Method, Req.RouteTemplate,
      SentStatus, Phase) except end;
  end;
end;

function NewHttpHandler(MaxBodyBytes: Int; const Router: IRouter; const Observer: IHttpRequestObserver): IHttpHandler;
var H: THandler;
begin
  if Router = nil then raise Exception.Create('router is required');
  if MaxBodyBytes < 0 then raise Exception.Create('invalid request body limit');
  Router.Freeze();
  H := THandler.Create(); H.Router := Router; H.Observer := Observer; H.MaxBodyBytes := MaxBodyBytes; Result := H;
end;
end.
