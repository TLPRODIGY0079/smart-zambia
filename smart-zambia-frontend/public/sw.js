// Smart Zambia service worker; published from Vite's public directory.
const CACHE_NAME = 'smart-zambia-v2';
const OFFLINE_URLS = [
  '/', '/index.html', '/css/style.css', '/js/main.js', '/js/enhanced-features.js',
  'https://cdn.tailwindcss.com',
  'https://unpkg.com/leaflet@1.9.4/dist/leaflet.css',
  'https://unpkg.com/leaflet@1.9.4/dist/leaflet.js',
  'https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.4.0/css/all.min.css'
];

self.addEventListener('install', event => {
  event.waitUntil(
    caches.open(CACHE_NAME)
      .then(cache => cache.addAll(OFFLINE_URLS))
      .then(() => self.skipWaiting())
  );
});

self.addEventListener('activate', event => {
  event.waitUntil(
    caches.keys()
      .then(names => Promise.all(
        names.filter(name => name.startsWith('smart-zambia-') && name !== CACHE_NAME)
          .map(name => caches.delete(name))
      ))
      .then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', event => {
  const request = event.request;
  if (request.mode === 'navigate') {
    event.respondWith(
      fetch(request)
        .then(response => {
          const copy = response.clone();
          caches.open(CACHE_NAME).then(cache => cache.put(request, copy));
          return response;
        })
        .catch(() => caches.match(request).then(cached => cached || caches.match('/index.html')))
    );
    return;
  }
  event.respondWith(
    caches.match(request).then(cached => cached || fetch(request).catch(() => {
      if (request.destination === 'document') return caches.match('/index.html');
      return undefined;
    }))
  );
});

self.addEventListener('sync', event => {
  if (event.tag === 'civic-report-sync') event.waitUntil(syncCivicReports());
});

async function syncCivicReports() {
  for (const report of await getOfflineReports()) {
    try {
      await submitReportToServer(report);
      await removeOfflineReport(report.id);
    } catch (error) {
      console.error('Failed to sync report:', error);
    }
  }
}

async function getOfflineReports() {
  return JSON.parse(localStorage.getItem('offlineReports') || '[]');
}

async function removeOfflineReport(reportId) {
  const reports = await getOfflineReports();
  localStorage.setItem('offlineReports', JSON.stringify(reports.filter(r => r.id !== reportId)));
}

async function submitReportToServer(report) {
  return fetch('/api/civic/report', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(report)
  });
}
