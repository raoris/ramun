(function () {
  const pending = new Map();
  const listeners = new Map();
  const TIMEOUT = 15000;
  let seq = 0;
  let authToken = localStorage.getItem('alsefa.token') || '';

  function uid() { return `js_${Date.now()}_${++seq}`; }
  function setToken(token) { authToken = token || ''; if (authToken) localStorage.setItem('alsefa.token', authToken); else localStorage.removeItem('alsefa.token'); }
  function getToken() { return authToken; }

  function request(api, action, payload = {}) {
    const id = uid();
    const msg = JSON.stringify({ id, api, action, payload, token: authToken });
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        pending.delete(id);
        reject({ code: 'timeout', message: `Request timed out: ${api}.${action}` });
      }, TIMEOUT);
      pending.set(id, { resolve, reject, timer, api, action });
      try {
        if (!window.AlsefaApi || !window.AlsefaApi.postMessage) {
          clearTimeout(timer); pending.delete(id);
          reject({ code: 'bridge_unavailable', message: 'Native bridge unavailable' });
          return;
        }
        window.AlsefaApi.postMessage(msg);
      } catch (e) {
        clearTimeout(timer); pending.delete(id);
        reject({ code: 'bridge_error', message: String(e) });
      }
    });
  }

  function _resolve(response) {
    const id = response && response.id;
    const entry = pending.get(id);
    if (!entry) return;
    clearTimeout(entry.timer);
    pending.delete(id);
    if (response.ok) entry.resolve(response.result);
    else entry.reject(response.error || { code: 'unknown_error', message: 'Unknown error' });
  }

  function on(name, fn) {
    if (!listeners.has(name)) listeners.set(name, new Set());
    listeners.get(name).add(fn);
    return () => listeners.get(name)?.delete(fn);
  }
  function _emit(name, data) {
    (listeners.get(name) || []).forEach(fn => { try { fn(data); } catch (e) { console.error(e); } });
    (listeners.get('*') || []).forEach(fn => { try { fn({ name, data }); } catch (e) { console.error(e); } });
  }

  const api = {
    data: (action, payload) => request('data', action, payload),
    device: (action, payload) => request('device', action, payload),
    navigation: (action, payload) => request('navigation', action, payload),
    system: (action, payload) => request('system', action, payload),
    storage: (action, payload) => request('storage', action, payload),
    event: (action, payload) => request('event', action, payload),
    request, on, _resolve, _emit, setToken, getToken
  };
  window.AlsefaBridge = api;
})();
