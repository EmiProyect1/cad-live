// Lee y valida la configuración del .env; un valor raro debe impedir el arranque, no fallar en silencio.
function int(env, name, def, min, max) {
  const raw = env[name] || String(def); // vacío en el .env = valor por defecto
  const n = Number(raw);
  if (!/^\d+$/.test(raw.trim()) || n < min || n > max) {
    throw new Error(`${name} debe ser un número entero entre ${min} y ${max} (llegó "${raw}")`);
  }
  return n;
}

export function readConfig(env) {
  const { TLS_CERT: tlsCert, TLS_KEY: tlsKey } = env;
  if (!tlsCert !== !tlsKey) throw new Error('TLS_CERT y TLS_KEY van juntos: pon los dos o ninguno');
  return {
    port: int(env, 'PORT', 8443, 1, 65535),
    graceMs: int(env, 'LOCK_GRACE_MS', 60000, 0, 24 * 3600 * 1000),
    tlsCert,
    tlsKey,
  };
}
