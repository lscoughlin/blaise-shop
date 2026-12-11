# Application support

`backend/application/` provides the backend startup sequence.

1. Load the backend configuration from TOML.
2. Initialize the `blaise-di` container with the backend's registrations.
3. Use the [resource library](../resource/readme.md) to configure any
   global filters and bind the [Petshop resources](../petshop/readme.md)
   before starting the web server.

The backend registers the concrete repositories with the container
and supplies the persistence service with a database connection
acquirer. Petshop handlers use that service to open their
[transaction boundaries](../repository/readme.md#resource-owned-transactions).

The [operator guide](operations.md) describes the startup, SQL, and
HTTP events the optional SLog observers provide.
