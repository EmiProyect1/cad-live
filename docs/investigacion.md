# Investigación: cómo resuelven otros la edición colaborativa

Proyecto: **cad-live** · Fase 1: SketchUp 2026 · Fecha: 2026-12-13

Solo usamos fuentes públicas (documentación oficial, blogs de ingeniería y código abierto). No usamos ingeniería inversa ni código cerrado de Autodesk o Trimble.

---

## 1. Revit: worksharing (documentación pública de Autodesk)

**Cómo funciona**

- **Modelo central**: es el archivo maestro. Guarda todos los cambios publicados y también **quién es dueño de cada elemento**. Ese registro de dueños es justo lo que necesitamos para los bloqueos.
- **Modelo local**: cada persona trabaja en una copia propia. Con *Synchronize with Central* (SWC) publica sus cambios y recibe los de los demás. **No es en tiempo real**: los cambios se intercambian solo cuando alguien sincroniza.
- **Worksets**: son conjuntos de elementos (por ejemplo, "Fachada" o "Estructura"). Quien hace "editable" un workset se queda con todos sus elementos. Autodesk recomienda no hacerlo y pedir prestados los elementos uno por uno.
- **Element borrowing** (pedir prestado un elemento):
  - Si nadie más tiene el elemento, Revit te lo presta **automáticamente** en cuanto lo editas, y desde ese momento solo tú puedes editarlo.
  - Si otra persona lo tiene, puedes enviarle una **solicitud de edición** o esperar a que lo libere (*relinquish*).
  - Al sincronizar, los préstamos se devuelven.
  - Si alguien cambió el elemento y ya lo publicó, tu copia queda **desactualizada** y debes recargar antes de editarlo.
  - Si pides prestado un grupo, te llevas todos sus elementos.
- Se ve quién edita cada elemento en la propiedad *Edited by*.

**Qué aprendemos**

- El servidor guarda **una sola verdad**, que incluye a quién pertenece cada objeto.
- El **bloqueo pesimista por elemento** resuelve los conflictos antes de que ocurran. En equipos pequeños la gente lo entiende sin explicación ("eso lo tiene Juan").
- "Tu copia está desactualizada, recarga antes de editar" es la misma regla que usaremos para los cambios hechos sin conexión.
- Su punto débil es la falta de tiempo real: hay que sincronizar a mano y los préstamos duran hasta esa sincronización. Nosotros publicamos cada cambio al instante y liberamos el bloqueo en cuanto la persona deselecciona el objeto.

Fuentes:
- [Worksharing Terminology (Revit 2025)](https://help.autodesk.com/cloudhelp/2025/ENU/Revit-Collaborate/files/GUID-6ED32B4D-4BDE-4AB0-83A8-C2D284AD0950.htm)
- [Borrow Elements (Revit 2025)](https://help.autodesk.com/cloudhelp/2025/ENU/Revit-Collaborate/files/GUID-27E3B22D-79D3-44F5-A630-6E5F614585B4.htm)
- [Best Practices: Working on a Team Project](https://help.autodesk.com/cloudhelp/2022/ENU/Revit-Collaborate/files/GUID-80D390B3-D751-4703-BC79-1A66497C1928.htm)

---

## 2. Figma: multiplayer (blog de ingeniería, Evan Wallace, 2019)

**Cómo funciona**

- Los clientes se conectan por **WebSocket**. Hay un proceso de servidor por documento, y ese servidor es la **autoridad central**.
- **Modelo de datos**: un árbol de objetos. Cada objeto tiene un ID y un mapa de propiedades: `Map<ObjectID, Map<Propiedad, Valor>>`.
- **Conflictos**: gana el último en escribir, **propiedad por propiedad**. No hacen falta relojes, porque el orden lo decide el servidor. Si dos personas cambian propiedades distintas del mismo objeto, ambos cambios se conservan.
- **Aplicación optimista**: cada cliente aplica sus cambios al instante, sin esperar respuesta. Si llega del servidor un cambio que choca con uno propio que el servidor todavía no ha confirmado, el cliente lo ignora. Así no hay parpadeos.
- **IDs**: cada ID nuevo lleva dentro el ID del cliente que lo creó. Así se pueden crear objetos sin conexión y sin preguntar al servidor.
- Crear y borrar son operaciones **explícitas**. Escribir una propiedad en un ID que no existe no crea el objeto.
- **Jerarquía**: el padre de un objeto se guarda como una propiedad del hijo. El orden entre hermanos usa **índices fraccionarios**. El servidor rechaza los cambios que crearían ciclos.
- **Conexión y reconexión**: el cliente descarga una copia fresca, vuelve a aplicar encima sus cambios hechos sin conexión y abre un socket nuevo. Figma lo describe como "la parte simple".
- **Deshacer**: cada quien deshace solo lo suyo. La regla es que deshacer, copiar y rehacer debe dejar el documento igual que antes.
- **Por qué no OT ni CRDT puro**: OT era excesivo y difícil de implementar bien. Se inspiraron en los CRDT (registro de último escritor, conjunto que solo crece), pero como ya tienen un servidor central no necesitan un CRDT completo.
- **Persistencia**: el post de 2019 no la cubre. Fuentes secundarias mencionan que después añadieron un *journal* (registro de cambios) y *checkpoints* periódicos, para que una caída del servidor no pierda lo que no estaba en el último checkpoint. No lo pudimos confirmar en un texto propio de Figma.

**Qué aprendemos**

- Un **servidor autoritativo con último escritor por propiedad** es mucho más simple que OT o CRDT y alcanza para objetos con propiedades. Nuestras propiedades son la transformación, la capa, el material, el nombre y la geometría.
- Cada objeto tiene un **ID estable que el cliente genera** (UUID), así se puede crear sin conexión.
- Usamos **aplicación optimista con supresión de eco**.
- Al reconectar: **copia fresca más los cambios pendientes encima**.
- Para persistir, **registro de cambios más instantánea periódica**. Encaja con el autoguardado tipo Canva que pediste.
- Figma no bloquea objetos, porque le basta con el último escritor. Nosotros sí bloqueamos, como pediste, y eso hace que los conflictos sean casi imposibles mientras hay conexión.

Fuentes:
- [How Figma's multiplayer technology works (copia del autor)](https://madebyevan.com/figma/how-figmas-multiplayer-technology-works/)
- [Realtime editing of ordered sequences](https://www.figma.com/blog/realtime-editing-of-ordered-sequences/)
- [Behind the feature: autosave](https://www.figma.com/blog/behind-the-feature-autosave/)

---

## 3. Speckle (código abierto, Apache 2.0)

**Cómo funciona**

- Es una plataforma de datos para AEC (arquitectura, ingeniería y construcción), con conectores para Revit, Rhino, SketchUp y otros programas.
- Cada objeto tiene un **`id` que es un hash de su contenido**: si el contenido cambia, cambia el id. También tiene un **`applicationId`, el ID estable de la aplicación de origen**. Las referencias entre objetos usan el `applicationId`.
- **Decomposición**: las propiedades grandes, como las mallas, se guardan como objetos separados y se referencian por su hash. Así se reutilizan, y si 100 instancias comparten una geometría, esta se guarda una sola vez.
- Las **instancias** apuntan a una **definición**. Es el mismo modelo que los componentes de SketchUp.
- Los datos se organizan en **Proyecto → Modelo → Versión**. Cada versión apunta a un objeto raíz y guarda autor, mensaje, aplicación y fecha.
- **No es tiempo real**: el usuario envía y recibe versiones a mano, como si fueran *commits*.
- El conector de SketchUp guarda el ID de Speckle **como atributo de la entidad de SketchUp** para saber qué entidad corresponde a qué objeto. Es la misma idea de nuestro GUID propio.

**Qué aprendemos**

- Confirma que hay que guardar **nuestro propio ID estable como atributo**, porque los IDs internos no sirven entre computadoras.
- Separamos **definición** (la geometría, compartida) de **instancia** (la transformación). Mover una instancia es un mensaje diminuto. Solo se transmite geometría cuando cambia una definición.
- La geometría se **direcciona por su contenido** (un hash): si el servidor ya tiene ese archivo, no se vuelve a subir.
- Su historial de versiones con autor y fecha sirve de modelo para nuestro registro de quién cambió qué.
- Lo que no tomamos: el flujo manual de enviar y recibir, y su esquema de datos general. Es demasiado para la fase 1 y no aporta tiempo real.

Fuentes:
- [Speckle – Data schema concepts](https://docs.speckle.systems/developers/data-schema/concepts)
- [Speckle – Object schema](https://docs.speckle.systems/developers/data-schema/object-schema)
- [Speckle SketchUp – advanced settings](https://docs.speckle.systems/legacy/user/sketchup/advanced-settings)
- [Repositorios de Speckle en GitHub](https://github.com/specklesystems)

---

## 4. Excalidraw (código abierto, MIT)

**Cómo funciona**

- El **servidor solo reenvía** mensajes cifrados de extremo a extremo entre los clientes de una "sala" (Socket.IO). No coordina nada y, en el diseño original, no guardaba nada.
- Cada elemento tiene **`version`**, que sube en cada edición, y **`versionNonce`**, un número aleatorio que se genera en cada cambio de versión.
- **Cómo se combinan los cambios**: gana la versión más alta. Si dos versiones empatan, gana el `versionNonce` más bajo, y así todos los clientes llegan al mismo resultado sin coordinarse.
- **Borrado con lápida**: el elemento se marca con `isDeleted` en vez de eliminarse. Si se elimina de verdad, la unión de estados lo "resucita".
- **Problemas que reconocen**: ediciones concurrentes perdidas, elementos que desaparecen mientras alguien los edita y un deshacer sin resolver (vacían la pila de deshacer cuando entra un nuevo participante).

**Qué aprendemos**

- Le damos a cada objeto un **número de versión** y cada cambio dice sobre qué versión se hizo (`baseVersion`). Así detectamos con exactitud los **choques de cambios hechos sin conexión**: si la versión del servidor ya avanzó por obra de otra persona, hay conflicto y avisamos.
- Usamos **lápidas** en los borrados, para que un cliente que vuelve sin conexión no resucite un objeto borrado.
- La sincronización sin servidor que coordine muestra sus límites justo en los casos que nos importan. Confirma que nosotros necesitamos un servidor con autoridad y con bloqueos.
- Lo que no tomamos: el cifrado de extremo a extremo con la llave en la URL. Nuestro servidor **sí** tiene que leer el modelo, porque genera los `.skp` y valida los mensajes. Ciframos el transporte (TLS) y las copias en la nube.

Fuentes:
- [Building Excalidraw's P2P Collaboration Feature](https://plus.excalidraw.com/blog/building-excalidraw-p2p-collaboration-feature)
- [Repositorio de Excalidraw](https://github.com/excalidraw/excalidraw)

---

## 5. Lo que permite la API pública de SketchUp (Ruby)

Verificado en [ruby.sketchup.com](https://ruby.sketchup.com):

| Necesidad | API pública | Desde |
|---|---|---|
| Detectar crear, modificar y borrar | `EntitiesObserver#onElementAdded / onElementModified / onElementRemoved` | 6.0 / 8.0 |
| Detectar qué selecciona cada quien | `SelectionObserver` | 6.0 |
| Impedir editar lo bloqueado por otro | `Group#locked=`, `ComponentInstance#locked=` (bloqueo nativo de SketchUp) | 6.0 |
| Dibujar el color y el nombre del dueño sin tocar el modelo | `Sketchup::Overlay` (no se puede seleccionar ni exportar, y no modifica el modelo) | 2023.0 |
| Comunicación con el servidor | `UI::HtmlDialog` (Chromium; `add_action_callback`, `execute_script`); `hide` | 2017; `hide` 2026.1 |
| Enviar la geometría de un grupo o componente | `ComponentDefinition#save_as(ruta)` → `.skp`; el otro lado lo carga con `DefinitionList#load` | 7.0 |
| Copia completa del modelo | `Model#save_copy(ruta)` | 2014 |
| Agrupar cambios en una sola operación de deshacer | `Model#start_operation(nombre, true)` | 6.0 |
| Guardar nuestro GUID | `Entity#set_attribute("cad_live", "guid", ...)` | 6.0 |
| Seguir la vista de otra persona | `View#camera` / `Camera#set(eye, target, up)` | 6.0 |

**Detalles que importan**

- `Group#guid` y `persistent_id` no sirven como ID compartido, porque cambian entre computadoras y con las copias. Usamos **un UUID propio guardado como atributo**.
- Ojo: al copiar y pegar un grupo, también se copian sus atributos, así que el GUID queda **duplicado**. El plugin tiene que detectarlo y asignar un GUID nuevo a la copia.
- No se puede modificar el modelo desde eventos de Overlay, porque lanza un error. Desde los observers es frágil. Hay que **diferir los cambios con `UI.start_timer(0)`**.
- Un grupo bloqueado (`locked`) no se puede abrir para editarlo, y tampoco se puede editar una definición si alguna de sus instancias está bloqueada. Eso nos sirve para impedir ediciones, pero hay que tenerlo en cuenta con componentes que se repiten.
- **Riesgo conocido: deshacer.** SketchUp tiene una sola pila de deshacer, y los cambios remotos se aplican como operaciones locales, así que Ctrl+Z podría deshacer el cambio de otra persona. Hay que probarlo y mitigarlo en la fase 1 (ver la propuesta de arquitectura).
- Ruby dentro de SketchUp no trae WebSocket, y sus hilos en segundo plano no son confiables. Por eso usamos el HtmlDialog, que es lo que pediste.

---

## 6. Herramientas abiertas para la nube

- **rclone** (MIT) habla con Google Drive, OneDrive, S3 y más de 40 servicios usando un solo comando.
- Su capa **crypt** cifra el contenido con XSalsa20-Poly1305 (NaCl SecretBox) y también los nombres de archivo, **antes de subirlos**.
- Para cambiar de proveedor basta con cambiar la configuración, sin tocar el código.
- Cuidado: rclone guarda la contraseña de crypt en `rclone.conf` solo "ligeramente ofuscada". Hay que cifrar ese archivo de configuración o pasar la contraseña por una variable de entorno, que vendría del `.env`.
- Fuente: [rclone crypt](https://rclone.org/crypt/)

---

## 7. Propuesta: qué tomar de cada uno

| De | Tomamos | No tomamos |
|---|---|---|
| **Revit** | Bloqueo **por elemento** con préstamo automático al seleccionar; el servidor guarda quién es dueño de qué; la regla "tu copia está desactualizada, recarga antes de editar" | Sincronizar a mano, los worksets (en la fase 1) y el archivo central compartido |
| **Figma** | Servidor autoritativo por WebSocket; modelo objeto→propiedades con último escritor por propiedad; IDs que genera el cliente; aplicación optimista con supresión de eco; reconexión con copia fresca más cambios pendientes; registro de cambios más instantáneas periódicas | Árbol con índices fraccionarios (en la fase 1 no hay jerarquía anidada que sincronizar) |
| **Speckle** | ID propio guardado como atributo; separar definición (geometría) de instancia (transformación); geometría direccionada por su hash; historial con autor y fecha | Enviar y recibir a mano y su esquema de datos general |
| **Excalidraw** | `version` por objeto y `baseVersion` en cada cambio para detectar choques sin conexión; lápidas en los borrados | Servidor que solo reenvía y cifrado de extremo a extremo con la llave en la URL |

**En una frase:** un servidor estilo Figma (autoritativo, con registro de cambios e instantáneas) más bloqueos estilo Revit (préstamo automático por objeto), con los IDs y la separación definición/instancia de Speckle y las versiones por objeto de Excalidraw para resolver lo que se hizo sin conexión.
