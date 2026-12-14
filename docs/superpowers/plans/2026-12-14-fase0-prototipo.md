# Fase 0: prototipo mínimo, plan de implementación

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Objetivo:** dos SketchUp 2026 en red (vía Tailscale). Si una persona mueve un grupo, la otra lo ve moverse. Mientras una persona tiene el grupo seleccionado, la otra no puede editarlo y ve el nombre y el color del dueño.

**Arquitectura:**
- Un servidor Node.js mantiene en memoria los bloqueos y la última transformación conocida de cada objeto, y reenvía los cambios.
- La extensión Ruby detecta los cambios con observers, los envía a través de un `UI::HtmlDialog` (el JS abre el WebSocket), aplica lo que llega del servidor, bloquea lo ajeno con `locked = true` y lo dibuja con un `Sketchup::Overlay`.
- Una sola regla, `reconcile`, decide qué hacer después de cualquier cambio local o deshacer: enviar o revertir.

**Tecnología:**
- Node.js ≥ 22.9 (en esta PC hay 26.15) con la dependencia `ws`; las pruebas usan `node --test`.
- Ruby de SketchUp 2026, sin gemas.
- HTML y JS sin framework.

**Spec:** [docs/propuesta-arquitectura.md](../../propuesta-arquitectura.md) (secciones 1–4, 8 y 10 «Fase 0»). Contexto en [docs/investigacion.md](../../investigacion.md).

## Restricciones globales

- **Idioma:** documentación, mensajes al usuario y comentarios en español. Los identificadores de código van en inglés.
- **Licencia:** MIT.
- **Legal:** no usar código ni formatos cerrados de Autodesk o Trimble. Solo la API pública de SketchUp.
- **Secretos:** ninguno en el código. Todo va en `server/.env`, que está en `.gitignore`; el repositorio incluye `server/.env.example`.
- **Límite de mensaje WebSocket:** `maxPayload` = 64 KiB.
- **Lotes:** un mensaje lleva como máximo **1000 GUIDs o cambios**.
- **Limitador:** más de **100 mensajes por segundo** de un mismo cliente provoca su desconexión (código 1008).
- **Gracia por desconexión:** los bloqueos se mantienen `LOCK_GRACE_MS`, con un valor por defecto de **60000**.
- **TLS:** si `TLS_CERT` y `TLS_KEY` están en `.env`, el servidor usa wss (certificado de `tailscale cert`). Si no están, usa ws plano y avisa en consola que es **solo para desarrollo**.
- **GUID:** UUID v4 en minúsculas, guardado en el atributo `"cad_live"` → `"guid"` de grupos e instancias del **nivel superior**.
- **Transformación:** arreglo de 16 números finitos, en el orden de `Geom::Transformation#to_a`.
- **Nombre de usuario:** de 1 a 40 caracteres.
- **Paleta de colores:** se asigna por orden de entrada, en ciclo: `#e6194b #3cb44b #4363d8 #f58231 #911eb4 #42d4f4 #f032e6 #9a6324`.
- **Sin dependencias** fuera de `ws` en el servidor, y ninguna en el plugin.

## Protocolo de la fase 0 (JSON, campo `t`)

| Mensaje | Dirección | Contenido |
|---|---|---|
| `hello` | C→S | `clientId` (uuid), `name` |
| `lock.req` | C→S | `guids[]` |
| `lock.release` | C→S | `guids[]` |
| `op` | C→S | `changes: [{guid, transform[16]}]` |
| `welcome` | S→C | `you: {id, color}`, `users: [{id, name, color}]`, `locks: [{guid, owner}]`, `objects: [{guid, transform}]` |
| `users` | S→C | `users: [...]` (al entrar o salir alguien) |
| `lock.state` | S→C | `locks: [{guid, owner}]`; `owner` es un id de usuario o `null` |
| `op` | S→C | `from`, `changes`. Se envía a **todos, incluido quien lo mandó**: ese eco sirve como confirmación |
| `reject` | S→C | `guids[]`: cambios rechazados porque el objeto está bloqueado por otra persona |
| `error` | S→C | `error`: mensaje inválido. La conexión sigue abierta |

**Reglas del servidor:**

- `lock.req`:
  - concede los GUIDs que están libres o que ya son del solicitante;
  - responde a quien pidió con `lock.state` y el dueño real de **todos** los GUIDs pedidos;
  - avisa a los demás solo de los GUIDs concedidos.
- `op`:
  - acepta los cambios cuyo objeto no está bloqueado por otra persona, guarda la transformación y reenvía los aceptados a todos;
  - responde con `reject` para los demás.
- `hello` con un `clientId` que está en periodo de gracia cancela el temporizador y conserva sus bloqueos.

## Review Focus

1. **Dos personas piden el mismo GUID casi a la vez:** exactamente una lo obtiene y la otra recibe `lock.state` con el dueño real. *(Tarea 2)*
2. **`transform` con `1e999` (Infinity tras `JSON.parse`), 15 o 17 números, o texto:** se rechaza con `error` y el servidor sigue atendiendo. *(Tarea 1)*
3. **Reconexión dentro del periodo de gracia con el mismo `clientId`:** conserva los bloqueos y nadie recibe un `lock.state` de liberación. *(Tarea 3)*
4. **B envía `op` sobre un objeto que tiene A:** B recibe `reject` y C no recibe nada. *(Tarea 3)*
5. **Seleccionar 500 grupos a la vez:** viaja un solo `lock.req` con 500 GUIDs y no se dispara el limitador. *(Tareas 1 y 3; el plugin agrupa la selección en la tarea 5)*

---

### Tarea 1: base del repositorio y validación de mensajes

**Archivos:**
- Crear: `README.md`, `CLAUDE.md`, `LICENSE`, `.gitignore`, `server/package.json`, `server/.env.example`, `server/src/validate.js`
- Prueba: `server/test/validate.test.js`

**Interfaces:**
- Produce: `parseMessage(raw: string | Buffer) → {ok: true, msg} | {ok: false, error: string}`. Exporta `MAX_BATCH = 1000`.

- [ ] **Paso 1:** `git init`. Crear:
  - `.gitignore` con `node_modules/`, `.env`, `*.skb` y `*.skp~`;
  - `LICENSE` MIT;
  - `README.md` corto en español: qué es, que está en fase 0 y cómo se arranca (detalles en la tarea 6);
  - `CLAUDE.md` en español: estructura de carpetas, comandos de prueba, reglas legales, que los secretos van en `.env` y que la documentación va en español;
  - `server/package.json` con `"type": "module"`, la dependencia `ws` y los scripts `"test": "node --test"` y `"start": "node --env-file-if-exists=.env src/main.js"`;
  - `server/.env.example` con `PORT=8443`, `TLS_CERT=`, `TLS_KEY=` y `LOCK_GRACE_MS=60000`.

  Ejecutar `npm install` dentro de `server/`.
- [ ] **Paso 2: escribir las pruebas que fallan** en `server/test/validate.test.js`:
  - `hello` válido → `ok: true`;
  - `name` vacío o de 41 caracteres → error;
  - `clientId` que no es UUID → error;
  - `lock.req` con 0 o con 1001 GUIDs → error, y con 1000 → ok;
  - `op` con `transform` de 15 o de 17 números → error;
  - `'{"t":"op","changes":[{"guid":"<uuid>","transform":[1e999,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1]}]}'` → error;
  - `transform` con un texto dentro → error;
  - texto que no es JSON → error;
  - `t` desconocido → error;
  - campo extra desconocido → se ignora (`ok: true`).
- [ ] **Paso 3:** ejecutar `npm test` en `server/`. Esperado: FALLA porque `validate.js` no existe.
- [ ] **Paso 4:** implementar `parseMessage` en `server/src/validate.js`. Usar validadores a mano por tipo de mensaje, sin librería. El UUID se valida con la regex `/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/`. Los números con `Number.isFinite`.
- [ ] **Paso 5:** `npm test` → todo PASA.
- [ ] **Paso 6:** commit con el mensaje «base del repo y validación de mensajes».

### Tarea 2: gestor de bloqueos

**Archivos:**
- Crear: `server/src/locks.js`
- Prueba: `server/test/locks.test.js`

**Interfaces:**
- Produce: `createLocks()`, que devuelve:
  - `request(userId, guids) → [{guid, owner}]`
  - `release(userId, guids) → string[]` (los GUIDs liberados)
  - `releaseAll(userId) → string[]`
  - `ownerOf(guid) → string | null`
  - `all() → [{guid, owner}]`

  Es puro: no tiene temporizadores.

- [ ] **Paso 1: pruebas**:
  - A pide g1 y lo obtiene (`[{guid:g1, owner:A}]`);
  - después B pide g1 y g2 → `[{g1, A}, {g2, B}]`;
  - B libera g1 → `[]`, porque no es suyo;
  - A libera g1 → `[g1]`, y `ownerOf(g1)` es `null`;
  - `releaseAll(B)` → `[g2]`;
  - A vuelve a pedir g1 → sigue siendo de A, sin error.
- [ ] **Paso 2:** `npm test` → FALLA.
- [ ] **Paso 3:** implementar con un `Map` de guid → userId.
- [ ] **Paso 4:** `npm test` → PASA.
- [ ] **Paso 5:** commit con el mensaje «gestor de bloqueos».

### Tarea 3: servidor WebSocket

**Archivos:**
- Crear: `server/src/server.js`, `server/src/main.js`
- Prueba: `server/test/server.test.js`

**Interfaces:**
- Consume: `parseMessage` y `MAX_BATCH` (tarea 1); `createLocks` (tarea 2).
- Produce:
  - `startServer({port = 0, tls = null, graceMs = 60000}) → Promise<{port, close()}>`, donde `tls` es `{cert, key}` o `null`;
  - `main.js` lee `PORT`, `TLS_CERT`, `TLS_KEY` y `LOCK_GRACE_MS` de `process.env`, lee los archivos del certificado con `fs.readFileSync` e imprime la URL.

- [ ] **Paso 1: pruebas de integración** con clientes `ws` contra `startServer({graceMs: 200})`:
  - **`welcome`:** A entra y recibe `welcome` con `you.color === '#e6194b'`; B entra y A recibe `users` con 2 personas.
  - **Bloqueo:** A pide g1 → A recibe `lock.state [{g1, A}]` y B recibe lo mismo. B pide g1 → B recibe `lock.state [{g1, A}]` y A no recibe nada.
  - **`op` aceptado:** A envía `op` sobre g1 → A y B reciben `op` con `from === A`.
  - **`op` rechazado:** B envía `op` sobre g1 → B recibe `reject {guids:[g1]}`.
  - **Entrada tardía:** C entra y su `welcome` trae `objects` con la transformación de g1 y `locks` con g1 de A.
  - **Fin de la gracia:** A cierra; a los 300 ms, B recibe `lock.state [{g1, null}]`.
  - **Reconexión dentro de la gracia:** A cierra y entra de nuevo antes de 200 ms con el mismo `clientId` → conserva g1 y B no recibe ninguna liberación.
  - **Mensaje inválido:** `{"t":"zzz"}` → `error`, y la conexión sigue abierta.
  - **Mensaje gigante:** un mensaje de 70 KiB → la conexión se cierra con el código 1009.
  - **Limitador:** 150 mensajes en menos de 1 s → se cierra con el código 1008.
  - **Lote grande:** un `lock.req` con 500 GUIDs → `lock.state` con 500 entradas.
  - **Mensaje antes de `hello`:** cualquier mensaje que no sea `hello` → `error` con el texto `"falta hello"`.
- [ ] **Paso 2:** `npm test` → FALLA.
- [ ] **Paso 3:** implementar `startServer`:
  - un `http.createServer` o `https.createServer`, según `tls`;
  - `new WebSocketServer({server, maxPayload: 65536})`;
  - estado en memoria: `users` (Map id → `{ws, name, color, timer}`), `objects` (Map guid → transform) y los bloqueos;
  - el limitador es un contador por conexión que se reinicia cada segundo;
  - la gracia es un `setTimeout(graceMs)` que llama a `locks.releaseAll` y difunde `lock.state` con `owner: null`.
- [ ] **Paso 4:** `npm test` → todo PASA.
- [ ] **Paso 5:** `npm start` sin `.env` → imprime `ws://0.0.0.0:8443` y el aviso de solo desarrollo.
- [ ] **Paso 6:** commit con el mensaje «servidor websocket con bloqueos y reenvío».

### Tarea 4: lógica pura del plugin

**Archivos:**
- Crear: `sketchup/cad_live/logic.rb`
- Prueba: `sketchup/test/logic_check.rb`, un script con `raise` en cada verificación que imprime `OK` al final. No hay Ruby de sistema, así que se ejecuta en la Consola Ruby de SketchUp con `load 'D:/…/sketchup/test/logic_check.rb'`.

**Interfaces:**
- Produce el módulo `CadLive::Logic` con:
  - `same_transform?(a, b, tol = 1e-9) → bool`, para arreglos de 16 números;
  - `reconcile(local:, server:, owner:, me:) → :send | :revert | :none`;
  - `selection_diff(prev, cur) → [added, removed]`, para `Set`s de GUIDs.

  No usa ninguna API de SketchUp.

- [ ] **Paso 1: escribir `logic_check.rb`** con estos casos:
  - `reconcile(local: t1, server: t1, …)` → `:none`
  - `owner: 'otro', local ≠ server` → `:revert`
  - `owner: nil, local ≠ server` → `:send`
  - `owner: me, local ≠ server` → `:send`
  - `server: nil` (objeto nunca sincronizado) → `:send` si el dueño es `nil` o `me`, y `:none` si el dueño es otra persona
  - `same_transform?` tolera 1e-12 y distingue 1e-6
  - `selection_diff(Set[a,b], Set[b,c])` → `[Set[c], Set[a]]`
- [ ] **Paso 2:** cargarlo en la Consola Ruby de SketchUp → falla porque `logic.rb` no existe.
- [ ] **Paso 3:** implementar `logic.rb`.
- [ ] **Paso 4:** volver a cargarlo → imprime `OK`.
- [ ] **Paso 5:** commit con el mensaje «lógica pura del plugin».

### Tarea 5: extensión de SketchUp (Ruby, panel y overlay)

**Archivos:**
- Crear:
  - `sketchup/cad_live.rb`: registra la `SketchupExtension` «cad-live»;
  - `sketchup/cad_live/main.rb`: menú y estado;
  - `sketchup/cad_live/model_sync.rb`: GUIDs, observers, aplicar y revertir;
  - `sketchup/cad_live/overlay.rb`;
  - `sketchup/cad_live/ui/panel.html` y `sketchup/cad_live/ui/panel.js`.

**Interfaces:**
- Consume: `CadLive::Logic` (tarea 4) y el protocolo de la tabla de arriba.
- **De JS a Ruby:**
  - `sketchup.connected(you)`
  - `sketchup.message(jsonString)`, para todo lo que llega del servidor
  - `sketchup.disconnected()`
- **De Ruby a JS:** `cadLive.send(obj)`, que envía por el socket, y `cadLive.setClientId(id)`.

**Comportamiento que hay que implementar** (cada punto es verificable en la tarea 6):

- [ ] **Paso 1: menú «Extensiones → cad-live».** Tiene dos entradas:
  - **«Preparar modelo compartido»:** asigna un UUID (`SecureRandom.uuid`) a cada grupo o instancia del nivel superior que no tenga uno, y reasigna los duplicados. Todo ocurre en una operación «cad-live: preparar». Al terminar, avisa cuántos asignó y pide guardar el archivo y copiarlo a las demás PCs.
  - **«Abrir panel»:** abre el `HtmlDialog`.
- [ ] **Paso 2: panel.**
  - Campos «Servidor» (URL wss://…) y «Nombre», guardados con `Sketchup.write_default`.
  - Un botón «Conectar».
  - Una lista de conectados, cada uno con su color.
  - El estado «Conectado / Desconectado».
  - Reconexión simple cada 3 s. La reconexión completa es de la fase 3.
  - El `clientId` se genera una vez en Ruby, se guarda con `write_default` y se pasa al panel.
- [ ] **Paso 3: al conectar.**
  - Construir el índice guid → entidad.
  - Llenar `@server` con las transformaciones locales.
  - Aplicar las `objects` y los `locks` que trae `welcome`.
  - Instalar el `SelectionObserver`, el `EntitiesObserver` sobre `model.entities` y el `ModelObserver` (`onTransactionUndo` y `onTransactionRedo`).
- [ ] **Paso 4: selección.** En cada cambio, calcular `selection_diff` sobre los GUIDs seleccionados y enviar **un** `lock.req` con todos los añadidos y **un** `lock.release` con todos los quitados.
- [ ] **Paso 5: cambios locales.**
  - `onElementModified` sobre una entidad con GUID → marcarla como «sucia» y programar `UI.start_timer(0)` una sola vez.
  - En el temporizador, aplicar `reconcile` a cada entidad sucia:
    - con `:send`, agrupar todo en **un** `op`;
    - con `:revert`, aplicar `@server[guid]`.
  - Si `@applying` es verdadero, ignorar el evento (supresión de eco).
- [ ] **Paso 6: deshacer y rehacer.** En `onTransactionUndo` y `onTransactionRedo`, marcar como sucias todas las entidades con GUID y usar el mismo temporizador.
- [ ] **Paso 7: mensajes del servidor.**
  - **`op`:**
    - actualizar `@server`;
    - si `from == yo`, no hacer nada más;
    - si no, poner `@applying = true` y abrir `start_operation("cad-live: cambio remoto", true)`;
    - aplicar `entity.transformation = Geom::Transformation.new(arr)`, desbloqueando temporalmente si la entidad está `locked` y volviendo a bloquear después;
    - cerrar con `commit_operation`.
  - **GUID desconocido:** registrarlo con `puts` y seguir.
  - **`reject`:** revertir esos GUIDs a `@server`.
  - **`lock.state`:**
    - si el dueño es otra persona → `locked = true`, guardar el GUID en `@locked_by_us` y quitarlo de la selección local;
    - si queda libre o es mío y está en `@locked_by_us` → `locked = false`.
    - Los cambios de `locked` van en la operación «cad-live: bloqueo».
  - **Refresco:** tras cualquiera de los anteriores, `model.active_view.invalidate`.
- [ ] **Paso 8: overlay.** Subclase de `Sketchup::Overlay` (id `"cad_live.locks"`, nombre «cad-live»):
  - en `draw`, dibujar con el color del dueño las 12 aristas del `bounds` de cada objeto bloqueado por otra persona, con `view.draw(GL_LINES, …)` y `line_width = 3`;
  - poner el nombre del dueño con `view.draw_text` en la esquina superior del bounds;
  - `getExtents` devuelve `model.bounds`;
  - se registra con `model.overlays.add` y `enabled = true`.
- [ ] **Paso 9: carga en SketchUp.**
  - Copiar o enlazar `sketchup/` en `%APPDATA%\SketchUp\SketchUp 2026\SketchUp\Plugins` y abrir SketchUp. No deben aparecer errores en la Consola Ruby.
  - «Preparar modelo compartido» sobre un archivo con 3 grupos → «3 GUID asignados».
  - Copiar y pegar un grupo y volver a preparar → «1 GUID asignado».
- [ ] **Paso 10:** commit con el mensaje «extensión de SketchUp: sync de transformaciones, bloqueos y overlay».

### Tarea 6: Tailscale, guía de prueba y prueba con dos SketchUp

**Archivos:**
- Crear: `docs/tailscale.md`, `docs/pruebas/fase0.md`
- Modificar: `README.md`, sección «Probar la fase 0»

- [ ] **Paso 1: `docs/tailscale.md`.**
  - Instalar Tailscale en cada PC con la misma cuenta del equipo.
  - Activar MagicDNS y HTTPS en la consola de administración.
  - En la PC servidor, ejecutar `tailscale cert <pc>.<tailnet>.ts.net`.
  - Poner las rutas de los archivos generados en `TLS_CERT` y `TLS_KEY`.
  - URL para el panel: `wss://<pc>.<tailnet>.ts.net:8443`.
  - No abrir puertos en el router.
- [ ] **Paso 2: `docs/pruebas/fase0.md`.** Lista de comprobación copiada de la sección 10 de la spec («Fase 0, prueba manual», criterios 1 a 5), más estos casos:
  - un `op` remoto sobre un GUID que no existe no rompe nada;
  - seleccionar 500 grupos funciona;
  - desbloquear a mano un grupo ajeno y moverlo → vuelve solo a su sitio.
- [ ] **Paso 3: prueba local.** Ejecutar `npm start` y abrir dos ventanas de SketchUp 2026 con copias del mismo `.skp` preparado, conectadas a `ws://localhost:8443`. Recorrer la lista de comprobación.
- [ ] **Paso 4: prueba en dos PCs.** Repetir con wss vía Tailscale. Anotar el resultado de cada criterio en `fase0.md`.
- [ ] **Paso 5:** commit con el mensaje «guía de Tailscale y prueba de fase 0».

---

## Riesgos que la fase 0 debe confirmar o descartar

- **Bloqueo y transformación por API:** ¿`transformation=` funciona sobre un grupo `locked` desde la API? La tarea 5 desbloquea temporalmente por si acaso.
- **Panel oculto:** ¿el JS sigue corriendo con el panel oculto (`hide`, 2026.1)? Si no, el panel debe quedar visible.
- **Deshacer:** ¿cambiar `locked` y aplicar cambios remotos ensucia la pila de deshacer de forma molesta? Se mide en el criterio 5.
- **Herramienta Mover sin seleccionar:** si alguien mueve un grupo que no tiene seleccionado, no hay `lock.req`. En ese caso el servidor acepta el cambio porque el objeto está libre. Es aceptable en la fase 0 y queda anotado para la fase 1.
