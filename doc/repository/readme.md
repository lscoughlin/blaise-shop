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

The persistence service receives a list of typed repository
registrations from the container. Each registration carries its
entity type, which selects the repository for an event's
`Insert<T>`, `Update<T>`, or `Delete<T>`. The write adapters use
the same repositories that the container supplies to resource
constructors for queries. The repositories use the `blaise-sql`
client and the PostgreSQL driver.

## Resource-owned transactions

Each handler that needs the database runs its work inside
`TPersistenceService.Invoke`. Each invocation opens one database
transaction and stores it in a Blaise application `threadvar` before
giving the callback a `TPersistenceEvent`. The event queues entity
actions in the order the callback requests them.
Every repository operation requires an active transaction and fails
immediately if the `threadvar` has none.

Queries execute against the active transaction. Queued actions execute
against that same transaction at flush time. Blaise application
`threadvar` storage is fibre-local,
so repository calls that rely on the request transaction stay in the
request's execution context.

When the callback returns normally, `Invoke` flushes the queued actions
and commits. If the callback or flush raises, `Invoke` rolls back and
propagates the error. A commit failure also propagates to the caller.
Generated values are available when `Invoke` returns successfully.
Expected validation and missing-entity errors reach the HTTP adapter
after rollback and become JSON 400 or 404 responses. Owner creation
and pet updates log unexpected exceptions. Owner creation returns a
generic JSON 500. Pet updates return an empty 500 response.

The persistence service clears the `threadvar` when it finishes,
including when finalizing the transaction fails. The server sends the
response after the handler and the [filter chain](../resource/readme.md#filters)
have returned.

For example, a handler can queue an owner's address update and a pet
insert through the same event. If the insert fails during flush,
`Invoke` rolls back the address update too.
