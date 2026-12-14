# cad-live

Edición colaborativa en tiempo real dentro de SketchUp de escritorio, al estilo Figma o Canva: varias personas trabajan en el mismo modelo, ven al instante los cambios de las demás y nadie puede editar un objeto que otra persona tiene seleccionado.

Proyecto de código abierto, con licencia MIT.

## Estado

**Fase 0: prototipo.** Funciona en una red local o por Tailscale. Si alguien mueve un grupo, se ve en los otros SketchUp, y el grupo queda bloqueado mientras su dueño lo tiene seleccionado. Todavía no hay cuentas, ni guardado en el servidor, ni nube.

- Investigación: [docs/investigacion.md](docs/investigacion.md)
- Arquitectura y fases: [docs/propuesta-arquitectura.md](docs/propuesta-arquitectura.md)

## Requisitos

- Windows con SketchUp 2026
- Node.js 22.9 o posterior, en la PC que hace de servidor
- [Tailscale](docs/tailscale.md) para trabajar fuera de la oficina y para tener una conexión cifrada

## Arrancar el servidor

```powershell
cd server
npm install
copy .env.example .env
npm start
```

## Pruebas

```powershell
cd server
npm test
```
