import { createClient, type SupabaseClient } from '@supabase/supabase-js';

export const ADMIN_EMAIL = 'raffaaliadosdocampo@gmail.com';

const supabaseUrl = (import.meta.env.VITE_SUPABASE_URL || '').trim();
const supabaseAnonKey = (
  import.meta.env.VITE_SUPABASE_ANON_KEY ||
  import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY ||
  ''
).trim();

function isValidSupabaseUrl(url: string): boolean {
  if (!url || url.includes('YOUR_PROJECT_ID')) return false;
  try {
    const parsed = new URL(url);
    return parsed.protocol === 'https:' || parsed.protocol === 'http:';
  } catch {
    return false;
  }
}

export const isSupabaseConfigured: boolean =
  isValidSupabaseUrl(supabaseUrl) &&
  Boolean(supabaseAnonKey) &&
  !supabaseAnonKey.includes('YOUR_SUPABASE_ANON_KEY') &&
  !supabaseAnonKey.includes('YOUR_SUPABASE_PUBLISHABLE_KEY');

export const supabaseProjectRef: string = (() => {
  if (!isValidSupabaseUrl(supabaseUrl)) return '';
  try {
    const host = new URL(supabaseUrl).hostname;
    return host.split('.')[0] || '';
  } catch {
    return '';
  }
})();

const noStoreFetch: typeof fetch = (input, init) => {
  return fetch(input, {
    ...init,
    cache: 'no-store',
  });
};

export const supabase: SupabaseClient | null = isSupabaseConfigured
  ? createClient(supabaseUrl, supabaseAnonKey, {
      auth: {
        persistSession: true,
        autoRefreshToken: true,
        detectSessionInUrl: true,
      },
      global: {
        fetch: noStoreFetch,
      },
    })
  : null;

export async function getActiveSupabaseUser() {
  if (!supabase) return null;
  const { data } = await supabase.auth.getSession();
  return data.session?.user ?? null;
}

let activeSessionPin: string | null = null;

export function setActiveSessionPin(pin: string | null): void {
  activeSessionPin = pin && /^\d{4}$/.test(pin) ? pin : null;
}

export function getActiveSessionPin(): string | null {
  return activeSessionPin;
}

