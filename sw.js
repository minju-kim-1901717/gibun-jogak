// 기분 조각 서비스 워커: 인터넷이 없어도 앱이 열리게 화면 파일을 저장해 둬요.
// 화면 파일을 바꿔 배포할 때는 VERSION 숫자를 올려 주세요.
const VERSION = 'v14';
const SHELL = `gibun-shell-${VERSION}`;
const RUNTIME = 'gibun-runtime';
const SHELL_FILES = [
  './', './index.html', './config.js', './manifest.webmanifest',
  './icons/icon-192.png', './icons/icon-512.png', './icons/apple-touch-icon.png', './icons/favicon-32.png',
  './chars/great.webp', './chars/good.webp', './chars/calm.webp', './chars/excited.webp', './chars/meh.webp', './chars/tired.webp', './chars/sad.webp', './chars/angry.webp', './chars/anxious.webp', './chars/proud.webp', './chars/lonely.webp', './chars/lucky.webp',
];

self.addEventListener('install', e => {
  // 브라우저가 잠깐 들고 있는 옛 파일 말고 서버의 최신 파일로 저장
  e.waitUntil(caches.open(SHELL)
    .then(c => c.addAll(SHELL_FILES.map(u => new Request(u, {cache: 'reload'}))))
    .then(() => self.skipWaiting()));
});

self.addEventListener('activate', e => {
  e.waitUntil((async () => {
    for (const key of await caches.keys()) {
      if (key.startsWith('gibun-shell-') && key !== SHELL) await caches.delete(key);
    }
    await self.clients.claim();
  })());
});

self.addEventListener('fetch', e => {
  const req = e.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  // 로그인·기록 데이터는 항상 서버에서 직접 (저장해 두지 않음)
  if (url.hostname.endsWith('.supabase.co') || url.hostname.includes('kakao')) return;

  if (url.origin === location.origin) {
    // 화면(HTML)과 설정은 최신 버전 우선, 안 되면 저장해 둔 것
    if (req.mode === 'navigate' || url.pathname.endsWith('.html') || url.pathname.endsWith('/config.js')) {
      e.respondWith(networkFirst(req));
    } else {
      e.respondWith(cacheFirst(req));
    }
  } else if (url.hostname === 'cdn.jsdelivr.net') {
    // 글꼴·라이브러리: 저장해 둔 걸 바로 쓰고 뒤에서 새로 받아 두기
    e.respondWith(staleWhileRevalidate(req));
  }
});

async function networkFirst(req) {
  const cache = await caches.open(SHELL);
  const key = req.mode === 'navigate' ? './' : req;
  try {
    const res = await Promise.race([
      // GitHub Pages는 브라우저에 10분간 옛 파일을 두게 해서, 서버에 꼭 다시 확인하도록 no-cache
      fetch(req.url, {cache: 'no-cache', credentials: 'same-origin'}),
      new Promise((_, reject) => setTimeout(() => reject(new Error('timeout')), 4000)),
    ]);
    if (res.ok) cache.put(key, res.clone());
    return res;
  } catch {
    return (await cache.match(key, {ignoreSearch: true})) || Response.error();
  }
}

async function cacheFirst(req) {
  const hit = await caches.match(req, {ignoreSearch: true});
  if (hit) return hit;
  const res = await fetch(req);
  if (res.ok) (await caches.open(RUNTIME)).put(req, res.clone());
  return res;
}

async function staleWhileRevalidate(req) {
  const cache = await caches.open(RUNTIME);
  const hit = await cache.match(req);
  const update = fetch(req).then(res => {
    if (res.ok || res.type === 'opaque') cache.put(req, res.clone());
    return res;
  }).catch(() => hit);
  return hit || update;
}
