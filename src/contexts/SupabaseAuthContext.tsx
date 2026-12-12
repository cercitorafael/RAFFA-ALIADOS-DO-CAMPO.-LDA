import React, { createContext, useContext, useEffect, useState, useCallback } from 'react';
import type { User } from '@supabase/supabase-js';
import {
  ADMIN_EMAIL,
  isSupabaseConfigured,
  supabase,
  supabaseProjectRef,
} from '../lib/supabase';

export interface AuthActionResult {
  ok: boolean;
  isAdmin: boolean;
  error?: string;
  needsEmailConfirmation?: boolean;
}

interface SupabaseAuthContextValue {
  user: User | null;
  isAuthReady: boolean;
  isSupabaseConfigured: boolean;
  supabaseProjectRef: string;
  isCloudAdmin: boolean;
  authError: string | null;
  isSigningIn: boolean;
  clearAuthError: () => void;
  signInWithEmail: (email: string, password: string) => Promise<AuthActionResult>;
  signUpAdminWithEmail: (email: string, password: string) => Promise<AuthActionResult>;
  signInWithGoogle: () => Promise<AuthActionResult>;
  signOutCloud: () => Promise<void>;
}

const SupabaseAuthContext = createContext<SupabaseAuthContextValue>({
  user: null,
  isAuthReady: false,
  isSupabaseConfigured,
  supabaseProjectRef,
  isCloudAdmin: false,
  authError: null,
  isSigningIn: false,
  clearAuthError: () => undefined,
  signInWithEmail: async () => ({ ok: false, isAdmin: false }),
  signUpAdminWithEmail: async () => ({ ok: false, isAdmin: false }),
  signInWithGoogle: async () => ({ ok: false, isAdmin: false }),
  signOutCloud: async () => undefined,
});

async function checkIsAdminUser(supaUser: User | null): Promise<boolean> {
  if (!supaUser || !supabase) return false;
  const email = supaUser.email?.trim().toLowerCase() || '';
  if (!email) return false;

  if (email === ADMIN_EMAIL.toLowerCase()) {
    return true;
  }

  try {
    const { data, error } = await supabase
      .from('admins')
      .select('email')
      .eq('email', email)
      .maybeSingle();
    return !error && Boolean(data?.email);
  } catch {
    return false;
  }
}

export const SupabaseAuthProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const [user, setUser] = useState<User | null>(null);
  const [isAuthReady, setIsAuthReady] = useState(!isSupabaseConfigured);
  const [isCloudAdmin, setIsCloudAdmin] = useState(false);
  const [authError, setAuthError] = useState<string | null>(null);
  const [isSigningIn, setIsSigningIn] = useState(false);

  useEffect(() => {
    if (!supabase) {
      setIsAuthReady(true);
      setIsCloudAdmin(false);
      return;
    }

    let isMounted = true;

    void supabase.auth.getSession().then(async ({ data }) => {
      if (!isMounted) return;
      const currentUser = data.session?.user ?? null;
      setUser(currentUser);
      const adminOk = await checkIsAdminUser(currentUser);
      if (!isMounted) return;
      setIsCloudAdmin(adminOk);
      setIsAuthReady(true);
    });

    const { data: authListener } = supabase.auth.onAuthStateChange(async (_event, session) => {
      if (!isMounted) return;
      const nextUser = session?.user ?? null;
      setUser(nextUser);
      const adminOk = await checkIsAdminUser(nextUser);
      if (!isMounted) return;
      setIsCloudAdmin(adminOk);
      if (adminOk) {
        setAuthError(null);
      }
      setIsAuthReady(true);
    });

    return () => {
      isMounted = false;
      authListener.subscription.unsubscribe();
    };
  }, []);

  const clearAuthError = useCallback(() => {
    setAuthError(null);
  }, []);

  const signInWithEmail = useCallback(async (email: string, password: string): Promise<AuthActionResult> => {
    if (!supabase) {
      const msg = 'Configure VITE_SUPABASE_URL e VITE_SUPABASE_ANON_KEY para ligar ao Supabase.';
      setAuthError(msg);
      return { ok: false, isAdmin: false, error: msg };
    }
    setIsSigningIn(true);
    setAuthError(null);
    try {
      const { data, error } = await supabase.auth.signInWithPassword({
        email: email.trim(),
        password,
      });
      if (error) {
        let friendly = error.message;
        if (error.message.toLowerCase().includes('invalid login credentials')) {
          friendly = 'Email ou palavra-passe incorretos. Se for a primeira vez, clique em "Criar Conta Admin".';
        } else if (error.message.toLowerCase().includes('email not confirmed')) {
          friendly = 'Confirme o email enviado pelo Supabase antes de entrar.';
        }
        setAuthError(friendly);
        return { ok: false, isAdmin: false, error: friendly };
      }

      const signedUser = data.user ?? null;
      const adminOk = await checkIsAdminUser(signedUser);
      setUser(signedUser);
      setIsCloudAdmin(adminOk);
      if (!adminOk) {
        const msg = `A conta "${signedUser?.email || ''}" não tem permissão de administrador. Entre com ${ADMIN_EMAIL}.`;
        setAuthError(msg);
        return { ok: true, isAdmin: false, error: msg };
      }
      return { ok: true, isAdmin: true };
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'Erro ao iniciar sessão no Supabase.';
      setAuthError(msg);
      return { ok: false, isAdmin: false, error: msg };
    } finally {
      setIsSigningIn(false);
    }
  }, []);

  const signUpAdminWithEmail = useCallback(async (email: string, password: string): Promise<AuthActionResult> => {
    if (!supabase) {
      const msg = 'Configure VITE_SUPABASE_URL e VITE_SUPABASE_ANON_KEY para ligar ao Supabase.';
      setAuthError(msg);
      return { ok: false, isAdmin: false, error: msg };
    }
    const normalized = email.trim().toLowerCase();
    if (normalized !== ADMIN_EMAIL.toLowerCase()) {
      const msg = `Apenas o email administrativo (${ADMIN_EMAIL}) pode criar acesso de gestão.`;
      setAuthError(msg);
      return { ok: false, isAdmin: false, error: msg };
    }

    setIsSigningIn(true);
    setAuthError(null);
    try {
      const { data, error } = await supabase.auth.signUp({
        email: normalized,
        password,
        options: {
          emailRedirectTo: typeof window !== 'undefined' ? window.location.origin : undefined,
        },
      });
      if (error) {
        setAuthError(error.message);
        return { ok: false, isAdmin: false, error: error.message };
      }

      if (!data.session) {
        const msg = `Conta criada! Verifique a caixa de entrada de ${normalized} para confirmar o email e depois entre normalmente.`;
        setAuthError(msg);
        return { ok: true, isAdmin: false, needsEmailConfirmation: true, error: msg };
      }

      const signedUser = data.user ?? null;
      const adminOk = await checkIsAdminUser(signedUser);
      setUser(signedUser);
      setIsCloudAdmin(adminOk);
      return { ok: true, isAdmin: adminOk };
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'Erro ao criar conta de administrador.';
      setAuthError(msg);
      return { ok: false, isAdmin: false, error: msg };
    } finally {
      setIsSigningIn(false);
    }
  }, []);

  const signInWithGoogle = useCallback(async (): Promise<AuthActionResult> => {
    if (!supabase) {
      const msg = 'Configure VITE_SUPABASE_URL e VITE_SUPABASE_ANON_KEY para ligar ao Supabase.';
      setAuthError(msg);
      return { ok: false, isAdmin: false, error: msg };
    }
    setIsSigningIn(true);
    setAuthError(null);
    try {
      const { error } = await supabase.auth.signInWithOAuth({
        provider: 'google',
        options: {
          redirectTo: typeof window !== 'undefined' ? window.location.origin : undefined,
          queryParams: {
            prompt: 'select_account',
          },
        },
      });
      if (error) {
        setAuthError(error.message);
        return { ok: false, isAdmin: false, error: error.message };
      }
      return { ok: true, isAdmin: false };
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'Não foi possível iniciar sessão Google via Supabase.';
      setAuthError(msg);
      return { ok: false, isAdmin: false, error: msg };
    } finally {
      setIsSigningIn(false);
    }
  }, []);

  const signOutCloud = useCallback(async () => {
    if (supabase) {
      await supabase.auth.signOut();
    }
    setUser(null);
    setIsCloudAdmin(false);
    setAuthError(null);
  }, []);

  return (
    <SupabaseAuthContext.Provider
      value={{
        user,
        isAuthReady,
        isSupabaseConfigured,
        supabaseProjectRef,
        isCloudAdmin,
        authError,
        isSigningIn,
        clearAuthError,
        signInWithEmail,
        signUpAdminWithEmail,
        signInWithGoogle,
        signOutCloud,
      }}
    >
      {children}
    </SupabaseAuthContext.Provider>
  );
};

export function useSupabaseAuth() {
  return useContext(SupabaseAuthContext);
}
