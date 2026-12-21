// This worker handles push only. It never caches the app, credentials or API responses.
self.addEventListener('install', event => event.waitUntil(self.skipWaiting()));
self.addEventListener('push', event => {
  let data = {};
  try { data = event.data.json(); } catch (_) {}
  const count = Number.isSafeInteger(data.count) && data.count > 0 ? data.count : 1;
  const bodies = {
    external: count === 1 ? 'A new opportunity is available.' : count + ' new opportunities are available.',
    classes: count === 1 ? 'A new opportunity was posted to your class.' : count + ' new class opportunities.',
    reminders: count === 1 ? 'Your study reminder is due.' : count + ' study reminders are due.',
    test: 'Browser notifications are working on this device.'
  };
  const topic = Object.hasOwn(bodies, data.topic) ? data.topic : 'external';
  event.waitUntil(Promise.all([
    self.registration.showNotification('CareerTwin', {
      body: bodies[topic], tag: 'careertwin-' + topic,
      icon: new URL('icons/Icon-192.png', self.location.href).href
    }),
    inform('refresh')
  ]));
});

async function inform(action) {
  const root = new URL('./',self.location.href);
  const windows = await self.clients.matchAll({type:'window',includeUncontrolled:true});
  const matches = windows.filter(c => {
    const page = new URL(c.url);
    return page.origin === root.origin && [root.pathname, root.pathname+'index.html'].includes(page.pathname);
  });
  if (action === 'refresh') {
    for (const c of matches) c.postMessage({careerTwin:action});
  } else if (matches.length) {
    await matches[0].focus();
    matches[0].postMessage({careerTwin:action});
  } else {
    await self.clients.openWindow(new URL('?alerts=1',root.href).href);
  }
}

self.addEventListener('notificationclick', event => {
  event.notification.close();
  event.waitUntil(inform('open'));
});
