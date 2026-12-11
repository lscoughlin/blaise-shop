# Repository pattern

`backend/repository/` is the shared persistence library. It defines
the repository and persistence service interfaces and provides the
base entity type and field tracking.

`backend/persistence/` depends on that library and contains the concrete
Blaise Shop repositories and entities. Each repository implementation
owns its SQL statements, parameter binding, and row mapping.

At startup, the [application support library](../application/readme.md)
starts the dependency injection container and the web server. The
[resource library](../resource/readme.md) dispatches matching requests
to handlers bound by [Petshop resources](../petshop/readme.md). The
handler calls application code, which applies application rules and uses
the concrete repositories to load and persist entities.

## Entities and field state

Each mapped table has an entity interface derived from `IPersistable`
and an implementation based on `TPersistable`. For example, an
`IOwner` exposes typed properties such as `Id` and `LastName`.
`TPersistable` supplies the common tracking behavior, and the concrete
entity uses `ValueHolder<T>` for each mapped field.

A holder tracks the current value and a baseline, including whether
either is SQL `NULL`. Hydrating an entity establishes a clean baseline
from the row. Assigning a different value marks the field dirty.
Restoring the baseline value clears the dirty flag. A nullable string
distinguishes SQL `NULL` from an empty string. An entity is dirty when
any mapped field is dirty.

If a write succeeds inside a request, subsequent updates in that request
compare against the field values already written to the transaction.
This lets a second update write a value back to its original state.
Commit makes the written values the new persisted baseline. Rollback
discards the transaction's baseline and preserves any pending edits
against the previous persisted values.

## Repository operations

`IRepository<T>` defines `Insert`, `Update`, and `Delete` for one
entity type. Entity-specific interfaces can expose queries such as
`FindById` or `FindByLastName`.

- `Insert` creates a row. The mapping specifies the columns supplied by
  the entity and those generated or defaulted by the database.
- `Update` locates the row by its primary key and writes the dirty,
  writable fields. A clean entity needs no SQL update. An explicitly
  cleared nullable field is included in the update and bound as SQL
  `NULL`.
- `Delete` removes the row identified by the entity's primary key.

`TPersistenceService.GetRepository<T>()` provides the registered
write repository for an entity type. The concrete service exposes the
generic lookup because the compiler does not dispatch generic methods
through interfaces. The backend resolves the query interfaces through
`blaise-di` and registers typed write adapters for those same
repositories. The repositories use the `blaise-sql` client and the
PostgreSQL driver.

## Resource-owned transactions

In `Bind`, each `IWebResource` attaches a transaction filter to the
routes it owns. It registers that filter first among its own filters
so the transaction covers the resource's filters and handler. A mounted
subresource binds the transaction filter for its own routes. The
resource that owns the selected route opens the transaction after any
global filters let dispatch proceed.

The filter opens one database transaction and stores it in a Blaise
application `threadvar` before calling `Next(Request, Response)`.
Every repository operation requires an active transaction and fails
immediately if the `threadvar` has none.

Each repository executes its SQL directly against the shared transaction
when called. A later call within the same boundary can read the effects
of an earlier write. Single-entity and batch writes use the same
transaction. Blaise application `threadvar` storage is fibre-local,
so repository calls that rely on the request transaction stay in the
request's execution context.

If `Next` raises an exception, the filter rolls back and propagates
the failure so the server can produce an HTTP 500 response. If `Next`
returns normally, the sample filter commits below HTTP 400 and rolls
back for 4xx or 5xx responses. This policy also applies
when downstream code catches an exception and returns a response.

The filter clears the `threadvar` when it exits, including when
finalizing the transaction fails. The server sends the response after
the [filter chain](../resource/readme.md#filters) has finished and the
transaction has been finalized.

For example, a handler can update an owner's address and insert a pet
through two repositories. Both calls execute against the same
transaction. If inserting the pet raises an exception that reaches
the transaction filter, the filter rolls back the address update too.
