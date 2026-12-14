# cad-live: arquitectura y plan por fases

> **Aprobada el 2026-12-14.** Las decisiones marcadas con *(propuesta)* son mías y se pueden cambiar.
> Base: [investigacion.md](investigacion.md).

**Decisiones del equipo (2026-12-14):**
1. La copia `.skp` periódica la genera un SketchUp conectado; el servidor la verifica y la sube.
2. Se usa Tailscale siempre, también en la oficina. El certificado TLS sale de `tailscale cert`.
3. La primera nube es Google Drive, vía rclone + crypt.
4. Es aceptable que la PC servidor se apague: mientras tanto, todos trabajan en modo sin conexión.

## 1. Idea general

```
 SketchUp A                         Servidor cad-live (Node.js)                 SketchUp B
┌──────────────────────┐   wss    ┌───────────────────────────────┐   wss    ┌──────────────────────┐
│ Plugin Ruby          │◄────────►│ - Valida cada mensaje         │◄────────►│ Plugin Ruby          │
│  observers, GUIDs,   │          │ - Bloqueos por objeto         │          │                      │
│  overlay, bloqueo    │          │ - Ordena cambios (seq)        │          │                      │
│        ▲ ▼           │          │ - Registro de cambios (SQLite)│          │                      │
│ HtmlDialog (JS)      │  https   │ - Archivos de geometría (hash)│          │                      │
│  WebSocket + panel   │◄────────►│ - Copias .skp + rclone crypt ─┼──► Nube (Drive/OneDrive/S3)
└──────────────────────┘          └───────────────────────────────┘          └──────────────────────┘
```

- **El servidor es la única verdad**, como en Figma. Asigna un número de secuencia (`seq`) a cada cambio aceptado, lo guarda **antes** de confirmarlo y luego lo reenvía a los demás.
- **Bloqueos al estilo Revit.** Cuando alguien selecciona un objeto, el plugin lo pide prestado. Si otra persona lo tiene, el objeto se bloquea localmente con el bloqueo nativo de SketchUp (`locked = true`) y se dibuja con el color y el nombre del dueño.
- **Regla de respaldo única:** cualquier cambio local a un objeto que no es tuyo vuelve al estado del servidor. Con esa regla se resuelven los casos raros: que alguien desbloquee a mano, que deshaga con Ctrl+Z un cambio ajeno o que gane una carrera entre dos personas.

## 2. Modelo de datos

**Objeto sincronizado** (fase 1: grupos e instancias de componente del nivel superior):

```
guid        UUID propio, guardado en el atributo "cad_live"/"guid"
version     sube con cada cambio aceptado (como en Excalidraw)
kind        group | component
transform   matriz 4x4 (16 números)
defHash     SHA-256 del .skp de su definición (la geometría)
name, tag (capa), material
deleted     lápida (no se borra de verdad)
updatedBy, updatedAt
```

- **Definición contra instancia** (la idea de Speckle):
  - Mover, rotar o escalar solo envía `transform`, que pesa unos cientos de bytes.
  - La geometría viaja únicamente cuando se crea un objeto o cuando alguien termina de editar su interior. En ese momento el plugin exporta la definición con `ComponentDefinition#save_as` y la sube por HTTPS a `/blobs/<sha256>`, salvo que el servidor ya la tenga.
  - Los demás la descargan y la cargan con `definitions.load`.
- **Al copiar y pegar se duplica el GUID.** Si el plugin ve aparecer un GUID que ya existe en el modelo, le asigna uno nuevo al objeto recién creado.

## 3. Mensajes (WebSocket, JSON)

| Mensaje | Sentido | Contenido |
|---|---|---|
| `hello` | cliente → servidor | token, `deviceId`, último `seq` conocido |
| `welcome` | servidor → cliente | usuarios conectados, bloqueos, instantánea (`seq` y URL) y cambios posteriores a ella |
| `op` | cliente → servidor | `opId`, `create` \| `update` \| `delete`, `guid`, `baseVersion`, propiedades |
| `ack` / `reject` | servidor → cliente | `opId`, `seq`, `version` / motivo + estado actual |
| `lock.req` / `lock.grant` / `lock.deny` / `lock.release` | ambos | `guid`, dueño |
| `presence` | ambos | selección y cámara (limitada a unas 10 por segundo), para "seguir la vista" |
| `saved` | servidor → cliente | para el indicador "Guardado ✓" |

**Validación:**
- Cada mensaje se valida contra un esquema: tipos, rangos y 16 números finitos en la matriz.
- `ws` corta automáticamente lo que pase de 64 KB (`maxPayload`). Los archivos de geometría van por HTTPS, con su propio límite de tamaño.
- Si un cliente envía demasiados mensajes, el servidor lo desconecta.

## 4. Reglas de bloqueo

- **Seleccionar** pide el bloqueo y **deseleccionar** lo libera. Mientras llega la respuesta (milisegundos en la red local) el objeto se puede mover. Si el servidor lo niega, el plugin revierte el cambio.
- **Al desconectarse**, los bloqueos se mantienen **60 s** de gracia por si la persona vuelve. Después se liberan.
- **Por inactividad:** si el objeto queda seleccionado sin cambios durante **15 min**, se libera.
- **El administrador** puede forzar el desbloqueo desde el panel.
- **Componentes repetidos:** editar el interior de uno modifica todas sus copias. Por eso, mientras alguien edita una definición, se bloquean todas sus instancias.
- Los tiempos son configurables en `.env` *(propuesta)*.

## 5. Guardado continuo, copias y nube

1. **Cada cambio aceptado** se escribe en SQLite (en modo WAL) antes del `ack`. Eso es lo que significa "Guardado ✓". El registro sirve también de auditoría: quién, qué, cuándo y el valor anterior.
2. **Cada 5 minutos, si hubo cambios**, se genera una copia `.skp` completa. *(Propuesta, ver la pregunta 1.)*
   - Node.js no puede escribir `.skp`. Lo hace un **SketchUp conectado** con `Model#save_copy` y sube el archivo junto con su hash.
   - El servidor lo escribe en un archivo temporal y verifica el hash, el tamaño y la cabecera `.skp`. Solo entonces lo renombra sobre la versión anterior, con un reemplazo atómico.
   - Si nadie está conectado, no hay cambios y por lo tanto no hace falta copia.
3. **Subida a la nube** con **rclone + crypt**: cifra antes de subir y funciona con Drive, OneDrive o S3 cambiando solo la configuración. Los archivos se nombran `modelo_2026-12-13_1530.skp`.
   - Se conservan las últimas 48 copias y una diaria durante 30 días *(propuesta)*.
   - Solo el servidor sube a la nube.
4. **Al entrar**, cada persona descarga la última copia `.skp` y aplica encima los cambios con `seq` mayor que el de esa copia.

## 6. Sin conexión y reconexión

- El JS del panel reconecta solo, con esperas cada vez más largas (1, 2, 4… hasta 30 s).
- Los cambios pendientes se guardan en un archivo local (`%APPDATA%\cad-live\pendientes.jsonl`). Así sobreviven aunque se cierre SketchUp.
- **Al volver:** el plugin pide los cambios que se perdió y envía sus pendientes, cada uno con su `baseVersion`.
  - Si nadie más tocó el objeto, se acepta.
  - Si otra persona lo cambió, el servidor lo **rechaza y avisa**: "Ana movió *Muro-03* mientras estabas sin conexión". El objeto queda como está en el servidor, y tu versión se conserva como **copia aparte** marcada "conflicto". Así no se pierde nada ni se sobrescribe *(propuesta)*.

## 7. Seguridad

- **Cuentas:** contraseñas con hash argon2id. Después de 5 intentos fallidos, la cuenta se bloquea 15 minutos.
- **Roles:** `admin`, `editor` y `viewer`. Un viewer recibe los cambios pero su plugin no envía nada, y el servidor rechaza cualquier `op` que mande.
- **Sesión:** al iniciar sesión, el servidor entrega un token de dispositivo revocable. El plugin **nunca guarda la contraseña**. El token se guarda cifrado con DPAPI de Windows, que se llama desde Ruby con `Fiddle`, incluido en la biblioteca estándar.
- **Dispositivos y registro:** cada inicio de sesión queda registrado con usuario, dispositivo, IP y resultado. Si alguien entra desde un `deviceId` nuevo, el administrador recibe un aviso en su panel *(propuesta: el correo puede llegar después)*.
- **Red:** wss/TLS. Para trabajar desde fuera se documenta **Tailscale**, sin abrir puertos. *(Ver la pregunta 2: propongo usar Tailscale también en la oficina.)*
- **Secretos:** todo va en `.env`, que está en `.gitignore`. Se incluye un `.env.example` sin valores reales.

## 8. Riesgo principal: deshacer (Ctrl+Z)

SketchUp tiene **una sola pila de deshacer**. Los cambios remotos se aplican como operaciones propias, con el nombre "cad-live: cambio remoto". Después de cada deshacer o rehacer se aplica la regla de respaldo:

- lo que **es tuyo** se envía como cambio nuevo;
- lo que **no es tuyo** vuelve al estado del servidor.

Así, tu Ctrl+Z nunca pisa el trabajo de otra persona. Este comportamiento se prueba desde la fase 0.

## 9. Estructura del repositorio *(propuesta)*

```
cad-live/
  server/        Node.js 24 LTS: ws, node:sqlite, argon2, rclone (proceso externo)
  sketchup/      extensión Ruby (.rbz) + ui/ (HTML/JS del panel)
  docs/          investigacion.md, arquitectura, guías de instalación y de Tailscale
  README.md  CLAUDE.md  LICENSE (MIT)  .env.example  .gitignore
```

Dependencias del servidor: `ws` y `argon2`. Para validar uso código propio pequeño, o `ajv` si los esquemas crecen. No hay framework web: basta el `http` nativo de Node.

## 10. Plan por fases

Cada fase termina con **pruebas automáticas** y una **lista de prueba manual** con dos SketchUp. Para desarrollar se pueden abrir dos ventanas de SketchUp en la misma PC.

### Fase 0: prototipo mínimo (red local)

- **Servidor:** reenvío de mensajes y bloqueos en memoria. Sin cuentas: cada persona escribe su nombre. Cada mensaje se valida igual.
- **Plugin:**
  - GUID para los grupos del nivel superior.
  - Al mover, envía `transform`; al recibir, aplica.
  - Al seleccionar, pide el bloqueo. Lo bloqueado por otro queda con `locked = true` y un recuadro de color con su nombre (Overlay).
- Ambas PCs abren **el mismo .skp**, copiado a mano.
- **Pruebas automáticas:** gestor de bloqueos (conceder, negar, liberar al desconectarse) y validación que rechaza mensajes malformados o demasiado grandes (`node --test`).
- **Prueba manual (criterio de éxito):**
  1. A mueve un grupo y B lo ve en menos de medio segundo.
  2. Mientras A lo tiene seleccionado, B no puede moverlo y ve "A" en el color de A.
  3. A deselecciona y B ya puede moverlo.
  4. A cierra SketchUp y, a los 60 s, el bloqueo se libera.
  5. Ctrl+Z en B no deshace el movimiento de A.

### Fase 1: sincronización completa y registro

- Crear, rotar, escalar y borrar (con lápidas).
- Corrección del GUID duplicado al copiar.
- Geometría por definición (`save_as` y blobs por hash) y edición del interior de grupos o componentes, que se envía al cerrar el grupo.
- Nombre, capa y material.
- SQLite: registro de cambios y de auditoría.
- Al entrar: copia `.skp` + cambios posteriores.
- Panel: conectados con su color, "seguir la vista", indicador "Guardando… / Guardado ✓" y desbloqueo forzado por el administrador.
- **Pruebas:**
  - Reproducir el registro sobre un modelo vacío da el mismo estado.
  - Un GUID duplicado se corrige.
  - Una persona que entra tarde ve exactamente lo mismo que las demás.

### Fase 2: seguridad (antes de usarlo fuera de la oficina)

- Cuentas, argon2, bloqueo temporal, roles, token con DPAPI, registro de inicios de sesión, aviso de dispositivo nuevo, wss con certificado válido, `.env` y guía de Tailscale.
- **Pruebas:**
  - Un viewer no puede editar.
  - Al sexto intento fallido la cuenta queda bloqueada.
  - Un token revocado es rechazado.
  - Sin TLS no conecta.
  - El hash de la contraseña no se puede revertir.

### Fase 3: sin conexión y reconexión

- Reconexión automática, pendientes en disco, `baseVersion`, conflictos con aviso y copia aparte.
- **Pruebas:**
  - Se desconecta el cable, se edita, se reconecta y no se pierde nada.
  - Si dos personas editan el mismo objeto sin conexión, la segunda recibe el aviso y conserva su copia.
  - Se cierra SketchUp sin conexión, se vuelve a abrir y los pendientes siguen ahí.

### Fase 4: copias automáticas y nube

- Copia cada 5 minutos con guardado seguro, rclone crypt, retención de versiones y guía para restaurar.
- **Pruebas:**
  - Si se mata el proceso en medio de una copia, la versión anterior sigue intacta.
  - Lo que se sube a la nube no se puede leer sin la llave.
  - Restaurar una copia funciona.

### Fase 5: empaquetado y documentación

- `.rbz` instalable, el servidor como servicio de Windows, README y CLAUDE.md completos en español.
- **Prueba:** instalación desde cero en una PC limpia siguiendo solo el README.

## 11. Fuera de alcance (fase 1)

- Líneas y caras sueltas.
- Escenas, estilos y secciones.
- Grupos anidados como objetos independientes: viajan dentro de la geometría de su padre.
- AutoCAD y Revit.
- Correo de avisos.
