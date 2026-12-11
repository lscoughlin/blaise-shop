unit Shop.Resource;

interface

uses SysUtils, Streams, Generics.Collections, Http2.Types;

type
  EBadRequest = class(Exception);
  EHttpError = class(Exception)
    StatusCode: Int;
    FieldName: string;
    constructor Create(Code: Int; const Field, MessageText: string);
  end;
  THttpRequest = class
  public
    Method, Path, RouteTemplate: string;
    Parameters, Query: TDictionary<string, string>;
    Headers: THeaderFields;
    Body: IInputStream;
    Context: TDictionary<string, TObject>;
    constructor Create;
  end;
  THttpResponse = class
  public
    StatusCode: Int;
    Headers: THeaderFields;
    Body: IInputStream;
    constructor Create;
    procedure SetHeader(const Name, Value: string);
  end;
  HandlerMethod = reference to procedure(Request: THttpRequest; Response: THttpResponse);
  IWebFilter = interface
    procedure Filter(Request: THttpRequest; Response: THttpResponse; Next: HandlerMethod);
  end;
  TRouting = interface;
  IWebResource = interface
    function Bind(Routing: TRouting): IWebResource;
  end;
  TRouting = interface
    function Get(Path: string; Handler: HandlerMethod): TRouting;
    function Put(Path: string; Handler: HandlerMethod): TRouting;
    function Post(Path: string; Handler: HandlerMethod): TRouting;
    function Delete(Path: string; Handler: HandlerMethod): TRouting;
    function Route(Path: string; Resource: IWebResource): TRouting;
    function Filter(Path: string; WebFilter: IWebFilter): TRouting;
  end;
  IRouter = interface
    procedure Freeze;
    procedure Dispatch(Request: THttpRequest; Response: THttpResponse);
  end;

function NewRouter(out Routing: TRouting): IRouter;

implementation

uses Text.Regex;

type
  TPattern = class
    Template: string;
    Regex: TRegex;
    Names: TList<string>;
    Groups: TList<Int>;
    constructor Create(const Path: string);
    function Match(const Path: string; Params: TDictionary<string, string>): Boolean;
  end;
  TRoute = class
    Method: string;
    Pattern: TPattern;
    Handler: HandlerMethod;
    Owner: Int;
  end;
  TFilterEntry = class
    Pattern: TPattern;
    Filter: IWebFilter;
    Owner: Int;
  end;
  TRouter = class;
  TScope = class(TRouting)
    [Unretained] Router: TRouter;
    Prefix: string;
    Owner: Int;
    function Add(const Method, Path: string; Handler: HandlerMethod): TRouting;
    function Get(Path: string; Handler: HandlerMethod): TRouting;
    function Put(Path: string; Handler: HandlerMethod): TRouting;
    function Post(Path: string; Handler: HandlerMethod): TRouting;
    function Delete(Path: string; Handler: HandlerMethod): TRouting;
    function Route(Path: string; Resource: IWebResource): TRouting;
    function Filter(Path: string; WebFilter: IWebFilter): TRouting;
  end;
  TRouter = class(IRouter)
    Routes: TList<TRoute>;
    Filters: TList<TFilterEntry>;
    NextOwner: Int;
    Frozen: Boolean;
    constructor Create;
    procedure Freeze;
    procedure Dispatch(Request: THttpRequest; Response: THttpResponse);
  end;
  TChain = class
    Filters: TList<IWebFilter>;
    Handler: HandlerMethod;
    Index: Int;
    procedure Run(Request: THttpRequest; Response: THttpResponse);
  end;
  TContinuation = class
    Chain: TChain;
    Request: THttpRequest;
    Response: THttpResponse;
    Active, Called: Boolean;
    procedure Invoke(Request: THttpRequest; Response: THttpResponse);
  end;

constructor EHttpError.Create(Code: Int; const Field, MessageText: string);
begin
  inherited Create(MessageText);
  StatusCode := Code;
  FieldName := Field;
end;

constructor THttpRequest.Create;
begin
  Parameters := TDictionary<string, string>.Create();
  Query := TDictionary<string, string>.Create();
  Context := TDictionary<string, TObject>.Create();
end;
constructor THttpResponse.Create;
begin
  StatusCode := 200;
end;
procedure THttpResponse.SetHeader(const Name, Value: string);
var I: Int;
begin
  for I := 0 to Length(Headers)-1 do
    if LowerCase(Headers[I].Name) = LowerCase(Name) then begin Headers[I].Value := Value; Exit end;
  I := Length(Headers); SetLength(Headers, I+1); Headers[I].Name := Name; Headers[I].Value := Value;
end;

function Hex(C: Byte): Int;
begin
  if (C >= 48) and (C <= 57) then Exit(C-48);
  if (C >= 97) and (C <= 102) then Exit(C-97+10);
  if (C >= 65) and (C <= 70) then Exit(C-65+10);
  Result := -1;
end;
function Decode(const S: string; Plus: Boolean): string;
var I, A, B: Int;
begin
  Result := ''; I := 0;
  while I < Length(S) do begin
    if S[I] = '%' then begin
      if I+2 >= Length(S) then raise EBadRequest.Create('invalid percent encoding');
      A := Hex(S[I+1]); B := Hex(S[I+2]);
      if (A < 0) or (B < 0) then raise EBadRequest.Create('invalid percent encoding');
      if A*16+B = 0 then raise EBadRequest.Create('invalid percent encoding');
      Result := Result + Chr(A*16+B); I := I+3;
    end else begin
      if (S[I] = '+') and Plus then Result := Result + ' ' else Result := Result + Copy(S, I, 1);
      I := I+1;
    end;
  end;
end;

constructor TPattern.Create(const Path: string);
var I, Start, Colon, Depth, GroupIndex, J: Int; P, Name, Expr, C: string;
    Escaped, InClass: Boolean; PartRegex: TRegex;
begin
  Template := Path; Names := TList<string>.Create(); Groups := TList<Int>.Create(); P := '^'; I := 0; GroupIndex := 1;
  while I < Length(Path) do begin
    C := Copy(Path, I, 1);
    if C = '{' then begin
      I := I+1; Start := I; Depth := 0; Escaped := False; InClass := False;
      while I < Length(Path) do begin
        if Escaped then begin
          if (not InClass) and (Byte(Path[I]) >= 49) and (Byte(Path[I]) <= 57) then
            raise Exception.Create('route expressions cannot use numeric backreferences');
          Escaped := False;
        end
        else if Byte(Path[I]) = 92 then Escaped := True
        else if InClass then begin if Path[I] = ']' then InClass := False end
        else if Path[I] = '[' then InClass := True
        else if Path[I] = '{' then Depth := Depth+1
        else if Path[I] = '}' then begin
          if Depth = 0 then Break;
          Depth := Depth-1;
        end;
        I := I+1;
      end;
      if I = Length(Path) then raise Exception.Create('unterminated route parameter');
      Name := Copy(Path, Start, I-Start); Colon := 0;
      while (Colon < Length(Name)) and (Name[Colon] <> ':') do Colon := Colon+1;
      if Colon < Length(Name) then begin Expr := Copy(Name, Colon+1, Length(Name)-Colon-1); Name := Copy(Name, 0, Colon) end
      else Expr := '[^/]+';
      if (Name = '') or (Expr = '') then raise Exception.Create('invalid route parameter');
      for J := 0 to Names.Count-1 do if Names.Get(J) = Name then raise Exception.Create('duplicate route parameter');
      PartRegex := TRegex.Create(Expr);
      Names.Add(Name); Groups.Add(GroupIndex); GroupIndex := GroupIndex + 1 + PartRegex.GroupCount;
      P := P + '(' + Expr + ')'; I := I+1;
    end else begin
      if (C = '.') or (C = '+') or (C = '*') or (C = '?') or (C = '(') or (C = ')') or (C = '[') or (C = ']') or (C = '^') or (C = '$') or (C = '|') or (C = '\') then P := P + '\';
      P := P + C; I := I+1;
    end;
  end;
  Regex := TRegex.Create(P + '$');
end;
function TPattern.Match(const Path: string; Params: TDictionary<string, string>): Boolean;
var M: TMatch; I: Int;
begin
  M := Regex.Match(Path); Result := M.Success;
  if Result and (Params <> nil) then
    for I := 0 to Names.Count-1 do Params.Add(Names.Get(I), Decode(M.GroupValue(Groups.Get(I)), False));
end;

function Join(const Prefix, Path: string): string;
begin
  if Prefix = '' then Exit(Path);
  if Path = '' then Exit(Prefix);
  if (Prefix[Length(Prefix)-1] = '/') and (Path[0] = '/') then Exit(Prefix + Copy(Path, 1, Length(Path)-1));
  if (Prefix[Length(Prefix)-1] <> '/') and (Path[0] <> '/') then Exit(Prefix + '/' + Path);
  Result := Prefix + Path;
end;
constructor TRouter.Create;
begin Routes := TList<TRoute>.Create(); Filters := TList<TFilterEntry>.Create(); NextOwner := 1 end;
procedure TRouter.Freeze;
begin Frozen := True end;
function TScope.Add(const Method, Path: string; Handler: HandlerMethod): TRouting;
var R: TRoute;
begin
  if Router.Frozen then raise Exception.Create('router is frozen');
  R := TRoute.Create(); R.Method := Method; R.Pattern := TPattern.Create(Join(Prefix, Path)); R.Handler := Handler; R.Owner := Owner;
  Router.Routes.Add(R); Result := Self;
end;
function TScope.Get(Path: string; Handler: HandlerMethod): TRouting; begin Result := Add('GET', Path, Handler) end;
function TScope.Put(Path: string; Handler: HandlerMethod): TRouting; begin Result := Add('PUT', Path, Handler) end;
function TScope.Post(Path: string; Handler: HandlerMethod): TRouting; begin Result := Add('POST', Path, Handler) end;
function TScope.Delete(Path: string; Handler: HandlerMethod): TRouting; begin Result := Add('DELETE', Path, Handler) end;
function TScope.Route(Path: string; Resource: IWebResource): TRouting;
var Child: TScope;
begin
  if Router.Frozen then raise Exception.Create('router is frozen');
  Child := TScope.Create(); Child.Router := Router; Child.Prefix := Join(Prefix, Path); Child.Owner := Router.NextOwner; Router.NextOwner := Router.NextOwner+1;
  Resource.Bind(Child); Result := Self;
end;
function TScope.Filter(Path: string; WebFilter: IWebFilter): TRouting;
var F: TFilterEntry;
begin
  if Router.Frozen then raise Exception.Create('router is frozen');
  F := TFilterEntry.Create(); F.Owner := Owner; F.Pattern := TPattern.Create(Join(Prefix, Path)); F.Filter := WebFilter; Router.Filters.Add(F); Result := Self;
end;
procedure TChain.Run(Request: THttpRequest; Response: THttpResponse);
var F: IWebFilter; C: TContinuation;
begin
  if Index < Filters.Count then begin
    F := Filters.Get(Index); Index := Index+1; C := TContinuation.Create(); C.Chain := Self; C.Request := Request; C.Response := Response; C.Active := True;
    try F.Filter(Request, Response,
      procedure(NextRequest: THttpRequest; NextResponse: THttpResponse)
      begin C.Invoke(NextRequest, NextResponse) end)
    finally C.Active := False end
  end
  else if Handler <> nil then Handler(Request, Response);
end;
procedure TContinuation.Invoke(Request: THttpRequest; Response: THttpResponse);
begin
  if (not Active) or Called then raise Exception.Create('continuation may be called once synchronously');
  if (Request <> Self.Request) or (Response <> Self.Response) then raise Exception.Create('continuation requires the original request and response');
  Called := True; Chain.Run(Request, Response);
end;
procedure TRouter.Dispatch(Request: THttpRequest; Response: THttpResponse);
var I, Q, Start, Eq: Int; R, Selected: TRoute; F: TFilterEntry; Chain: TChain; Allow, Raw, Part, Key, Value: string;
begin
  if not Frozen then Freeze(); Raw := Request.Path; Q := 0; while (Q < Length(Raw)) and (Raw[Q] <> '?') do Q := Q+1;
  Request.Path := Copy(Raw, 0, Q); Decode(Request.Path, False); Start := Q+1;
  while Start < Length(Raw) do begin
    Q := Start; while (Q < Length(Raw)) and (Raw[Q] <> '&') do Q := Q+1;
    Part := Copy(Raw, Start, Q-Start); Eq := 0; while (Eq < Length(Part)) and (Part[Eq] <> '=') do Eq := Eq+1;
    Key := Decode(Copy(Part, 0, Eq), True);
    if Eq < Length(Part) then Value := Decode(Copy(Part, Eq+1, Length(Part)-Eq-1), True) else Value := '';
    if not Request.Query.ContainsKey(Key) then Request.Query.Add(Key, Value);
    Start := Q+1;
  end;
  Selected := nil; Allow := '';
  for I := 0 to Routes.Count-1 do begin
    R := Routes.Get(I);
    if R.Pattern.Match(Request.Path, nil) then begin
      if R.Method = Request.Method then begin Selected := R; Break end;
      if Allow = '' then Allow := R.Method else Allow := Allow + ', ' + R.Method;
    end;
  end;
  Chain := TChain.Create(); Chain.Filters := TList<IWebFilter>.Create();
  if Selected <> nil then begin
    Selected.Pattern.Match(Request.Path, Request.Parameters); Request.RouteTemplate := Selected.Pattern.Template; Chain.Handler := Selected.Handler;
  end else if Allow <> '' then begin
    Chain.Handler := procedure(Rq: THttpRequest; Rs: THttpResponse)
    begin
      Rs.StatusCode := 405; Rs.SetHeader('Allow', Allow); Rs.SetHeader('Content-Type', 'application/json');
      Rs.Body := TMemoryInputStream.Create('{"fieldErrors":{},"message":"Method not allowed"}');
    end;
  end else begin
    Chain.Handler := procedure(Rq: THttpRequest; Rs: THttpResponse)
    begin
      Rs.StatusCode := 404; Rs.SetHeader('Content-Type', 'application/json');
      Rs.Body := TMemoryInputStream.Create('{"fieldErrors":{},"message":"Not found"}');
    end;
  end;
  for I := 0 to Filters.Count-1 do begin
    F := Filters.Get(I);
    if ((F.Owner = 0) or ((Selected <> nil) and (F.Owner = Selected.Owner))) and F.Pattern.Match(Request.Path, nil) then Chain.Filters.Add(F.Filter);
  end;
  Chain.Run(Request, Response);
end;
function NewRouter(out Routing: TRouting): IRouter;
var R: TRouter; S: TScope;
begin
  R := TRouter.Create(); S := TScope.Create(); S.Router := R; S.Prefix := ''; S.Owner := 0; Routing := S; Result := R;
end;
end.
