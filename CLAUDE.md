# CLAUDE.md: guía para trabajar en cad-live

## Qué es

Edición colaborativa en tiempo real para SketchUp 2026 (Windows). Más adelante se extenderá a AutoCAD y Revit. La arquitectura está en `docs/propuesta-arquitectura.md` y los planes por fase en `docs/superpowers/plans/`.

## Estructura

- `server/`: Node.js (ESM). Usa solo la dependencia `ws`.
  - `src/validate.js`: valida cada mensaje que llega.
  - `src/locks.js`: bloqueos por objeto.
  - `src/server.js`: WebSocket, reenvío de cambios y periodo de gracia.
  - `src/main.js`: lee `.env` y arranca el servidor.
- `sketchup/`: extensión Ruby. `cad_live.rb` la registra y `cad_live/` contiene el código; `cad_live/ui/` tiene el panel HTML/JS, que es quien abre el WebSocket.
- `docs/`: documentación, en español.

## Comandos

- Pruebas del servidor: `cd server && npm test`
- Panel (JS): `node --test sketchup/test/`
- Lógica del plugin: `ruby sketchup/test/logic_check.rb` (Ruby 3.2, la versión de SketchUp). También se puede cargar en la Consola Ruby de SketchUp con `load`. Debe imprimir `OK`.
- Punta a punta (abre dos SketchUp 2026 reales, ~1 min): `powershell -ExecutionPolicy Bypass -File sketchup\test\e2e\run.ps1` debe terminar en `0 FAIL/ERROR`.

## Reglas

- La documentación, los mensajes al usuario y los comentarios van en español. Los identificadores de código, en inglés.
- **Legal:** solo la API pública de SketchUp. No hacer ingeniería inversa ni usar código cerrado de Autodesk o Trimble.
- **Secretos:** solo en `server/.env`, que está en `.gitignore`. Nunca en el código.
- El servidor valida todo mensaje entrante. `maxPayload` es de 64 KiB y cada lote admite como máximo 1000 elementos.
- En el plugin, el modelo nunca se modifica directamente dentro de un observer: los cambios se difieren con `UI.start_timer(0)`.
- Cada objeto sincronizado lleva su GUID en el atributo `cad_live/guid`.
