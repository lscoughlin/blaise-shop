// Contract-shaped in-memory API for repeatable browser smoke tests.
const http = require('node:http');
const https = require('node:https');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const assert = require('node:assert/strict');
const { spawn, execFileSync } = require('node:child_process');
const { randomUUID } = require('node:crypto');
const { chromium } = require('playwright');

const external = process.env.SHOP_E2E_FRONTEND_URL;
const fixture = external ? null : require('../../backend/petshop/src/test/resources/contract/clinic.json');
const types = fixture && fixture.types;
const owners = fixture && [structuredClone(fixture.owner)];
let lastPetBody;
const api = http.createServer(async (req, res) => {
  const u = new URL(req.url, 'http://localhost');
  const chunks = []; for await (const chunk of req) chunks.push(chunk);
  const body = chunks.length ? JSON.parse(Buffer.concat(chunks)) : {};
  const send = (status, data) => { res.writeHead(status, { 'content-type': 'application/json' }); res.end(status === 204 ? undefined : JSON.stringify(data)); };
  const parts = u.pathname.split('/');
  if (u.pathname === '/api/owners' && req.method === 'GET') return send(200, owners.filter(o => o.lastName.startsWith(u.searchParams.get('lastName') || '')));
  if (u.pathname === '/api/owners' && req.method === 'POST') { if (!body.firstName) return send(400, fixture.validationError); const owner = { ...body, id: owners.length + 1, isNew: false, pets: [] }; owners.push(owner); return send(201, owner); }
  if (u.pathname === '/api/pettypes') return send(200, types);
  if (u.pathname === '/api/vets') return send(200, fixture.vets);
  const owner = owners.find(o => o.id === Number(parts[3]));
  if (parts[2] === 'owner' && owner && req.method === 'GET') return send(200, owner);
  if (parts[2] === 'owners' && owner && parts.length === 4 && req.method === 'PUT') { Object.assign(owner, body, { id: owner.id, isNew: false }); return send(200, owner); }
  const pet = owner && owner.pets.find(p => p.id === Number(parts[5]));
  if (parts[4] === 'pets' && owner && req.method === 'POST' && parts.length === 5) { owner.pets.push({ ...body, id: 2, isNew: false, type: types.find(t => t.id === Number(body.typeId)), visits: [] }); return send(204); }
  if (pet && parts.length === 6 && req.method === 'GET') return send(200, pet);
  if (pet && parts.length === 6 && req.method === 'PUT') { lastPetBody = body; Object.assign(pet, body, { type: types.find(t => t.id === Number(body.typeId)) }); return send(204); }
  if (pet && parts[6] === 'visits' && req.method === 'POST') { pet.visits.push({ ...body, id: 1, isNew: false }); return send(204); }
  send(404, { fieldErrors: {}, message: 'Not found' });
});

(async () => {
  let base = external && external.replace(/\/$/, '');
  let server;
  if (!external) {
    await new Promise(resolve => api.listen(0, '127.0.0.1', resolve));
    const portProbe = http.createServer();
    await new Promise(resolve => portProbe.listen(0, '127.0.0.1', resolve));
    const port = portProbe.address().port;
    await new Promise(resolve => portProbe.close(resolve));
    base = `http://127.0.0.1:${port}`;
    server = spawn(process.execPath, ['node_modules/vite/bin/vite.js', 'preview', '--host', '127.0.0.1'], { env: { ...process.env, PORT: String(port), BACKEND_ORIGIN: `http://127.0.0.1:${api.address().port}` }, stdio: 'inherit' });
  }
  let browser;
  try {
    for (let n = 0; ; n++) { try { await fetch(base); break; } catch (e) { if (n === 100) throw e; await new Promise(r => setTimeout(r, 100)); } }
    browser = await chromium.launch({ headless: true, args: ['--no-sandbox'] });
    const page = await browser.newPage();
    page.on('pageerror', error => console.error('Browser error:', error));
    await page.goto(base + '/owners/list');
    await page.locator('[name=filter]').fill(process.env.SHOP_E2E_SEED_LAST_NAME || 'Franklin');
    await page.getByRole('button', { name: 'Find Owner' }).click();
    await page.getByText(process.env.SHOP_E2E_SEED_OWNER || 'George Franklin', { exact: true }).click();
    await page.getByText('Pets and Visits').waitFor();
    if (!external) {
      await page.getByText(fixture.owner.pets[0].name, { exact: true }).waitFor();
      await page.getByText(fixture.owner.pets[0].visits[0].description, { exact: true }).waitFor();
    }
    await page.goto(base + '/owners/new');
    await page.getByRole('button', { name: 'Add Owner' }).click();
    await page.locator('.has-error').first().waitFor();
    if (!external) await page.getByText(fixture.validationError.fieldErrors.firstName.message).waitFor();
    const unique = randomUUID().replace(/-/g, '').slice(0, 12);
    const lastName = `Test${unique}`;
    for (const [field, value] of Object.entries({ firstName: 'Ada', lastName, address: 'Street', city: 'London', telephone: '12345' })) await page.locator(`[name=${field}]`).fill(value);
    await page.getByRole('button', { name: 'Add Owner' }).click();
    await page.getByText(`Ada ${lastName}`).waitFor();
    const ownerPath = new URL(page.url()).pathname;
    assert.match(ownerPath, /^\/owners\/\d+$/);
    await page.goto(base + ownerPath + '/edit');
    await page.locator('[name=city]').fill('Oxford');
    await page.getByRole('button', { name: 'Update Owner' }).click();
    await page.getByText('Oxford').waitFor();
    await page.goto(base + ownerPath + '/pets/new');
    await page.locator('[name=name]').fill('Fido');
    const options = await page.locator('[name=typeId] option').evaluateAll(nodes => nodes.map(node => ({ value: node.value, label: node.textContent })));
    assert.ok(options.length >= 2, 'at least two seeded pet types are required');
    await page.locator('[name=typeId]').selectOption(options[0].value);
    await page.getByRole('button', { name: 'Add Pet' }).click();
    await page.waitForURL('**' + ownerPath);
    await page.getByText('Fido').waitFor();
    await page.getByText('Edit Pet').click();
    await page.locator('[name=name]').fill('Fido edited');
    const editUrl = page.url();
    await page.route('**/api/owners/*/pets/*', route => route.fulfill({ status: 500 }), { times: 1 });
    await Promise.all([
      page.waitForEvent('console', { predicate: msg => msg.text().startsWith('ERROR?!...') }),
      page.getByRole('button', { name: 'Update Pet' }).click()
    ]);
    assert.equal(page.url(), editUrl);
    await page.getByRole('button', { name: 'Update Pet' }).click();
    await page.waitForURL('**' + ownerPath);
    await page.getByText('Fido edited').waitFor();
    if (!external) assert.equal(String(lastPetBody.typeId), options[0].value);
    await page.reload(); await page.getByText(options[0].label, { exact: true }).waitFor();
    await page.getByText('Edit Pet').click();
    await page.locator('[name=typeId]').selectOption(options[1].value);
    await page.getByRole('button', { name: 'Update Pet' }).click();
    await page.waitForURL('**' + ownerPath);
    await page.getByText(options[1].label, { exact: true }).waitFor();
    if (!external) assert.equal(String(lastPetBody.typeId), options[1].value);
    await page.reload(); await page.getByText(options[1].label, { exact: true }).waitFor();
    await page.getByText('Add Visit').click();
    await page.locator('.react-datepicker__input-container input').click();
    await page.locator('.react-datepicker__day:not(.react-datepicker__day--outside-month)').first().click();
    await page.locator('[name=description]').fill('Checkup');
    await page.getByRole('button', { name: 'Add Visit' }).click();
    await page.getByText('Checkup').waitFor();
    await page.goto(base + '/vets'); await page.getByText(process.env.SHOP_E2E_VET_SPECIALTY || 'radiology').waitFor();
    assert.equal((await page.request.get(base + '/api/missing')).status(), 404);
    console.log('Browser smoke test passed');
  } finally { if (browser) await browser.close(); if (server) server.kill(); if (!external) api.close(); }
  if (external) return;
  // Verify the proxy trusts the configured CA for a TLS backend.
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'shop-proxy-'));
  let tlsServer, proxy;
  try {
    execFileSync('openssl', ['req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '1', '-subj', '/CN=localhost', '-addext', 'subjectAltName=IP:127.0.0.1', '-keyout', path.join(dir, 'key.pem'), '-out', path.join(dir, 'cert.pem')], { stdio: 'ignore' });
    tlsServer = https.createServer({ key: fs.readFileSync(path.join(dir, 'key.pem')), cert: fs.readFileSync(path.join(dir, 'cert.pem')) }, (req, res) => { res.writeHead(418); res.end('backend'); });
    await new Promise(resolve => tlsServer.listen(0, '127.0.0.1', resolve));
    const reserve = http.createServer(); await new Promise(resolve => reserve.listen(0, '127.0.0.1', resolve));
    const proxyPort = reserve.address().port; await new Promise(resolve => reserve.close(resolve));
    proxy = spawn(process.execPath, ['node_modules/vite/bin/vite.js', 'preview'], { env: { ...process.env, PORT: String(proxyPort), BACKEND_ORIGIN: `https://127.0.0.1:${tlsServer.address().port}`, BACKEND_CA: path.join(dir, 'cert.pem') }, stdio: 'inherit' });
    let response;
    for (let n = 0; ; n++) { try { response = await fetch(`http://127.0.0.1:${proxyPort}/api/check`); break; } catch (e) { if (n === 100) throw e; await new Promise(r => setTimeout(r, 100)); } }
    assert.equal(response.status, 418); assert.equal(await response.text(), 'backend');
    console.log('TLS proxy CA test passed');
  } finally { if (proxy) proxy.kill(); if (tlsServer) tlsServer.close(); fs.rmSync(dir, { recursive: true, force: true }); }
})().catch(error => { console.error(error); process.exitCode = 1; });
