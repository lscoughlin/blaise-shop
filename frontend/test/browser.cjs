// Contract-shaped in-memory API for repeatable browser smoke tests.
const http = require('node:http');
const https = require('node:https');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const assert = require('node:assert/strict');
const { spawn, execFileSync } = require('node:child_process');
const { chromium } = require('playwright');

const types = [{ id: 1, isNew: false, name: 'cat' }, { id: 2, isNew: false, name: 'dog' }];
const owners = [{ id: 1, isNew: false, firstName: 'George', lastName: 'Franklin', address: 'Main', city: 'Madison', telephone: '123', pets: [{ id: 1, isNew: false, name: 'Leo', birthDate: '2020/01/01', type: types[0], visits: [] }] }];
let lastPetBody;
const api = http.createServer(async (req, res) => {
  const u = new URL(req.url, 'http://localhost');
  const chunks = []; for await (const chunk of req) chunks.push(chunk);
  const body = chunks.length ? JSON.parse(Buffer.concat(chunks)) : {};
  const send = (status, data) => { res.writeHead(status, { 'content-type': 'application/json' }); res.end(status === 204 ? undefined : JSON.stringify(data)); };
  const parts = u.pathname.split('/');
  if (u.pathname === '/api/owners' && req.method === 'GET') return send(200, owners.filter(o => o.lastName.startsWith(u.searchParams.get('lastName') || '')));
  if (u.pathname === '/api/owners' && req.method === 'POST') { if (!body.firstName) return send(400, { fieldErrors: { firstName: { field: 'firstName', message: 'First name is required' } } }); const owner = { ...body, id: owners.length + 1, isNew: false, pets: [] }; owners.push(owner); return send(201, owner); }
  if (u.pathname === '/api/pettypes') return send(200, types);
  if (u.pathname === '/api/vets') return send(200, [{ id: 1, isNew: false, firstName: 'James', lastName: 'Carter', specialties: [{ id: 1, isNew: false, name: 'surgery' }] }]);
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
  await new Promise(resolve => api.listen(0, '127.0.0.1', resolve));
  const portProbe = http.createServer();
  await new Promise(resolve => portProbe.listen(0, '127.0.0.1', resolve));
  const port = portProbe.address().port;
  await new Promise(resolve => portProbe.close(resolve));
  const server = spawn(process.execPath, ['node_modules/vite/bin/vite.js', 'preview', '--host', '127.0.0.1'], { env: { ...process.env, PORT: String(port), BACKEND_ORIGIN: `http://127.0.0.1:${api.address().port}` }, stdio: 'inherit' });
  let browser;
  try {
    const base = `http://127.0.0.1:${port}`;
    for (let n = 0; ; n++) { try { await fetch(base); break; } catch (e) { if (n === 100) throw e; await new Promise(r => setTimeout(r, 100)); } }
    browser = await chromium.launch({ headless: true, args: ['--no-sandbox'] });
    const page = await browser.newPage();
    page.on('pageerror', error => console.error('Browser error:', error));
    await page.goto(base + '/owners/list');
    await page.locator('[name=filter]').fill('Frank');
    await page.getByRole('button', { name: 'Find Owner' }).click();
    await page.getByText('George Franklin').click();
    await page.getByText('Leo').waitFor();
    await page.getByText('Edit Pet').click();
    await page.locator('[name=name]').fill('Leo edited');
    await page.getByRole('button', { name: 'Update Pet' }).click();
    await page.getByText('Leo edited').waitFor();
    assert.equal(Number(lastPetBody.typeId), 1);
    await page.getByText('Edit Pet').click();
    await page.locator('[name=typeId]').selectOption('2');
    await page.getByRole('button', { name: 'Update Pet' }).click();
    await page.getByText('dog', { exact: true }).waitFor();
    assert.equal(Number(lastPetBody.typeId), 2);
    await page.reload(); await page.getByText('dog', { exact: true }).waitFor();
    await page.goto(base + '/owners/new');
    await page.getByRole('button', { name: 'Add Owner' }).click();
    await page.getByText('First name is required').waitFor();
    for (const [field, value] of Object.entries({ firstName: 'Ada', lastName: 'Lovelace', address: 'Street', city: 'London', telephone: '12345' })) await page.locator(`[name=${field}]`).fill(value);
    await page.getByRole('button', { name: 'Add Owner' }).click();
    await page.getByText('Ada Lovelace').waitFor();
    await page.goto(base + '/owners/2/edit');
    await page.locator('[name=city]').fill('Oxford');
    await page.getByRole('button', { name: 'Update Owner' }).click();
    await page.getByText('Oxford').waitFor();
    await page.goto(base + '/owners/2/pets/new');
    await page.locator('[name=name]').fill('Fido');
    await page.locator('[name=typeId]').selectOption('2');
    await page.getByRole('button', { name: 'Add Pet' }).click();
    await page.getByText('Fido').waitFor();
    await page.getByText('Add Visit').click();
    await page.locator('.react-datepicker__input-container input').click();
    await page.locator('.react-datepicker__day:not(.react-datepicker__day--outside-month)').first().click();
    await page.locator('[name=description]').fill('Checkup');
    await page.getByRole('button', { name: 'Add Visit' }).click();
    await page.getByText('Checkup').waitFor();
    await page.goto(base + '/vets'); await page.getByText('surgery').waitFor();
    assert.equal((await page.request.get(base + '/api/missing')).status(), 404);
    console.log('Browser smoke test passed');
  } finally { if (browser) await browser.close(); server.kill(); api.close(); }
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
