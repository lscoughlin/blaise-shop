# Resource

The resource library builds on the `http2` components. An
`IWebResource` binds handlers, filters, and subresources to a router.

## Request and response

The router passes the same request and mutable response objects through
the filter chain to the route handler. Path captures go in
`Request.Parameters`, and query values go in `Request.Query`.
`Request.Context` holds request-scoped values shared by filters and
handlers. The handler sets
the response status and any headers or body. A response body is optional.

```pascal
type
  THttpResponse = class
    StatusCode: Integer;
    Headers: THeaderFields;
    Body: IInputStream;
  end;

  THttpRequest = class
    Method: string;
    Path: string;
    Parameters: Map<string, string>;
    Query: Map<string, string>;
    Headers: THeaderFields;
    Body: IInputStream;
    Context: Map<string, TObject>;
  end;

  HandlerMethod = reference to procedure(
    Request: THttpRequest; Response: THttpResponse);
```

## Filters

```pascal
type
  IWebFilter = interface
    procedure Filter(Request: THttpRequest; Response: THttpResponse;
      Next: HandlerMethod);
  end;
```

Matching filters wrap the selected handler in registration order.
The application registers any global filters before binding the
resources so they wrap resource dispatch. A filter calls
`Next(Request, Response)` once during its own call to continue
dispatch. It can also set a response and return without calling
`Next` to skip the remaining filters and the handler.

Work after `Next` runs in reverse order as the calls return. A filter
can inspect or update the response after `Next` returns and use
`finally` for cleanup when downstream code raises. The server can
turn an unhandled exception into a 500 response after the chain
unwinds. When dispatch returns normally, the server sends the shared
response.

Global authentication and debug logging can use this same filter
interface. Authentication can return an HTTP response before the
resource opens a transaction. If debug logging should include requests
that authentication stops, register it before authentication.

Each `IWebResource` binds its transaction filter to the routes it owns.
For a route served by a subresource, the subresource sets the
transaction boundary. The filter wraps the resource's downstream work
and finishes the transaction before the server sends the response.
Handlers and filters complete any database work needed for the response
before they return, including any work required to prepare a streamed
response body.
See [resource-owned transactions](../repository/readme.md#resource-owned-transactions).

## Routing

```pascal
type
  TRouting = interface
    function Get(Path: string; Handler: HandlerMethod): TRouting;
    function Put(Path: string; Handler: HandlerMethod): TRouting;
    function Post(Path: string; Handler: HandlerMethod): TRouting;
    function Delete(Path: string; Handler: HandlerMethod): TRouting;
    function Route(Path: string; Resource: IWebResource): TRouting;
    function Filter(Path: string; WebFilter: IWebFilter): TRouting;
  end;

  IWebResource = interface
    function Bind(Routing: TRouting): IWebResource;
  end;
```

Routes match the HTTP method and path. Path patterns accept named
parameters and regular expressions. The first matching route wins, so
register specific routes before catch-all routes.

```pascal
function TMyResource.Bind(Routing: TRouting): IWebResource;
begin
  Routing
    .Get('/myresource/{id}', MyResourceHandler)
    .Post('/myresource/{id}/{code}', MyResourceHandler)
    .Get('/myresource/{stuff:.*}', MyResourceHandler)
    .Delete('/myresource/{id}', MyResourceHandler);
  Result := Self;
end;
```
