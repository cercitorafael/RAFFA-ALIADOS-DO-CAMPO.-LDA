import { useState, useEffect, useCallback, useRef } from 'react';
import { FeaturedInfoItem } from '../types';
import { INITIAL_FEATURED_INFO } from '../data/featuredInfoData';
import { isSupabaseConfigured } from '../lib/supabase';
import {
  subscribeCloudFeaturedInfo,
  upsertCloudFeaturedInfo,
  syncFeaturedInfoToCloud,
  deleteCloudFeaturedInfo,
} from '../utils/cloudSync';
import { clearLegacyLocalCaches, evictDeletedAssetsFromCache } from '../utils/cachePurge';

export function useFeaturedInfo() {
  const [featuredItems, setFeaturedItems] = useState<FeaturedInfoItem[]>(INITIAL_FEATURED_INFO);
  const [isLoading, setIsLoading] = useState(isSupabaseConfigured);
  const [hasCloudLoaded, setHasCloudLoaded] = useState(false);
  const [isCloudInitialized, setIsCloudInitialized] = useState(false);

  const featuredRef = useRef<FeaturedInfoItem[]>(featuredItems);
  const cloudInitializedRef = useRef(false);

  useEffect(() => {
    featuredRef.current = featuredItems;
  }, [featuredItems]);

  // Real-time Supabase subscription for Featured Info (sole source of truth)
  useEffect(() => {
    if (!isSupabaseConfigured) {
      setIsLoading(false);
      return;
    }

    let isMounted = true;
    const unsubscribe = subscribeCloudFeaturedInfo((cloudItems, cloudInit) => {
      if (!isMounted) return;
      cloudInitializedRef.current = cloudInit;
      setHasCloudLoaded(true);
      setIsCloudInitialized(cloudInit);
      setIsLoading(false);

      if (cloudInit) {
        const nextImages = new Set(cloudItems.map((i) => i.imageUrl).filter(Boolean));
        const removedImages = featuredRef.current
          .filter((i) => i.imageUrl && !nextImages.has(i.imageUrl))
          .map((i) => i.imageUrl);
        if (removedImages.length > 0) {
          void evictDeletedAssetsFromCache(removedImages);
          void clearLegacyLocalCaches();
        }
        featuredRef.current = cloudItems;
        setFeaturedItems(cloudItems);
      }
    });

    return () => {
      isMounted = false;
      unsubscribe();
    };
  }, []);

  const syncFeaturedToCloud = useCallback(async () => {
    if (!isSupabaseConfigured) return false;
    await syncFeaturedInfoToCloud(featuredRef.current);
    cloudInitializedRef.current = true;
    setIsCloudInitialized(true);
    return true;
  }, []);

  // Add new featured info directly to Supabase
  const addFeaturedItem = useCallback(
    async (newItem: Omit<FeaturedInfoItem, 'id' | 'createdAt'>) => {
      const createdItem: FeaturedInfoItem = {
        ...newItem,
        id: 'info-' + Date.now() + '-' + Math.random().toString(36).substring(2, 7),
        createdAt: Date.now(),
        updatedAt: Date.now(),
      };

      const nextList = [createdItem, ...featuredRef.current];

      if (!isSupabaseConfigured) {
        featuredRef.current = nextList;
        setFeaturedItems(nextList);
        return { item: createdItem, syncedToCloud: false, cloudError: 'Supabase não configurado.' };
      }

      try {
        if (!cloudInitializedRef.current) {
          await syncFeaturedInfoToCloud(nextList);
          cloudInitializedRef.current = true;
          setIsCloudInitialized(true);
        } else {
          await upsertCloudFeaturedInfo(createdItem);
        }
        featuredRef.current = nextList;
        setFeaturedItems(nextList);
        return { item: createdItem, syncedToCloud: true };
      } catch (err) {
        const msg = err instanceof Error ? err.message : 'Falha ao gravar destaque no Supabase.';
        return { item: createdItem, syncedToCloud: false, cloudError: msg };
      }
    },
    []
  );

  // Update existing featured info directly in Supabase
  const updateFeaturedItem = useCallback(
    async (id: string, updates: Partial<FeaturedInfoItem>) => {
      let updatedObj: FeaturedInfoItem | null = null;
      const nextList = featuredRef.current.map((item) => {
        if (item.id === id) {
          updatedObj = { ...item, ...updates, updatedAt: Date.now() };
          return updatedObj;
        }
        return item;
      });

      if (!updatedObj) {
        return { syncedToCloud: false, cloudError: 'Destaque não encontrado.' };
      }

      if (!isSupabaseConfigured) {
        featuredRef.current = nextList;
        setFeaturedItems(nextList);
        return { syncedToCloud: false, cloudError: 'Supabase não configurado.' };
      }

      try {
        if (!cloudInitializedRef.current) {
          await syncFeaturedInfoToCloud(nextList);
          cloudInitializedRef.current = true;
          setIsCloudInitialized(true);
        } else {
          await upsertCloudFeaturedInfo(updatedObj);
        }
        featuredRef.current = nextList;
        setFeaturedItems(nextList);
        return { syncedToCloud: true };
      } catch (err) {
        const msg = err instanceof Error ? err.message : 'Falha ao atualizar destaque no Supabase.';
        return { syncedToCloud: false, cloudError: msg };
      }
    },
    []
  );

  // Toggle active status directly in Supabase
  const toggleActive = useCallback(async (id: string) => {
    let targetItem: FeaturedInfoItem | null = null;
    const nextList = featuredRef.current.map((item) => {
      if (item.id === id) {
        targetItem = { ...item, isActive: !item.isActive, updatedAt: Date.now() };
        return targetItem;
      }
      return item;
    });

    if (!targetItem) {
      return { syncedToCloud: false, cloudError: 'Destaque não encontrado.' };
    }

    if (!isSupabaseConfigured) {
      featuredRef.current = nextList;
      setFeaturedItems(nextList);
      return { syncedToCloud: false, cloudError: 'Supabase não configurado.' };
    }

    try {
      if (!cloudInitializedRef.current) {
        await syncFeaturedInfoToCloud(nextList);
        cloudInitializedRef.current = true;
        setIsCloudInitialized(true);
      } else {
        await upsertCloudFeaturedInfo(targetItem);
      }
      featuredRef.current = nextList;
      setFeaturedItems(nextList);
      return { syncedToCloud: true };
    } catch (err) {
      const msg =
        err instanceof Error ? err.message : 'Falha ao atualizar visibilidade no Supabase.';
      return { syncedToCloud: false, cloudError: msg };
    }
  }, []);

  // Delete featured info permanently from Supabase and cache
  const deleteFeaturedItem = useCallback(async (id: string) => {
    const nextList = featuredRef.current.filter((item) => item.id !== id);
    const remainingImages = new Set(nextList.map((i) => i.imageUrl).filter(Boolean));
    const removedImages = featuredRef.current
      .filter((item) => item.id === id && item.imageUrl && !remainingImages.has(item.imageUrl))
      .map((item) => item.imageUrl);

    if (!isSupabaseConfigured) {
      await evictDeletedAssetsFromCache(removedImages);
      await clearLegacyLocalCaches();
      featuredRef.current = nextList;
      setFeaturedItems(nextList);
      return { syncedToCloud: false, cloudError: 'Supabase não configurado.' };
    }

    try {
      if (!cloudInitializedRef.current) {
        await syncFeaturedInfoToCloud(nextList);
        cloudInitializedRef.current = true;
        setIsCloudInitialized(true);
      } else {
        await deleteCloudFeaturedInfo(id);
      }
      await evictDeletedAssetsFromCache(removedImages);
      await clearLegacyLocalCaches();
      featuredRef.current = nextList;
      setFeaturedItems(nextList);
      return { syncedToCloud: true };
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'Falha ao eliminar destaque no Supabase.';
      return { syncedToCloud: false, cloudError: msg };
    }
  }, []);

  // Reset to default in Supabase
  const resetToDefault = useCallback(async () => {
    if (!isSupabaseConfigured) {
      featuredRef.current = INITIAL_FEATURED_INFO;
      setFeaturedItems(INITIAL_FEATURED_INFO);
      return;
    }

    await syncFeaturedInfoToCloud(INITIAL_FEATURED_INFO);
    cloudInitializedRef.current = true;
    setIsCloudInitialized(true);
    featuredRef.current = INITIAL_FEATURED_INFO;
    setFeaturedItems(INITIAL_FEATURED_INFO);
  }, []);

  const activeFeaturedItems = featuredItems.filter((item) => item.isActive);

  return {
    featuredItems,
    activeFeaturedItems,
    isLoading,
    hasCloudLoaded,
    isCloudInitialized,
    syncFeaturedToCloud,
    addFeaturedItem,
    updateFeaturedItem,
    toggleActive,
    deleteFeaturedItem,
    resetToDefault,
  };
}
