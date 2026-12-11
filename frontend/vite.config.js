import { defineConfig } from 'vite';
import { readFileSync } from 'node:fs';
import https from 'node:https';

const target = process.env.BACKEND_ORIGIN || 'http://127.0.0.1:8080';
const backend = new URL(target);
if (!['http:', 'https:'].includes(backend.protocol) || backend.pathname !== '/' || backend.search || backend.hash) {
  throw new Error('BACKEND_ORIGIN must be an HTTP(S) origin');
}
const agent = backend.protocol === 'https:' && process.env.BACKEND_CA
  ? new https.Agent({ ca: readFileSync(process.env.BACKEND_CA) }) : undefined;
const proxy = { '/api': { target, changeOrigin: true, secure: true, agent } };
const port = Number(process.env.PORT || 3000);
export default defineConfig({
  server: { host: '127.0.0.1', port, strictPort: true, proxy },
  preview: { host: '127.0.0.1', port, strictPort: true, proxy }
});
