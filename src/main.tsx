import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { registerSW } from 'virtual:pwa-register';
import App from './App.tsx';
import { ErrorBoundary } from './components/ErrorBoundary';
import { SupabaseAuthProvider } from './contexts/SupabaseAuthContext';
import { clearLegacyLocalCaches } from './utils/cachePurge';
import './index.css';

// Purge any legacy browser storage / stale Supabase SW entries on startup
void clearLegacyLocalCaches();

// Register Service Worker in production builds; in dev mode, clean up any stale dev-sw.js registrations
if (import.meta.env.PROD) {
  registerSW({
    immediate: true,
    onRegisteredSW(_swUrl, registration) {
      if (registration) {
        setInterval(() => {
          if (typeof navigator !== 'undefined' && navigator.onLine) {
            void registration.update().catch(() => undefined);
          }
        }, 60 * 60 * 1000);
      }
    },
    onRegisterError(error) {
      console.warn('Service Worker registration warning:', error);
    },
  });
} else if (typeof navigator !== 'undefined' && 'serviceWorker' in navigator) {
  void navigator.serviceWorker
    .getRegistrations()
    .then((registrations) => {
      for (const reg of registrations) {
        const scriptUrl = reg.active?.scriptURL || reg.waiting?.scriptURL || reg.installing?.scriptURL || '';
        if (scriptUrl.includes('dev-sw.js')) {
          void reg.unregister().catch(() => undefined);
        }
      }
    })
    .catch(() => undefined);
}

// Google Maps Case A global quota defense (must be at module root before React render)
(window as unknown as { gm_authFailure?: () => void }).gm_authFailure = () => {
  window.dispatchEvent(new CustomEvent('gmp-quota-exceeded'));
};

const origConsoleError = console.error;
console.error = (...args: unknown[]) => {
  origConsoleError.apply(console, args);
  const msg = args.map((a) => String(a)).join(' ');
  if (msg.includes('OverQuotaMapError') || msg.includes('QuotaExceededError')) {
    window.dispatchEvent(new CustomEvent('gmp-quota-exceeded'));
  }
};

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <ErrorBoundary>
      <SupabaseAuthProvider>
        <App />
      </SupabaseAuthProvider>
    </ErrorBoundary>
  </StrictMode>,
);
