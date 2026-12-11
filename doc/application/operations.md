# Diagnosing Blaise Shop

The backend writes listener readiness, shutdown, and startup phases to
SLog. The startup line `SHOP_READY <port>` identifies the bound port
when `[server].listen` ends in `:0`. Use `GET /ready` to confirm that
the listener can answer. Startup also checks out a database connection
before the listener opens.

## Observer configuration

The application TOML points `[logging].config` at a separate
[SLog configuration](../../config/slog.example.toml). Use
`observe_di`, `observe_sql`, and `observe_http` to enable container
events, database events, and successful HTTP completion logs.

For a failing HTTP request, read `X-Request-ID` from the response.
Use that ID to locate the matching HTTP and SQL records in stderr or
JSON Lines output. A rollback or commit failure is logged before the
final HTTP record. A commit record with `outcome_unknown=1` requires
checking the database before repeating the write.

To investigate startup or slow requests, set the relevant scope's
`minimum` to `"debug"` in the SLog TOML and restart the backend.
After collecting diagnostics, return that scope to `"warn"` and
restart again.

| Scope | Diagnostics |
| --- | --- |
| `shop.di` | Missing registrations, failed factories, and lookup duration |
| `shop.sql` | Pool checkout timeouts and occupancy, transaction outcomes, and SQLSTATE |
| `shop.http` | Route template, response status, elapsed time, and dispatch, write, or close failures |

Set a scope's `emitters` to `["stderr", "debug_queue"]` to also write
JSON Lines to `.local/shop.jsonl`. Observer records carry field
allowlists. SQL text, parameter values, request bodies, raw URLs, and
credentials stay out of these records.

With the example local configuration, capture an HTTP request ID and
find the matching events in the JSON Lines file.

```sh
request_id=$(curl -sS --cacert .local/shop-cert.pem -D - -o /dev/null \
  https://127.0.0.1:8443/api/pettypes | tr -d '\r' | \
  awk 'tolower($1) == "x-request-id:" {print $2}')
rg -F "$request_id" .local/shop.jsonl
rg 'phase=|operation=pool_acquire' .local/shop.jsonl
```

If logging fails to start, check the TOML syntax, emitter names, and
the destination's parent directory. If the backend fails during
database pool setup, check the datasource settings and that PostgreSQL
accepts the configured login. Listener startup failures can also
indicate a certificate or port problem.
