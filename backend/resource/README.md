# Resource and HTTP

Create the dispatcher with `NewRouter(Routing)`. Filters registered directly
on `Routing` are global. Mount each resource with `Routing.Route('', Resource)`
to give it a distinct local filter scope; nested mounts get their own scope.
Filters use full-path patterns, so `/{rest:.*}` matches every absolute path.
Specific routes should be registered before parameter and catch-all routes.

Patterns match the complete raw path. Captures are percent-decoded after
matching, so an encoded slash stays within its segment during matching.
Query values are decoded separately (`+` means space) and stored in `Query`;
path values are in `Parameters`. Malformed percent escapes and NUL bytes
produce a 400 response. Query keys are single-valued: the first occurrence wins,
and a key without `=` has an empty value. Duplicate path parameter names are
rejected at registration. Filters match
their path predicate in registration order, first global and then the owner of
the selected route. A continuation must run synchronously, at most once,
with the same request and response.

Expressions can include capturing groups, character classes, and bounded
quantifiers. Numeric backreferences are rejected because route parameter
wrappers alter the regex engine's group numbering.

`NewHttpHandler(MaxBodyBytes, Router, Observer)` freezes registration and
returns the server handler. Pass a byte limit and `nil` to disable observation.
Call `Router.Freeze()` before concurrent direct dispatch. The adapter buffers
the request and response bodies, closes their streams, and commits the response
only after dispatch unwinds. It emits an independent `X-Request-ID`, even
when no observer is installed. The observer starts before dispatch on the
request fibre and completes after response finish; exceptions in its callbacks
are ignored. Its scope object may hold a monotonic start timestamp. Completion
receives the facade's status and a failure phase (`dispatch`, `write`, or
`close`; empty on success).

Run the local probe with `pasbuild test --compiler "$(command -v blaise)"`.
