// Arranque: lee la configuración de .env (vía --env-file-if-exists) e inicia el servidor.
import { readFileSync } from 'node:fs';
import { startServer } from './server.js';
import { readConfig } from './config.js';

let cfg;
try {
  cfg = readConfig(process.env);
} catch (err) {
  console.error(`Error en la configuración (.env): ${err.message}`);
  process.exit(1);
}
const tls = cfg.tlsCert ? { cert: readFileSync(cfg.tlsCert), key: readFileSync(cfg.tlsKey) } : null;

const srv = await startServer({ port: cfg.port, tls, graceMs: cfg.graceMs });
console.log(`cad-live escuchando en ${tls ? 'wss' : 'ws'}://0.0.0.0:${srv.port}`);
if (!tls) {
  console.warn('AVISO: sin TLS_CERT/TLS_KEY la conexión NO va cifrada. Úsalo solo para desarrollo (ver docs/tailscale.md).');
}
