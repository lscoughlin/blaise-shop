# Frontend

This client is adapted from the `client/` tree of
[spring-petclinic-reactjs](https://github.com/spring-petclinic/spring-petclinic-reactjs)
at commit `4a6c26d99f48d8bfac97352130b9fae4feab2509`. Its upstream
Apache 2.0 license is included in `LICENSE.txt`.

Use Node 22.12 or later in the Node 22 series and npm 10 (tested with
Node 22.12.0 and npm 10.9.0).
Run `npm ci`, then `npm run build` for a
production bundle. Run `npm start` for development or `npm run serve`
after building to serve the bundle. Both listen on loopback, port 3000
by default; set `PORT` to change it. Requests to `/api` are forwarded
unchanged to `BACKEND_ORIGIN` (default `http://127.0.0.1:8080`), before
the SPA fallback. For a TLS backend signed by a local CA, set
`BACKEND_CA` to the CA PEM file. Certificate validation stays enabled.

Run `npm run test:browser` after building, with Playwright's Chromium
and OpenSSL installed. This starts an isolated mock API using the shared
`backend/petshop/src/test/resources/contract/clinic.json` fixture and checks
search, owner and pet edits, visits, veterinary specialties, API errors,
and a nested route refresh. The mock does not replace testing against the
real backend.

Install the matching browser with `npx playwright install chromium` (and
install the platform dependencies Playwright identifies, if needed).

For an already running, seeded stack, set `SHOP_E2E_FRONTEND_URL` to the
frontend origin before `npm test`. The test creates a uniquely named owner
and pet in that database and leaves them there. It expects the demo seed's
George Franklin owner, at least two pet types, and the radiology specialty.
Override these with `SHOP_E2E_SEED_LAST_NAME` (search prefix),
`SHOP_E2E_SEED_OWNER` (full name), and `SHOP_E2E_VET_SPECIALTY` when using
other seed data. No mock server or TLS proxy probe is started in this mode.
