# Blaise Shop

Blaise Shop is a planned example application that uses the
[Spring Petclinic ReactJS frontend](https://github.com/spring-petclinic/spring-petclinic-reactjs)
with a backend written in Blaise. The application support library loads
TOML configuration, initializes the dependency injection container,
and starts the web server. The resource library builds on `http2`
and dispatches requests through filters to the routes bound by
Petshop's `IWebResource` implementations. Each resource defines the
transaction boundary for its own routes. Repository calls inside that
boundary share one PostgreSQL transaction.

The project currently contains design documentation. The application,
schema, and build tasks below are planned.

## Planned layout

| Path | Contents |
| --- | --- |
| `frontend/` | React frontend reused from Spring Petclinic |
| `backend/` | Blaise modules and the coordinating `project.xml` |
| `backend/application/` | [Application support library](doc/application/readme.md) for configuration, container startup, and the web server |
| `backend/resource/` | [Resource library](doc/resource/readme.md) for `IWebResource`, routing, request context, and filters |
| `backend/petshop/` | [Petshop resources](doc/petshop/readme.md) that implement `IWebResource` |
| `backend/repository/` | [Shared persistence library](doc/repository/readme.md) for repository contracts and entity state |
| `backend/persistence/` | Concrete Blaise Shop repositories and entities |
| `schema/` | Liquibase changelogs, with one changelog file per table |
| `Taskfile.yaml` | Tasks for building and running the application |
| [`doc/`](doc/) | Project design notes |

## Sibling libraries

The backend stack options live in directories alongside `blaise-shop/`.
These links point to the sibling checkouts in the local workspace.

| Directory | Role |
| --- | --- |
| [`../blaise-di/`](../blaise-di/) | Dependency injection |
| [`../http2/`](../http2/) | HTTP components used by the resource library |
| [`../blaise-sql/`](../blaise-sql/) | SQL client and transaction interfaces |
| [`../blaise-sql-pgsql/`](../blaise-sql-pgsql/) | PostgreSQL driver |
| [`../slog-api/`](../slog-api/) | Logging API |
| [`../slog-slog/`](../slog-slog/) | Logging backend |
