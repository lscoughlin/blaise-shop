# Blaise Shop

Blaise Shop is an example application that uses the
[Spring Petclinic ReactJS frontend](https://github.com/spring-petclinic/spring-petclinic-reactjs)
with a backend written in Blaise. The application support library loads
TOML configuration, initializes the dependency injection container,
and starts the web server. The resource library builds on `http2`
and dispatches requests through filters to the routes bound by
Petshop's `IWebResource` implementations. Each resource defines the
transaction boundary for its own routes. Repository calls inside that
boundary share one PostgreSQL transaction.

## Layout

| Path | Contents |
| --- | --- |
| `frontend/` | React frontend reused from Spring Petclinic |
| `backend/` | Blaise modules and the coordinating `project.xml` |
| `backend/application/` | [Application support library](doc/application/readme.md) for configuration, container startup, and the web server |
| `backend/resource/` | [Resource library](doc/resource/readme.md) for `IWebResource`, routing, request context, and filters |
| `backend/petshop/` | [Petshop resources](doc/petshop/readme.md) that implement `IWebResource` |
| `backend/repository/` | [Shared persistence library](doc/repository/readme.md) for repository contracts and entity state |
| `backend/persistence/` | Concrete Blaise Shop repositories and entities |
| `backend/observability/` | SLog adapters for container, SQL, and HTTP events |
| `backend/shop/` | The executable and dependency registrations |
| `schema/` | Liquibase changelogs, with one changelog file per table |
| `Taskfile.yaml` | Tasks for building and running the application |
| [`doc/`](doc/) | Project design notes |

## Run locally

Use the sibling libraries below and a Blaise `0.17.0-SNAPSHOT`
compiler with TLS stepping and interface overload support. The
frontend uses Node 22.12 or later in the Node 22 series and npm 10.
The database tasks use PostgreSQL and Liquibase. Install Task, OpenSSL,
and Python 3 for the development commands. Docker is used by the
isolated test suite.

1. Start a PostgreSQL database for the demo. For an empty local Docker
   instance, the following binds PostgreSQL to loopback.

   ```sh
   export SHOP_DB_PASSWORD=shop-local-only
   docker run --rm --name blaise-shop-db -p 127.0.0.1:5432:5432 \
     -e POSTGRES_DB=petshop -e POSTGRES_USER=petshop \
     -e POSTGRES_PASSWORD="$SHOP_DB_PASSWORD" postgres:18-alpine
   ```

2. From the project root, prepare the local TLS certificate, build,
   and migrate the database.

   ```sh
   mkdir -p .local
   openssl req -x509 -newkey rsa:2048 -nodes -days 7 -subj '/CN=localhost' \
     -addext 'subjectAltName=DNS:localhost,IP:127.0.0.1' \
     -keyout .local/shop-key.pem -out .local/shop-cert.pem
   cp config/shop.example.toml config/shop.toml
   export SHOP_DB_PASSWORD=shop-local-only
   export SHOP_DB_USER=petshop
   export SHOP_JDBC_URL=jdbc:postgresql://127.0.0.1:5432/petshop
   task check:tools
   task build
   task db:migrate
   task db:seed
   task run:backend
   ```

3. In a separate shell, start the frontend proxy and open
   `http://127.0.0.1:3000`.

   ```sh
   BACKEND_ORIGIN=https://127.0.0.1:8443 \
     BACKEND_CA="$PWD/.local/shop-cert.pem" task run:frontend
   ```

Search for `Franklin` to see the seeded owner and pets. The local demo
starts without authentication. Deployments can supply a global
authentication filter during router binding.

Set `BLAISE` to select an alternate compiler. Set `SHOP_CONFIG` to read
a different application TOML file. The `SHOP_DB_PASSWORD` environment
variable overrides the password in the datasource table. Relative
certificate, key and SLog config paths are resolved beside the
application TOML file.

## Verify the stack

After building, install Chromium with
`cd frontend && npx playwright install chromium`, then run `task test`
and `task test:e2e` from the project root. The latter runs the browser
against the real backend and uses a disposable PostgreSQL container,
temporary TLS credentials, and ephemeral ports. See the
[operator guide](doc/application/operations.md) for diagnostic settings.

## Sibling libraries

Clone these GitHub repositories alongside `blaise-shop/` using the
repository names as directory names.

| Repository | Role |
| --- | --- |
| [blaise-di](https://github.com/lscoughlin/blaise-di) | Dependency injection |
| [http2](https://github.com/lscoughlin/http2) | HTTP components used by the resource library |
| [blaise-sql](https://github.com/lscoughlin/blaise-sql) | SQL client and transaction interfaces |
| [blaise-sql-pgsql](https://github.com/lscoughlin/blaise-sql-pgsql) | PostgreSQL driver |
| [slog-api](https://github.com/lscoughlin/slog-api) | Logging API |
| [slog-slog](https://github.com/lscoughlin/slog-slog) | Logging backend |
