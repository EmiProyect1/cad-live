# Conexión segura con Tailscale

cad-live **no abre puertos a internet**. Todas las PCs se unen a una red privada de [Tailscale](https://tailscale.com), que es gratuita para equipos pequeños, y se usa la misma red en la oficina y desde casa. En la oficina el tráfico va directo por la red local, así que no pierde velocidad.

## 1. Instalar Tailscale en cada PC

1. Descarga Tailscale para Windows desde <https://tailscale.com/download> y abre sesión con **la cuenta del equipo**, la misma en todas las PCs.
2. En la [consola de administración](https://login.tailscale.com/admin/dns), activa **MagicDNS** y **HTTPS Certificates**.
3. Cada PC recibe un nombre del tipo `nombre-pc.tu-tailnet.ts.net`. Lo ves con:

```powershell
tailscale status
```

## 2. Certificado para el servidor

En la PC que hace de servidor, dentro de la carpeta `server`:

```powershell
tailscale cert nombre-pc.tu-tailnet.ts.net
```

Ese comando crea `nombre-pc.tu-tailnet.ts.net.crt` y `.key`. El certificado es válido de verdad (lo emite Let's Encrypt), así que SketchUp lo acepta sin advertencias. Dura unos 90 días: repite el comando para renovarlo.

Pon las rutas en `server/.env`. Los archivos `.crt` y `.key` no se suben al repositorio.

```
TLS_CERT=nombre-pc.tu-tailnet.ts.net.crt
TLS_KEY=nombre-pc.tu-tailnet.ts.net.key
```

Arranca el servidor con `npm start`. Debe mostrar `wss://…`.

## 3. Conectar desde SketchUp

En el panel de cad-live, en el campo «Servidor», escribe:

```
wss://nombre-pc.tu-tailnet.ts.net:8443
```

## Reglas

- **No** redirijas el puerto 8443 en el router.
- Si alguien deja el equipo, quita su dispositivo desde la consola de Tailscale.
- Sin certificado, el servidor funciona con `ws://` sin cifrar. Úsalo solo para pruebas en una misma PC (`ws://localhost:8443`).
