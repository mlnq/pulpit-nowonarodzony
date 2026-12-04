const V = "pulpit-v17";
const FILES = ["./", "./index.html", "./manifest.webmanifest", "./icon-192.png", "./icon-512.png"];
self.addEventListener("install", e => {
  e.waitUntil(caches.open(V).then(c => c.addAll(FILES.map(f => new Request(f, { cache: "reload" })))).then(() => self.skipWaiting()));
});
self.addEventListener("activate", e => {
  e.waitUntil(caches.keys().then(k => Promise.all(k.filter(x => x !== V).map(x => caches.delete(x)))).then(() => self.clients.claim()));
});
self.addEventListener("fetch", e => {
  if (e.request.method !== "GET") return;
  const u = new URL(e.request.url);
  // plansze z media/ trzyma baza pulpitu, nie pamięć podręczna
  if (u.origin !== location.origin || u.pathname.includes("/media/")) return;
  // z internetem zawsze najnowsza wersja, bez internetu kopia z pamięci
  // (otwarcie strony to żądanie „navigate”, którego Chrome nie pozwala pobrać z opcjami – stąd sam adres)
  const req = e.request.mode === "navigate" ? e.request.url : e.request;
  e.respondWith(
    fetch(req, { cache: "no-cache" }).then(r => {
      if (r.ok) { const copy = r.clone(); caches.open(V).then(c => c.put(e.request, copy)); }
      return r;
    }).catch(() => caches.match(e.request, { ignoreSearch: true }).then(hit => hit || caches.match("./index.html")))
  );
});
