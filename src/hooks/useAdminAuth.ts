import { useState, useCallback } from 'react';
import { setActiveSessionPin } from '../lib/supabase';
import { changeCloudAdminPin, verifyCloudAdminPin } from '../utils/cloudSync';

export const ADMIN_SECURITY_PIN = '4029';

export function useAdminAuth() {
  const [isAuthModalOpen, setIsAuthModalOpen] = useState(false);
  const [authActionTitle, setAuthActionTitle] = useState('Gerir Catálogo');
  const [pendingCallback, setPendingCallback] = useState<(() => void) | null>(null);
  const [currentPin, setCurrentPin] = useState<string>(ADMIN_SECURITY_PIN);

  // Strict PIN Requirement: Always ask for PIN upon every entry/action
  const [isAuthenticated, setIsAuthenticated] = useState<boolean>(false);

  const checkOrPromptAuth = useCallback(
    (actionTitle: string, onAuthorized: () => void) => {
      if (isAuthenticated) {
        onAuthorized();
        return;
      }

      setAuthActionTitle(actionTitle);
      setPendingCallback(() => onAuthorized);
      setIsAuthModalOpen(true);
    },
    [isAuthenticated]
  );

  const handleAuthSuccess = useCallback(
    (verifiedPin?: string) => {
      if (verifiedPin) {
        setActiveSessionPin(verifiedPin);
        setCurrentPin(verifiedPin);
      }
      setIsAuthenticated(true);
      if (pendingCallback) {
        pendingCallback();
        setPendingCallback(null);
      }
    },
    [pendingCallback]
  );

  const handleCloseAuth = useCallback(() => {
    setIsAuthModalOpen(false);
    setPendingCallback(null);
  }, []);

  const lockAdminSession = useCallback(() => {
    setIsAuthenticated(false);
    setActiveSessionPin(null);
  }, []);

  const verifyPin = useCallback(
    async (candidate: string): Promise<boolean> => {
      const cloudResult = await verifyCloudAdminPin(candidate);
      if (cloudResult === true) {
        setActiveSessionPin(candidate);
        setCurrentPin(candidate);
        return true;
      }
      if (cloudResult === false) {
        return false;
      }

      if (candidate === currentPin) {
        setActiveSessionPin(candidate);
        return true;
      }
      return false;
    },
    [currentPin]
  );

  const changeAdminPin = useCallback(
    async (oldPin: string, newPin: string): Promise<{ ok: boolean; error?: string }> => {
      if (!/^\d{4}$/.test(newPin)) {
        return { ok: false, error: 'O novo PIN deve ter exatamente 4 dígitos numéricos.' };
      }

      const cloudVerified = await verifyCloudAdminPin(oldPin);
      const oldMatches = cloudVerified === true || (cloudVerified === null && oldPin === currentPin);

      if (!oldMatches) {
        return { ok: false, error: 'O PIN atual está incorreto.' };
      }

      try {
        await changeCloudAdminPin(oldPin, newPin);
      } catch (err) {
        return {
          ok: false,
          error: err instanceof Error ? err.message : 'Não foi possível atualizar o PIN no Supabase.',
        };
      }

      setActiveSessionPin(newPin);
      setCurrentPin(newPin);
      return { ok: true };
    },
    [currentPin]
  );

  return {
    isAuthenticated,
    isAuthModalOpen,
    authActionTitle,
    currentPin,
    checkOrPromptAuth,
    handleAuthSuccess,
    handleCloseAuth,
    lockAdminSession,
    verifyPin,
    changeAdminPin,
  };
}
