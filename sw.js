// Service worker: ทำให้ติดตั้งเป็นแอปได้ และเปิดหน้าแอปได้เร็วขึ้น
// ข้อมูลจริง (Supabase) ไม่ถูกเก็บในแคชเด็ดขาด
const VERSION = 'rental-20261211015640';
const SHELL = [
  './',
  'index.html',
  'config.js',
  'pwa.js',
  'manifest.webmanifest',
  'icons/icon-192.png',
  'icons/icon-512.png',
  'icons/apple-touch-icon.png',
  'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.45.4/dist/umd/supabase.js'
];

self.addEventListener('install', e => {
  e.waitUntil(caches.open(VERSION).then(c => Promise.all(SHELL.map(u => c.add(u).catch(() => null)))).then(() => self.skipWaiting()));
});

self.addEventListener('activate', e => {
  e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== VERSION).map(k => caches.delete(k)))).then(() => self.clients.claim()));
});

function put(req, res){
  if(res && res.ok && (res.type === 'basic' || res.type === 'cors')){ const copy = res.clone(); caches.open(VERSION).then(c => c.put(req, copy)); }
  return res;
}

// ---------- Push notification (แจ้งเตือนเมื่อปิดแอป) ----------
self.addEventListener('push', e => {
  let d = {};
  try { d = e.data ? e.data.json() : {}; } catch(x){ d = {title: 'ระบบจัดการห้องพัก', body: e.data ? e.data.text() : ''}; }
  e.waitUntil(self.clients.matchAll({type: 'window', includeUncontrolled: true}).then(list => {
    // เปิดแอปอยู่และมองเห็นหน้าจอ: แอปเด้งกล่องข้อความเองแล้ว ไม่ต้องซ้ำ
    if(list.some(c => c.visibilityState === 'visible' && c.focused)) return;
    return self.registration.showNotification(d.title || 'ระบบจัดการห้องพัก', {
      body: d.body || '',
      icon: 'icons/icon-192.png',
      badge: 'icons/icon-192.png',
      tag: d.tag || undefined,
      renotify: !!d.tag,
      silent: !!d.silent,
      requireInteraction: !!d.urgent,
      vibrate: d.silent ? undefined : (d.urgent ? [200, 100, 200, 100, 300] : [120, 60, 120]),
      data: {link: d.link || ''}
    });
  }));
});
self.addEventListener('notificationclick', e => {
  e.notification.close();
  const link = (e.notification.data && e.notification.data.link) || '';
  const url = new URL('./', self.registration.scope);
  if(link) url.searchParams.set('n', link);
  e.waitUntil(self.clients.matchAll({type: 'window', includeUncontrolled: true}).then(list => {
    const c = list.find(x => x.url.indexOf(self.registration.scope) === 0);
    if(c){ c.postMessage({type: 'open-link', link}); return c.focus(); }
    return self.clients.openWindow(url.href);
  }));
});

self.addEventListener('fetch', e => {
  const req = e.request;
  if(req.method !== 'GET') return;
  const url = new URL(req.url);
  if(/supabase\.(co|in)$/.test(url.hostname)) return;   // ข้อมูลจริง: ไปที่เซิร์ฟเวอร์เสมอ
  if(req.headers.has('range') || /\.(mp4|webm)$/i.test(url.pathname)) return;   // วิดีโอ (หน้าฟีเจอร์): ให้เบราว์เซอร์โหลดเอง ไม่เก็บแคช
  if(url.origin === location.origin){
    // ไฟล์ของแอป: เอาเวอร์ชันล่าสุดจากเน็ตก่อน (ถามเซิร์ฟเวอร์ทุกครั้ง ไม่ใช้แคชเบราว์เซอร์ 10 นาที) ถ้าออฟไลน์ใช้ที่เก็บไว้
    const fresh = req.mode === 'navigate' ? new Request(req.url, {cache: 'no-cache', credentials: 'same-origin'}) : new Request(req, {cache: 'no-cache'});
    e.respondWith(fetch(fresh).then(r => put(req, r)).catch(() =>
      caches.match(req, {ignoreSearch: true}).then(r => r || (req.mode === 'navigate' ? caches.match('index.html') : Response.error()))));
    return;
  }
  if(/(^|\.)(jsdelivr\.net|googleapis\.com|gstatic\.com)$/.test(url.hostname)){
    // ไลบรารีและฟอนต์: ใช้ที่เก็บไว้ทันที แล้วอัปเดตเบื้องหลัง
    e.respondWith(caches.match(req).then(hit => {
      const net = fetch(req).then(r => put(req, r)).catch(() => hit);
      return hit || net;
    }));
  }
});
