const LEGACY_LOCAL_KEY_PREFIXES = [
  'raffa_agro_',
  'raffa_featured_',
  'raffa_brand_',
  'raffa_cart_',
  'raffa_admin_',
];

const LEGACY_INDEXED_DB_NAMES = ['raffa_agro_database'];

const CATALOG_IMAGE_CACHE_NAMES = ['catalog-external-images-cache'];

/**
 * Removes any leftover browser storage (localStorage, legacy IndexedDB, and stale Supabase SW entries)
 * so Supabase remains the sole source of truth across all sessions and tabs.
 */
export async function clearLegacyLocalCaches(): Promise<void> {
  if (typeof window === 'undefined') return;

  try {
    if ('localStorage' in window && window.localStorage) {
      const keysToRemove: string[] = [];
      for (let i = 0; i < window.localStorage.length; i += 1) {
        const key = window.localStorage.key(i);
        if (key && LEGACY_LOCAL_KEY_PREFIXES.some((prefix) => key.startsWith(prefix))) {
          keysToRemove.push(key);
        }
      }
      for (const key of keysToRemove) {
        window.localStorage.removeItem(key);
      }
    }
  } catch {
    // Ignore storage access errors in restricted/private contexts
  }

  try {
    if ('indexedDB' in window && window.indexedDB) {
      for (const dbName of LEGACY_INDEXED_DB_NAMES) {
        window.indexedDB.deleteDatabase(dbName);
      }
    }
  } catch {
    // Ignore IndexedDB deletion errors
  }

  try {
    if ('caches' in window && window.caches) {
      const cacheNames = await window.caches.keys();
      await Promise.all(
        cacheNames.map(async (cacheName) => {
          const cache = await window.caches.open(cacheName);
          const requests = await cache.keys();
          await Promise.all(
            requests
              .filter((req) => req.url.includes('supabase.co'))
              .map((req) => cache.delete(req))
          );
        })
      );
    }
  } catch {
    // Ignore CacheStorage errors
  }
}

/**
 * Evicts external image URLs of deleted/replaced items from Service Worker runtime caches
 * so eliminated products leave zero cached assets behind.
 */
export async function evictDeletedAssetsFromCache(
  urls: Array<string | undefined | null>
): Promise<void> {
  if (typeof window === 'undefined' || !('caches' in window) || !window.caches) {
    return;
  }

  const normalizedUrls = Array.from(
    new Set(
      urls
        .filter((u): u is string => typeof u === 'string' && /^https?:\/\//i.test(u.trim()))
        .map((u) => u.trim())
    )
  );

  if (normalizedUrls.length === 0) return;

  try {
    const cacheNames = await window.caches.keys();
    await Promise.all(
      cacheNames.map(async (cacheName) => {
        const cache = await window.caches.open(cacheName);
        await Promise.all(
          normalizedUrls.map(async (targetUrl) => {
            await cache.delete(targetUrl, { ignoreSearch: false, ignoreVary: true });
          })
        );
      })
    );
  } catch {
    // Ignore CacheStorage eviction errors
  }
}

/**
 * Clears all catalog image runtime caches and legacy local storage (used on clear-all or full reset).
 */
export async function clearAllCatalogCaches(): Promise<void> {
  await clearLegacyLocalCaches();

  if (typeof window === 'undefined' || !('caches' in window) || !window.caches) {
    return;
  }

  try {
    const cacheNames = await window.caches.keys();
    await Promise.all(
      cacheNames
        .filter((name) => CATALOG_IMAGE_CACHE_NAMES.includes(name) || name.includes('images'))
        .map((name) => window.caches.delete(name))
    );
  } catch {
    // Ignore CacheStorage errors
  }
}
