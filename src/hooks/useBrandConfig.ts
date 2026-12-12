import { useState, useEffect, useRef, useCallback } from 'react';
import { optimizeImage } from '../utils/imageOptimizer';
import { isSupabaseConfigured } from '../lib/supabase';
import { subscribeCloudBrandLogo, saveCloudBrandLogo } from '../utils/cloudSync';

export interface BrandConfig {
  logoImage: string | null;
  companyName: string;
  slogan: string;
  subSlogan: string;
}

const DEFAULT_BRAND_CONFIG: BrandConfig = {
  logoImage: null,
  companyName: 'RAFFA Aliados do Campo',
  slogan: 'Foco no Agro • Ganho no Campo',
  subSlogan: 'A Sua Parceria para o Sucesso no Campo',
};

export function useBrandConfig() {
  const [config, setConfig] = useState<BrandConfig>(DEFAULT_BRAND_CONFIG);
  const logoRef = useRef<string | null>(config.logoImage);

  useEffect(() => {
    logoRef.current = config.logoImage;
  }, [config.logoImage]);

  // Subscribe to Supabase cloud brand logo (sole source of truth)
  useEffect(() => {
    let isMounted = true;
    const unsubscribe = subscribeCloudBrandLogo((cloudLogo) => {
      if (!isMounted) return;
      if (cloudLogo !== logoRef.current) {
        logoRef.current = cloudLogo;
        setConfig((prev) => ({ ...prev, logoImage: cloudLogo }));
      }
    });

    return () => {
      isMounted = false;
      unsubscribe();
    };
  }, []);

  // Listen to cross-component brand updates in memory
  useEffect(() => {
    const handleBrandEvent = (e: Event) => {
      const customEvent = e as CustomEvent<{ logo?: string | null }>;
      if (customEvent.detail && 'logo' in customEvent.detail) {
        const nextLogo = customEvent.detail.logo || null;
        logoRef.current = nextLogo;
        setConfig((prev) => ({ ...prev, logoImage: nextLogo }));
      }
    };

    window.addEventListener('raffa_brand_updated', handleBrandEvent);
    return () => {
      window.removeEventListener('raffa_brand_updated', handleBrandEvent);
    };
  }, []);

  const syncLogoToCloud = useCallback(async () => {
    if (!isSupabaseConfigured || !logoRef.current) return false;
    await saveCloudBrandLogo(logoRef.current);
    return true;
  }, []);

  const updateLogo = async (fileOrUrl: File | string): Promise<string> => {
    const finalUrl =
      typeof fileOrUrl === 'string'
        ? fileOrUrl
        : await optimizeImage(fileOrUrl, 1200, 1200, 0.92);

    if (isSupabaseConfigured) {
      await saveCloudBrandLogo(finalUrl);
    }

    logoRef.current = finalUrl;
    setConfig((prev) => ({ ...prev, logoImage: finalUrl }));
    window.dispatchEvent(new CustomEvent('raffa_brand_updated', { detail: { logo: finalUrl } }));
    return finalUrl;
  };

  const removeCustomLogo = async (): Promise<void> => {
    if (isSupabaseConfigured) {
      await saveCloudBrandLogo(null);
    }

    logoRef.current = null;
    setConfig((prev) => ({ ...prev, logoImage: null }));
    window.dispatchEvent(new CustomEvent('raffa_brand_updated', { detail: { logo: null } }));
  };

  return {
    logoImage: config.logoImage,
    companyName: config.companyName,
    slogan: config.slogan,
    subSlogan: config.subSlogan,
    updateLogo,
    removeCustomLogo,
    syncLogoToCloud,
  };
}
