# Prueba manual: fase 0

## Preparación

1. **Servidor:** en la carpeta `server`, ejecuta `npm install` y luego `npm start`.
2. **Extensión, en cada PC:**
   - **Para desarrollo:** crea en la carpeta Plugins el archivo `cad_live_dev.rb` con esta línea:

     ```ruby
     load 'D:/RUTA/AL/REPO/sketchup/cad_live.rb'
     ```

     La carpeta Plugins está en `%APPDATA%\SketchUp\SketchUp 2026\SketchUp\Plugins`.
   - **Para uso normal:** copia `sketchup/cad_live.rb` y la carpeta `sketchup/cad_live/` dentro de Plugins.
3. Abre un `.skp` con algunos grupos y ejecuta **Extensiones → cad-live → Preparar modelo compartido**. Guarda el archivo y copia **ese mismo archivo** a las demás PCs.
4. En cada SketchUp abre **Extensiones → cad-live → Abrir panel**, escribe el servidor y el nombre, y pulsa **Conectar**.
   - Con dos ventanas en la misma PC, usa `ws://localhost:8443`.
   - Entre dos PCs, usa `wss://…` (ver [tailscale.md](../tailscale.md)).

## Criterios de éxito

Marca cada uno con ✅ o ❌ y anota lo que viste.

| # | Prueba | Esperado | Una PC (2 ventanas) | Dos PCs |
|---|---|---|---|---|
| 1 | A mueve un grupo | B lo ve en su nueva posición en menos de ½ s | | |
| 2 | A selecciona un grupo | En B el grupo queda bloqueado, con recuadro y nombre del color de A, y B no puede moverlo | | |
| 3 | A deselecciona | B ya puede seleccionarlo y moverlo | | |
| 4 | A cierra SketchUp | A los ~60 s el bloqueo desaparece en B | | |
| 5 | B pulsa Ctrl+Z justo después de ver el movimiento de A | El grupo de A **no** vuelve atrás | | |
| 6 | Llega un cambio sobre un GUID que no existe en B | B no se rompe; la Consola Ruby muestra «GUID desconocido» | | |
| 7 | A selecciona 500 grupos a la vez | B los ve todos bloqueados y A no se desconecta | | |
| 8 | En B, desbloquear a mano (clic derecho → Desbloquear) un grupo de A y moverlo | El grupo vuelve solo a donde lo tiene A | | |
| 9 | En B, la persona tiene la herramienta Mover activa cuando llega un cambio de A | No aparece ningún error y la operación de B no se pierde | | |
| 10 | A selecciona 200 grupos y los arrastra con Mover | B ve el resultado final y A no se desconecta | | |
| 11 | A cierra la tapa de la laptop (o se cae su Wi-Fi) teniendo algo seleccionado | En B el bloqueo desaparece en ~30 s + 60 s de gracia | | |
| 12 | B dibuja una línea; A mueve un grupo libre; B pulsa Ctrl+Z dos veces | La primera vez se borra la línea de B y el grupo de A no se mueve; la segunda deshace lo anterior de B | | |

## Riesgos que hay que observar

- ¿Aparecen en Editar → Deshacer operaciones «cad-live: cambio remoto» o «cad-live: bloqueo»? ¿Molestan al trabajar?
- ¿Mover un grupo con la herramienta Mover **sin** seleccionarlo antes se sincroniza? En la fase 0 se espera que sí, pero sin bloqueo.
- ¿El panel sigue conectado si se minimiza?

## Prueba automática de punta a punta

`powershell -ExecutionPolicy Bypass -File sketchup\test\e2e\run.ps1` hace lo siguiente:

1. Levanta un servidor en el puerto 8555, con 5 s de gracia.
2. Abre **dos SketchUp 2026 reales** sobre copias de la plantilla vacía.
3. Cada uno corre un guion (`e2e_a.rb` para «Ana» y `e2e_b.rb` para «Beto») que selecciona, mueve, desbloquea a mano y pulsa Ctrl+Z mediante la API.
4. Imprime los PASS y FAIL de cada uno. Tarda alrededor de 1 minuto.

Cubre los criterios 1, 2, 3, 5 y 8. El 4 (liberación tras la gracia) y el 7 (500 objetos, limitador) los cubren las pruebas del servidor (`npm test`).

## Resultados

**2026-12-14, SketchUp 2026, una PC (prueba automática, con Ctrl+Z corregido):** 24 PASS y 0 FAIL, en dos corridas seguidas. Se agregaron estas pruebas:
- Ctrl+Z deshace el último movimiento propio aunque hayan llegado cambios de otros;
- Ctrl+Z no deshace el cambio de otra persona;
- tras Ctrl+Z, los bloqueos ajenos siguen puestos;
- editar un grupo por dentro lo mantiene bloqueado.

Ahora la prueba guarda y vuelve a abrir el modelo antes de empezar, como cuando se abre un archivo, para que Deshacer parta vacío.

**Con los arreglos menores:** 19 PASS y 0 FAIL.

**2026-12-14 (después de la revisión):** 18 PASS y 0 FAIL. A lo de abajo se suma:
- el `.skp` se guarda sin los bloqueos de otras personas;
- Ctrl+Z no vuelve a bloquear un objeto libre;
- cerrar el panel quita los bloqueos ajenos.

**Deshacer (Ctrl+Z):** los cambios que llegan de otras personas y los cambios de bloqueo se unen a tu última operación, en vez de ocupar un lugar propio en la lista de deshacer. Por eso Ctrl+Z deshace tu propio último cambio aunque otros sigan trabajando. Si en ese paso entró también un cambio ajeno, cad-live lo devuelve a su lugar enseguida.

**Limitación conocida (rehacer):** al devolver los cambios ajenos, SketchUp vacía la lista de rehacer. Ctrl+Y solo funciona si nadie cambió nada mientras hacías ese paso. Antes de este arreglo tampoco funcionaba.

**Primera corrida, 2026-12-14:** 12 PASS y 0 FAIL.
- B ve el movimiento y el bloqueo de A, y el overlay tiene el nombre de Ana.
- El desbloqueo a mano seguido de un movimiento se revierte y el objeto vuelve a quedar bloqueado.
- Ctrl+Z en B no deshace el movimiento de A.
- Cuando A suelta el objeto, B puede tomarlo y moverlo, y A lo ve.

**Pendiente, prueba manual con personas:**
- criterio 1 en dos PCs por Tailscale (wss);
- criterio 4 con SketchUp cerrado de verdad;
- criterio 6;
- criterio 9 (herramienta Mover activa);
- ver el overlay a simple vista;
- y los riesgos de la lista de arriba.
