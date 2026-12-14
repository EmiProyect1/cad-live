// Panel de cad-live. El WebSocket vive aquí porque Ruby en SketchUp no lo trae.
// Todo lo que llega del servidor se pasa a Ruby (sketchup.message); Ruby envía con cadLive.send.
window.cadLive = (() => {
  const $ = (id) => document.getElementById(id);
  let ws = null;
  let wanted = false; // la persona pidió conectar: reintentar si se cae
  let retry = null;
  let clientId = null;
  let me = null;

  const status = (text) => { $('status').textContent = text; };

  function renderUsers(users) {
    const ul = $('users');
    ul.replaceChildren(...users.map((u) => {
      const li = document.createElement('li');
      const sw = document.createElement('span');
      sw.className = 'swatch';
      sw.style.background = u.color;
      li.append(sw, document.createTextNode(u.id === me ? `${u.name} (tú)` : u.name));
      return li;
    }));
  }

  function open(url, name) {
    clearTimeout(retry);
    status('Conectando…');
    const sock = new WebSocket(url);
    ws = sock;
    // Una conexión vieja puede cerrarse después de abrir la nueva: solo cuenta la actual.
    sock.onopen = () => sock.send(JSON.stringify({ t: 'hello', clientId, name }));
    sock.onmessage = (e) => {
      if (ws !== sock) return;
      const m = JSON.parse(e.data);
      if (m.t === 'welcome') {
        me = m.you.id;
        status('Conectado');
        renderUsers(m.users);
      } else if (m.t === 'users') {
        renderUsers(m.users);
      }
      sketchup.message(e.data);
    };
    sock.onclose = () => {
      if (ws !== sock) return;
      ws = null;
      renderUsers([]);
      sketchup.disconnected();
      if (wanted) {
        status('Sin conexión, reintentando…');
        retry = setTimeout(() => open(url, name), 3000); // shortcut: reintento fijo; la fase 3 trae espera creciente y cola sin conexión
      } else {
        status('Desconectado');
      }
    };
  }

  function connect() {
    const url = $('url').value.trim();
    const name = $('name').value.trim();
    if (!/^wss?:\/\/\S+$/.test(url)) return status('Escribe la dirección del servidor (wss://…)');
    if (name.length < 1 || name.length > 40) return status('Escribe tu nombre (1 a 40 caracteres)');
    sketchup.save_settings(url, name);
    wanted = true;
    if (ws) ws.close();
    open(url, name);
  }

  return {
    init(s) {
      clientId = s.clientId;
      $('url').value = s.url || '';
      $('name').value = s.name || '';
      $('connect').onclick = connect;
    },
    // Ruby avisa cuántos objetos con GUID encontró: 0 suele ser un modelo sin preparar.
    synced(n) {
      status(n > 0
        ? `Conectado · ${n} objetos sincronizados`
        : 'Conectado, pero sin objetos: usa Extensiones → cad-live → Preparar modelo compartido');
    },
    send(obj) {
      if (ws && ws.readyState === WebSocket.OPEN) ws.send(JSON.stringify(obj));
    },
  };
})();

window.addEventListener('DOMContentLoaded', () => sketchup.ready());
