import { useState, useEffect, useRef, useCallback } from 'react';
import { ProductItem } from '../types';
import { PRODUCTS_DATA } from '../data/agroData';
import { isSupabaseConfigured } from '../lib/supabase';
import {
  subscribeCloudProducts,
  upsertCloudProduct,
  deleteCloudProduct,
  deleteMultipleCloudProducts,
  seedAndSyncCatalogToCloud,
} from '../utils/cloudSync';
import {
  clearAllCatalogCaches,
  clearLegacyLocalCaches,
  evictDeletedAssetsFromCache,
} from '../utils/cachePurge';

export interface CloudOpResult {
  syncedToCloud: boolean;
  cloudError?: string;
}

export function useProductsCatalog() {
  const [products, setProducts] = useState<ProductItem[]>(() =>
    isSupabaseConfigured ? [] : PRODUCTS_DATA
  );
  const [isLoaded, setIsLoaded] = useState(!isSupabaseConfigured);
  const [hasCloudLoaded, setHasCloudLoaded] = useState(false);
  const [isCloudInitialized, setIsCloudInitialized] = useState(false);
  const [isCloudSyncing, setIsCloudSyncing] = useState(false);
  const [lastCloudError, setLastCloudError] = useState<string | null>(null);

  const productsRef = useRef<ProductItem[]>(products);
  const cloudInitializedRef = useRef(false);
  const hasCloudLoadedRef = useRef(false);

  useEffect(() => {
    productsRef.current = products;
  }, [products]);

  // Real-time Supabase cloud subscription (single source of truth across all browsers & devices)
  useEffect(() => {
    if (!isSupabaseConfigured) {
      setIsLoaded(true);
      return;
    }

    let isMounted = true;
    const offlineFallbackTimer = setTimeout(() => {
      if (isMounted && !hasCloudLoadedRef.current && productsRef.current.length === 0) {
        productsRef.current = PRODUCTS_DATA;
        setProducts(PRODUCTS_DATA);
        setIsLoaded(true);
      }
    }, 5000);

    const unsubscribe = subscribeCloudProducts((cloudProducts, cloudInit) => {
      if (!isMounted) return;
      clearTimeout(offlineFallbackTimer);
      hasCloudLoadedRef.current = true;
      cloudInitializedRef.current = cloudInit;
      setHasCloudLoaded(true);
      setIsCloudInitialized(cloudInit);
      setIsLoaded(true);

      if (cloudInit) {
        const existingById = new Map<string, ProductItem>(
          productsRef.current.map((p) => [p.id, p])
        );
        const mergedCloudProducts = cloudProducts.map((cp) => {
          if (!cp.image) {
            const prev = existingById.get(cp.id);
            if (prev && prev.image && prev.updatedAt === cp.updatedAt) {
              return { ...cp, image: prev.image };
            }
          }
          return cp;
        });

        const nextImages = new Set(mergedCloudProducts.map((p) => p.image).filter(Boolean));
        const removedImages = productsRef.current
          .filter((p) => p.image && !nextImages.has(p.image))
          .map((p) => p.image);
        if (removedImages.length > 0) {
          void evictDeletedAssetsFromCache(removedImages);
          void clearLegacyLocalCaches();
        }

        productsRef.current = mergedCloudProducts;
        setProducts(mergedCloudProducts);
      } else {
        productsRef.current = PRODUCTS_DATA;
        setProducts(PRODUCTS_DATA);
      }
    });

    return () => {
      isMounted = false;
      clearTimeout(offlineFallbackTimer);
      unsubscribe();
    };
  }, []);

  const syncAllToCloud = useCallback(
    async (overrideProducts?: ProductItem[]): Promise<CloudOpResult> => {
      if (!isSupabaseConfigured) {
        return { syncedToCloud: false, cloudError: 'Supabase não configurado.' };
      }

      setIsCloudSyncing(true);
      setLastCloudError(null);
      try {
        const list = overrideProducts ?? productsRef.current;
        await seedAndSyncCatalogToCloud(list);
        cloudInitializedRef.current = true;
        setIsCloudInitialized(true);
        return { syncedToCloud: true };
      } catch (err) {
        const msg = err instanceof Error ? err.message : 'Erro ao sincronizar catálogo no Supabase.';
        setLastCloudError(msg);
        return { syncedToCloud: false, cloudError: msg };
      } finally {
        setIsCloudSyncing(false);
      }
    },
    []
  );

  // Add new product directly to Supabase
  const addProduct = useCallback(
    async (
      newProduct: Omit<ProductItem, 'id'> & { id?: string }
    ): Promise<{ product: ProductItem } & CloudOpResult> => {
      const id =
        newProduct.id || `prod-custom-${Date.now()}-${Math.random().toString(36).substring(2, 8)}`;
      const productWithId: ProductItem = {
        ...newProduct,
        id,
        isUserCreated: true,
        createdAt: Date.now(),
        updatedAt: Date.now(),
      };

      const nextList = [productWithId, ...productsRef.current.filter((p) => p.id !== id)];

      if (!isSupabaseConfigured) {
        productsRef.current = nextList;
        setProducts(nextList);
        return { product: productWithId, syncedToCloud: false, cloudError: 'Supabase não configurado.' };
      }

      setIsCloudSyncing(true);
      setLastCloudError(null);
      try {
        if (!cloudInitializedRef.current) {
          await seedAndSyncCatalogToCloud(nextList);
          cloudInitializedRef.current = true;
          setIsCloudInitialized(true);
        } else {
          await upsertCloudProduct(productWithId);
        }
        productsRef.current = nextList;
        setProducts(nextList);
        return { product: productWithId, syncedToCloud: true };
      } catch (err) {
        const msg = err instanceof Error ? err.message : 'Falha ao guardar produto no Supabase.';
        setLastCloudError(msg);
        return { product: productWithId, syncedToCloud: false, cloudError: msg };
      } finally {
        setIsCloudSyncing(false);
      }
    },
    []
  );

  // Update existing product directly in Supabase
  const updateProduct = useCallback(
    async (id: string, updatedData: Partial<ProductItem>): Promise<CloudOpResult> => {
      let updatedProduct: ProductItem | null = null;
      const nextList = productsRef.current.map((item) => {
        if (item.id === id) {
          updatedProduct = {
            ...item,
            ...updatedData,
            updatedAt: Date.now(),
            specs: {
              ...item.specs,
              ...updatedData.specs,
            },
          };
          return updatedProduct;
        }
        return item;
      });

      if (!updatedProduct) {
        return { syncedToCloud: false, cloudError: 'Produto não encontrado.' };
      }

      if (!isSupabaseConfigured) {
        productsRef.current = nextList;
        setProducts(nextList);
        return { syncedToCloud: false, cloudError: 'Supabase não configurado.' };
      }

      setIsCloudSyncing(true);
      setLastCloudError(null);
      try {
        if (!cloudInitializedRef.current) {
          await seedAndSyncCatalogToCloud(nextList);
          cloudInitializedRef.current = true;
          setIsCloudInitialized(true);
        } else {
          await upsertCloudProduct(updatedProduct);
        }
        productsRef.current = nextList;
        setProducts(nextList);
        return { syncedToCloud: true };
      } catch (err) {
        const msg = err instanceof Error ? err.message : 'Falha ao atualizar produto no Supabase.';
        setLastCloudError(msg);
        return { syncedToCloud: false, cloudError: msg };
      } finally {
        setIsCloudSyncing(false);
      }
    },
    []
  );

  // Delete a single product permanently from Supabase and cache
  const deleteProduct = useCallback(async (id: string): Promise<CloudOpResult> => {
    const nextList = productsRef.current.filter((item) => item.id !== id);
    const remainingImages = new Set(nextList.map((p) => p.image));
    const removedImages = productsRef.current
      .filter((item) => item.id === id && item.image && !remainingImages.has(item.image))
      .map((item) => item.image);

    if (!isSupabaseConfigured) {
      await evictDeletedAssetsFromCache(removedImages);
      await clearLegacyLocalCaches();
      productsRef.current = nextList;
      setProducts(nextList);
      return { syncedToCloud: false, cloudError: 'Supabase não configurado.' };
    }

    setIsCloudSyncing(true);
    setLastCloudError(null);
    try {
      if (!cloudInitializedRef.current) {
        await seedAndSyncCatalogToCloud(nextList);
        cloudInitializedRef.current = true;
        setIsCloudInitialized(true);
      } else {
        await deleteCloudProduct(id);
      }
      await evictDeletedAssetsFromCache(removedImages);
      await clearLegacyLocalCaches();
      productsRef.current = nextList;
      setProducts(nextList);
      return { syncedToCloud: true };
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'Falha ao eliminar produto no Supabase.';
      setLastCloudError(msg);
      return { syncedToCloud: false, cloudError: msg };
    } finally {
      setIsCloudSyncing(false);
    }
  }, []);

  // Delete all products permanently from Supabase and cache
  const deleteAllProducts = useCallback(async (): Promise<CloudOpResult> => {
    if (!isSupabaseConfigured) {
      await clearAllCatalogCaches();
      productsRef.current = [];
      setProducts([]);
      return { syncedToCloud: false, cloudError: 'Supabase não configurado.' };
    }

    setIsCloudSyncing(true);
    setLastCloudError(null);
    try {
      await seedAndSyncCatalogToCloud([]);
      await clearAllCatalogCaches();
      cloudInitializedRef.current = true;
      setIsCloudInitialized(true);
      productsRef.current = [];
      setProducts([]);
      return { syncedToCloud: true };
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'Falha ao esvaziar catálogo no Supabase.';
      setLastCloudError(msg);
      return { syncedToCloud: false, cloudError: msg };
    } finally {
      setIsCloudSyncing(false);
    }
  }, []);

  // Delete multiple selected products permanently from Supabase and cache
  const deleteMultipleProducts = useCallback(async (idsToDelete: string[]): Promise<CloudOpResult> => {
    const idSet = new Set(idsToDelete);
    const nextList = productsRef.current.filter((p) => !idSet.has(p.id));
    const remainingImages = new Set(nextList.map((p) => p.image));
    const removedImages = productsRef.current
      .filter((p) => idSet.has(p.id) && p.image && !remainingImages.has(p.image))
      .map((p) => p.image);

    if (!isSupabaseConfigured) {
      await evictDeletedAssetsFromCache(removedImages);
      await clearLegacyLocalCaches();
      productsRef.current = nextList;
      setProducts(nextList);
      return { syncedToCloud: false, cloudError: 'Supabase não configurado.' };
    }

    setIsCloudSyncing(true);
    setLastCloudError(null);
    try {
      if (!cloudInitializedRef.current) {
        await seedAndSyncCatalogToCloud(nextList);
        cloudInitializedRef.current = true;
        setIsCloudInitialized(true);
      } else {
        await deleteMultipleCloudProducts(idsToDelete);
      }
      await evictDeletedAssetsFromCache(removedImages);
      await clearLegacyLocalCaches();
      productsRef.current = nextList;
      setProducts(nextList);
      return { syncedToCloud: true };
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'Falha ao eliminar produtos no Supabase.';
      setLastCloudError(msg);
      return { syncedToCloud: false, cloudError: msg };
    } finally {
      setIsCloudSyncing(false);
    }
  }, []);

  const duplicateProduct = useCallback(
    async (id: string): Promise<{ product?: ProductItem } & CloudOpResult> => {
      const target = productsRef.current.find((p) => p.id === id);
      if (!target) {
        return { syncedToCloud: false, cloudError: 'Produto não encontrado.' };
      }
      const duplicated: ProductItem = {
        ...target,
        id: `prod-copy-${Date.now()}-${Math.random().toString(36).substring(2, 6)}`,
        name: `${target.name} (Cópia)`,
        badge: 'Personalizado',
        isUserCreated: true,
        createdAt: Date.now(),
        updatedAt: Date.now(),
      };

      const nextList = [duplicated, ...productsRef.current];

      if (!isSupabaseConfigured) {
        productsRef.current = nextList;
        setProducts(nextList);
        return {
          product: duplicated,
          syncedToCloud: false,
          cloudError: 'Supabase não configurado.',
        };
      }

      setIsCloudSyncing(true);
      setLastCloudError(null);
      try {
        if (!cloudInitializedRef.current) {
          await seedAndSyncCatalogToCloud(nextList);
          cloudInitializedRef.current = true;
          setIsCloudInitialized(true);
        } else {
          await upsertCloudProduct(duplicated);
        }
        productsRef.current = nextList;
        setProducts(nextList);
        return { product: duplicated, syncedToCloud: true };
      } catch (err) {
        const msg = err instanceof Error ? err.message : 'Falha ao duplicar produto no Supabase.';
        setLastCloudError(msg);
        return { syncedToCloud: false, cloudError: msg };
      } finally {
        setIsCloudSyncing(false);
      }
    },
    []
  );

  const resetToDefault = useCallback(
    async (preserveUserCreated = true): Promise<CloudOpResult> => {
      let nextList: ProductItem[];
      if (preserveUserCreated) {
        const userItems = productsRef.current.filter((p) => p.isUserCreated);
        const userIds = new Set(userItems.map((p) => p.id));
        nextList = [...userItems, ...PRODUCTS_DATA.filter((p) => !userIds.has(p.id))];
      } else {
        nextList = PRODUCTS_DATA;
      }

      const nextImages = new Set(nextList.map((p) => p.image));
      const removedImages = productsRef.current
        .filter((p) => p.image && !nextImages.has(p.image))
        .map((p) => p.image);

      if (!isSupabaseConfigured) {
        await evictDeletedAssetsFromCache(removedImages);
        await clearLegacyLocalCaches();
        productsRef.current = nextList;
        setProducts(nextList);
        return { syncedToCloud: false, cloudError: 'Supabase não configurado.' };
      }

      const res = await syncAllToCloud(nextList);
      if (res.syncedToCloud) {
        await evictDeletedAssetsFromCache(removedImages);
        await clearLegacyLocalCaches();
        productsRef.current = nextList;
        setProducts(nextList);
      }
      return res;
    },
    [syncAllToCloud]
  );

  const importCatalog = useCallback(
    async (importedProducts: ProductItem[]): Promise<CloudOpResult> => {
      if (!Array.isArray(importedProducts) || importedProducts.length === 0) {
        throw new Error('Formato de ficheiro inválido. Deve ser uma lista de produtos.');
      }
      const normalized = importedProducts.map((p) => ({
        ...p,
        isUserCreated: true,
        updatedAt: Date.now(),
      }));

      const nextImages = new Set(normalized.map((p) => p.image));
      const removedImages = productsRef.current
        .filter((p) => p.image && !nextImages.has(p.image))
        .map((p) => p.image);

      if (!isSupabaseConfigured) {
        await evictDeletedAssetsFromCache(removedImages);
        await clearLegacyLocalCaches();
        productsRef.current = normalized;
        setProducts(normalized);
        return { syncedToCloud: false, cloudError: 'Supabase não configurado.' };
      }

      const res = await syncAllToCloud(normalized);
      if (res.syncedToCloud) {
        await evictDeletedAssetsFromCache(removedImages);
        await clearLegacyLocalCaches();
        productsRef.current = normalized;
        setProducts(normalized);
      }
      return res;
    },
    [syncAllToCloud]
  );

  const exportCatalogJSON = useCallback(() => {
    const jsonString = `data:text/json;charset=utf-8,${encodeURIComponent(
      JSON.stringify(productsRef.current, null, 2)
    )}`;
    const downloadAnchor = document.createElement('a');
    downloadAnchor.setAttribute('href', jsonString);
    downloadAnchor.setAttribute(
      'download',
      `catalogo_raffa_sementes_${new Date().toISOString().slice(0, 10)}.json`
    );
    document.body.appendChild(downloadAnchor);
    downloadAnchor.click();
    downloadAnchor.remove();
  }, []);

  return {
    products,
    isLoaded,
    hasCloudLoaded,
    isCloudInitialized,
    isCloudSyncing,
    lastCloudError,
    syncAllToCloud,
    addProduct,
    updateProduct,
    deleteProduct,
    deleteAllProducts,
    deleteMultipleProducts,
    duplicateProduct,
    resetToDefault,
    importCatalog,
    exportCatalogJSON,
  };
}
