(() => {
  'use strict';
  const supported = window.isSecureContext && 'serviceWorker' in navigator &&
      'PushManager' in window && 'Notification' in window;
  const scope = new URL('_alerts/',document.baseURI).href;
  let listener;
  let open = new URL(location.href).searchParams.get('alerts') === '1';
  if (supported) {
    navigator.serviceWorker.addEventListener('message', event => {
      if (!event.source || event.source.scriptURL !== new URL('careertwin-push.js',document.baseURI).href) return;
      const action = event.data?.careerTwin;
      if (listener) listener(action);
      else if (action === 'open') open = true;
    });
  }
  const current = async () => {
    if (!supported) return null;
    const reg = await navigator.serviceWorker.getRegistration(scope);
    return reg?.scope === scope ? reg : null;
  };
  async function activate(reg) {
    if (reg.active?.state === 'activated') return;
    const worker = reg.installing || reg.waiting || reg.active;
    if (!worker) throw new Error('Unavailable');
    await new Promise((resolve,reject) => {
      const timeout = setTimeout(reject,12000);
      function check() {
        if (worker.state === 'activated' || worker.state === 'redundant') {
          clearTimeout(timeout);
          worker.removeEventListener('statechange',check);
          if (worker.state === 'activated') resolve();
          else reject(new Error('Unavailable'));
        }
      }
      worker.addEventListener('statechange', check);
      check();
    });
  }
  window.careerAlerts = {
    listen(fn) {
      listener = fn;
      if (open && fn) { open = false; queueMicrotask(() => fn('open')); }
    },
    async call(action, key) {
      try {
        if (!supported) return JSON.stringify({permission:'unsupported'});
        if (action === 'subscribe' && Notification.permission !== 'granted') {
          const permission = await Notification.requestPermission();
          if (permission !== 'granted') return JSON.stringify({permission});
        }
        let reg = await current();
        if (action === 'subscribe') {
          reg = await navigator.serviceWorker.register('careertwin-push.js',{scope,updateViaCache:'none'});
          await activate(reg);
        }
        let device = reg && await reg.pushManager.getSubscription();
        if (action === 'unsubscribe') {
          if (device) await device.unsubscribe();
          if (reg) for(const n of await reg.getNotifications()) n.close();
          device = null;
        }
        if (action === 'subscribe') {
          const bytes = Uint8Array.from(atob(key.replace(/-/g,'+').replace(/_/g,'/')), c=>c.charCodeAt(0));
          const oldKey = device?.options?.applicationServerKey;
          if (oldKey && (new Uint8Array(oldKey)).some((b,i)=>b!==bytes[i])) {
            await device.unsubscribe();
            device = null;
          }
          device = device || await reg.pushManager.subscribe({userVisibleOnly:true,applicationServerKey:bytes});
        }
        return JSON.stringify({permission:Notification.permission, device:device?.toJSON()});
      } catch (_) {
        return JSON.stringify({permission:'error'});
      }
    }
  };
})();
