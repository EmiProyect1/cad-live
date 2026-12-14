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

## Riesgos que hay que observar

- ¿Aparecen en Editar → Deshacer operaciones «cad-live: cambio remoto» o «cad-live: bloqueo»? ¿Molestan al trabajar?
- ¿Mover un grupo con la herramienta Mover **sin** seleccionarlo antes se sincroniza? En la fase 0 se espera que sí, pero sin bloqueo.
- ¿El panel sigue conectado si se minimiza?

## Resultados

_(Fecha, versión de SketchUp, quién probó y notas.)_
