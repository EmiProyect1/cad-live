// Arranque: lee la configuración de .env (vía --env-file-if-exists) e inicia el servidor.
import { readFileSync } from 'node:fs';
import { startServer } from './server.js';

const { PORT = '8443', TLS_CERT, TLS_KEY, LOCK_GRACE_MS = '60000' } = process.env;
const tls = TLS_CERT && TLS_KEY
  ? { cert: readFileSync(TLS_CERT), key: readFileSync(TLS_KEY) }
  : null;

const srv = await startServer({ port: Number(PORT), tls, graceMs: Number(LOCK_GRACE_MS) });
console.log(`cad-live escuchando en ${tls ? 'wss' : 'ws'}://0.0.0.0:${srv.port}`);
if (!tls) {
  console.warn('AVISO: sin TLS_CERT/TLS_KEY la conexión NO va cifrada. Úsalo solo para desarrollo (ver docs/tailscale.md).');
}
