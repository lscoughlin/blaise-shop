# Petshop resources

`backend/petshop/` provides the Blaise Shop implementations of
`IWebResource`. Each resource binds the routes it serves and defines
their [transaction boundary](../repository/readme.md#resource-owned-transactions)
through the [resource library](../resource/readme.md). When a resource
mounts a subresource, the subresource defines the boundary for its own
routes.

Route handlers read request data and call application code. Application
code applies Petshop rules and uses the
[concrete repositories](../repository/readme.md) to load and persist
entities. Handlers set the status, headers, and body needed by the
Spring Petclinic React frontend on the response supplied by the router.

The owner, pet, visit, pet-type, and veterinarian resources serve the
React client's API under `/api`. An owner read includes pets, pet types,
and visits. A vet read includes specialties. Date-only values use
`YYYY/MM/DD` on the wire. Mutations validate the editable fields and
check parent identifiers before writing. Validation errors return JSON
with a `fieldErrors` object keyed by field name.
