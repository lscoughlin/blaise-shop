# Petshop resources

`backend/petshop/` provides the Blaise Shop implementations of
`IWebResource`. Each resource binds the routes it serves through the
[resource library](../resource/readme.md). Handlers that use repositories
define their [transaction boundaries](../repository/readme.md#resource-owned-transactions)
by calling `TPersistenceService.Invoke`. The binding factory resolves
the persistence service and the query repositories from the container
and passes them into each resource constructor.

Route handlers read request data and call application code. Application
code applies Petshop rules and uses the
[concrete repositories](../repository/readme.md) to load and persist
entities. Handlers look up the requested entities inside `Invoke`
and raise a 404 there when an entity is missing. They also load any
related data needed for the response inside that invocation. JSON
projection and the success response are built after `Invoke` returns.
They set the status, headers, and body needed by the
Spring Petclinic React frontend on the response supplied by the router.

The owner, pet, visit, pet-type, and veterinarian resources serve the
React client's API under `/api`. An owner read includes pets, pet types,
and visits. A vet read includes specialties. Date-only values use
`YYYY/MM/DD` on the wire. Mutations validate the editable fields and
check parent identifiers before writing. Validation errors return JSON
with a `fieldErrors` object keyed by field name.
