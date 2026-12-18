import { getActiveSessionPin, isSupabaseConfigured, supabase } from '../lib/supabase';
import {
  ContactMessageRecord,
  FeaturedInfoItem,
  ProductItem,
  QuoteFormData,
  QuoteRecord,
} from '../types';

let realtimeChannelSeq = 0;

function requireAdminPin(): string {
  const pin = getActiveSessionPin();
  if (!pin) {
    throw new Error('Desbloqueie com o PIN administrativo para sincronizar com o Supabase.');
  }
  return pin;
}

function formatRpcError(context: string, error: { message?: string; code?: string } | null): Error {
  const msg = error?.message || 'Erro desconhecido';
  if (
    msg.includes('Could not find the function') ||
    msg.includes('does not exist') ||
    error?.code === 'PGRST202'
  ) {
    return new Error(
      'Execute o script SQL atualizado no SQL Editor do Supabase para ativar a gravação automática.'
    );
  }
  return new Error(`${context}: ${msg}`);
}

export async function verifyCloudAdminPin(pin: string): Promise<boolean | null> {
  if (!isSupabaseConfigured || !supabase) return null;
  try {
    const { data, error } = await supabase.rpc('raffa_verify_admin_pin', { p_pin: pin });
    if (error) {
      return null;
    }
    return Boolean(data);
  } catch {
    return null;
  }
}

export async function changeCloudAdminPin(oldPin: string, newPin: string): Promise<void> {
  if (!isSupabaseConfigured || !supabase) return;
  const { error } = await supabase.rpc('raffa_change_admin_pin', {
    p_old_pin: oldPin,
    p_new_pin: newPin,
  });
  if (error) {
    if (
      error.message?.includes('Could not find the function') ||
      error.code === 'PGRST202'
    ) {
      return;
    }
    throw formatRpcError('Erro ao atualizar PIN no Supabase', error);
  }
}

export function sanitizeDocId(rawId: string): string {
  const cleaned = rawId.replace(/[^a-zA-Z0-9_-]/g, '-').slice(0, 128);
  return cleaned || `item-${Date.now()}`;
}

/**
 * Ensures any data:image payload stays compact and fast across Supabase & IndexedDB.
 */
export async function ensureCloudSafeImage(imageSrc: string): Promise<string> {
  if (!imageSrc || !imageSrc.startsWith('data:image/') || imageSrc.length <= 680000) {
    return imageSrc;
  }
  if (imageSrc.startsWith('data:image/svg+xml')) {
    return imageSrc.slice(0, 740000);
  }

  return new Promise((resolve) => {
    const img = new Image();
    img.onload = () => {
      const maxDim = 820;
      const ratio = Math.min(1, maxDim / (img.naturalWidth || 800), maxDim / (img.naturalHeight || 800));
      const width = Math.max(1, Math.round((img.naturalWidth || 800) * ratio));
      const height = Math.max(1, Math.round((img.naturalHeight || 800) * ratio));

      const canvas = document.createElement('canvas');
      canvas.width = width;
      canvas.height = height;
      const ctx = canvas.getContext('2d');
      if (!ctx) {
        resolve(imageSrc);
        return;
      }
      ctx.fillStyle = '#ffffff';
      ctx.fillRect(0, 0, width, height);
      ctx.drawImage(img, 0, 0, width, height);

      let compressed = canvas.toDataURL('image/webp', 0.78);
      if (!compressed.startsWith('data:image/webp') || compressed.length > 680000) {
        compressed = canvas.toDataURL('image/jpeg', 0.74);
      }
      if (compressed.length > 680000) {
        compressed = canvas.toDataURL('image/jpeg', 0.55);
      }
      resolve(compressed);
    };
    img.onerror = () => resolve(imageSrc);
    img.src = imageSrc;
  });
}

function toTimestampMs(val: unknown): number {
  if (typeof val === 'number') return val;
  if (typeof val === 'string') {
    const parsed = Date.parse(val);
    if (!Number.isNaN(parsed)) return parsed;
  }
  return Date.now();
}

function buildProductRow(product: ProductItem, safeImage: string): Record<string, unknown> {
  const validCategories = [
    'horticolas',
    'milho',
    'feijao',
    'arroz',
    'gergelim',
    'insumos',
    'agroquimicos',
    'equipamentos',
  ];
  const category = validCategories.includes(product.category) ? product.category : 'horticolas';

  let cleanSpecs: Record<string, string> | null = null;
  if (product.specs && typeof product.specs === 'object') {
    const specsObj: Record<string, string> = {};
    if (product.specs.cycleDays) specsObj.cycleDays = String(product.specs.cycleDays).slice(0, 120);
    if (product.specs.seedRatePerHa) specsObj.seedRatePerHa = String(product.specs.seedRatePerHa).slice(0, 200);
    if (product.specs.recommendedSpacing) specsObj.recommendedSpacing = String(product.specs.recommendedSpacing).slice(0, 200);
    if (product.specs.potentialYield) specsObj.potentialYield = String(product.specs.potentialYield).slice(0, 200);
    if (product.specs.packaging) specsObj.packaging = String(product.specs.packaging).slice(0, 200);
    if (Object.keys(specsObj).length > 0) {
      cleanSpecs = specsObj;
    }
  }

  return {
    id: sanitizeDocId(product.id),
    name: String(product.name || 'Produto').slice(0, 200),
    category,
    category_label: String(product.categoryLabel || 'Sementes').slice(0, 100),
    tagline: String(product.tagline || '').slice(0, 300),
    description: String(product.description || '').slice(0, 3000),
    image: String(
      safeImage || 'https://images.unsplash.com/photo-1597362925123-77861d3fbac7?auto=format&fit=crop&w=800&q=80'
    ).slice(0, 750000),
    popular: Boolean(product.popular),
    is_user_created: Boolean(product.isUserCreated),
    sub_category: product.subCategory ? String(product.subCategory).slice(0, 80) : null,
    badge: product.badge ? String(product.badge).slice(0, 80) : null,
    price_mzn:
      typeof product.priceMzn === 'number' && !Number.isNaN(product.priceMzn) && product.priceMzn > 0
        ? product.priceMzn
        : null,
    price_unit: product.priceUnit ? String(product.priceUnit).slice(0, 60) : null,
    stock_status:
      product.stockStatus && ['available', 'low', 'out_of_stock'].includes(product.stockStatus)
        ? product.stockStatus
        : 'available',
    varieties: Array.isArray(product.varieties)
      ? product.varieties
          .filter((v): v is string => typeof v === 'string' && v.trim().length > 0)
          .slice(0, 30)
          .map((v) => v.slice(0, 120))
      : null,
    specs: cleanSpecs,
    updated_at: new Date().toISOString(),
  };
}

function mapRowToProduct(raw: Record<string, unknown>): ProductItem {
  return {
    id: String(raw.id || ''),
    name: String(raw.name || ''),
    category: (raw.category as ProductItem['category']) || 'horticolas',
    categoryLabel: String(raw.category_label || 'Sementes'),
    tagline: String(raw.tagline || ''),
    description: String(raw.description || ''),
    image: String(raw.image || ''),
    popular: Boolean(raw.popular),
    isUserCreated: Boolean(raw.is_user_created),
    subCategory: typeof raw.sub_category === 'string' && raw.sub_category ? raw.sub_category : undefined,
    badge: typeof raw.badge === 'string' && raw.badge ? raw.badge : undefined,
    priceMzn: raw.price_mzn !== null && raw.price_mzn !== undefined ? Number(raw.price_mzn) : undefined,
    priceUnit: typeof raw.price_unit === 'string' && raw.price_unit ? raw.price_unit : undefined,
    stockStatus:
      raw.stock_status === 'low' || raw.stock_status === 'out_of_stock' ? raw.stock_status : 'available',
    varieties: Array.isArray(raw.varieties) ? (raw.varieties as string[]) : undefined,
    specs:
      raw.specs && typeof raw.specs === 'object' ? (raw.specs as ProductItem['specs']) : undefined,
    createdAt: toTimestampMs(raw.created_at),
    updatedAt: toTimestampMs(raw.updated_at),
  };
}

function buildFeaturedRow(item: FeaturedInfoItem, safeImageUrl?: string): Record<string, unknown> {
  const validCategories = ['sementes', 'campanha', 'alerta', 'comunicado', 'preco', 'geral'];
  const validStyles = ['emerald', 'amber', 'red', 'blue'];
  const validActions = ['whatsapp', 'quote', 'none'];

  return {
    id: sanitizeDocId(item.id),
    title: String(item.title || 'Comunicado').slice(0, 200),
    category: validCategories.includes(item.category) ? item.category : 'campanha',
    category_label: String(item.categoryLabel || 'Campanha').slice(0, 100),
    summary: String(item.summary || '').slice(0, 1000),
    highlight_style: validStyles.includes(item.highlightStyle) ? item.highlightStyle : 'amber',
    action_type: validActions.includes(item.actionType) ? item.actionType : 'whatsapp',
    is_active: Boolean(item.isActive),
    badge_text: item.badgeText ? String(item.badgeText).slice(0, 80) : null,
    details: item.details ? String(item.details).slice(0, 3000) : null,
    action_text: item.actionText ? String(item.actionText).slice(0, 100) : null,
    action_url_or_message: item.actionUrlOrMessage ? String(item.actionUrlOrMessage).slice(0, 500) : null,
    image_url: safeImageUrl ? String(safeImageUrl).slice(0, 750000) : null,
    date_text: item.dateText ? String(item.dateText).slice(0, 100) : null,
    priority_order:
      typeof item.priorityOrder === 'number' && !Number.isNaN(item.priorityOrder)
        ? item.priorityOrder
        : null,
    updated_at: new Date().toISOString(),
  };
}

function mapRowToFeatured(raw: Record<string, unknown>): FeaturedInfoItem {
  return {
    id: String(raw.id || ''),
    title: String(raw.title || ''),
    category: (raw.category as FeaturedInfoItem['category']) || 'campanha',
    categoryLabel: String(raw.category_label || 'Campanha'),
    summary: String(raw.summary || ''),
    highlightStyle: (raw.highlight_style as FeaturedInfoItem['highlightStyle']) || 'amber',
    actionType: (raw.action_type as FeaturedInfoItem['actionType']) || 'whatsapp',
    isActive: Boolean(raw.is_active),
    badgeText: typeof raw.badge_text === 'string' && raw.badge_text ? raw.badge_text : undefined,
    details: typeof raw.details === 'string' && raw.details ? raw.details : undefined,
    actionText: typeof raw.action_text === 'string' && raw.action_text ? raw.action_text : undefined,
    actionUrlOrMessage:
      typeof raw.action_url_or_message === 'string' && raw.action_url_or_message
        ? raw.action_url_or_message
        : undefined,
    imageUrl: typeof raw.image_url === 'string' && raw.image_url ? raw.image_url : undefined,
    dateText: typeof raw.date_text === 'string' && raw.date_text ? raw.date_text : undefined,
    priorityOrder:
      raw.priority_order !== null && raw.priority_order !== undefined
        ? Number(raw.priority_order)
        : undefined,
    createdAt: toTimestampMs(raw.created_at),
    updatedAt: toTimestampMs(raw.updated_at),
  };
}

// ============================================================================
// CLOUD PRODUCTS SYNC (SUPABASE)
// ============================================================================

const PRODUCT_META_COLUMNS =
  'id, name, category, category_label, tagline, description, popular, is_user_created, sub_category, badge, price_mzn, price_unit, stock_status, varieties, specs, created_at, updated_at';

export function subscribeCloudProducts(
  onData: (products: ProductItem[], cloudInitialized: boolean) => void
): () => void {
  if (!isSupabaseConfigured || !supabase) {
    return () => undefined;
  }

  let active = true;
  let inFlight = false;
  let rerunRequested = false;
  let retryCount = 0;
  let retryTimer: ReturnType<typeof setTimeout> | null = null;
  const imageCache = new Map<string, { updatedAt: string; image: string }>();

  const scheduleRetry = () => {
    if (!active || retryTimer) return;
    const delayMs = Math.min(12000, 1500 * Math.pow(2, retryCount));
    retryCount = Math.min(retryCount + 1, 4);
    retryTimer = setTimeout(() => {
      retryTimer = null;
      if (active) {
        void fetchLatest();
      }
    }, delayMs);
  };

  const buildMergedProducts = (rows: Record<string, unknown>[]): ProductItem[] => {
    return rows.map((row) => {
      const id = String(row.id || '');
      const updatedKey = String(row.updated_at || '');
      const cached = imageCache.get(id);
      const imageValue = cached && cached.updatedAt === updatedKey ? cached.image : '';
      return mapRowToProduct({ ...row, image: imageValue });
    });
  };

  const fetchLatest = async () => {
    if (!supabase || !active) return;
    if (inFlight) {
      rerunRequested = true;
      return;
    }

    inFlight = true;
    try {
      const [{ data: metaRow, error: metaErr }, { data: prodRows, error: prodErr }] =
        await Promise.all([
          supabase.from('catalog_meta').select('initialized').eq('key', 'catalog').maybeSingle(),
          supabase
            .from('products')
            .select(PRODUCT_META_COLUMNS)
            .order('updated_at', { ascending: false }),
        ]);

      if (!active) return;
      if (metaErr || prodErr) {
        console.warn('Aviso ao ler catálogo Supabase:', metaErr?.message || prodErr?.message);
        scheduleRetry();
        return;
      }

      retryCount = 0;
      if (retryTimer) {
        clearTimeout(retryTimer);
        retryTimer = null;
      }

      const rows = (prodRows || []) as unknown as Record<string, unknown>[];
      const initialized = Boolean(metaRow?.initialized) || rows.length > 0;

      const activeIds = new Set(rows.map((r) => String(r.id || '')));
      for (const cachedId of Array.from(imageCache.keys())) {
        if (!activeIds.has(cachedId)) {
          imageCache.delete(cachedId);
        }
      }

      const idsNeedingImage = rows
        .filter((r) => {
          const id = String(r.id || '');
          const updatedKey = String(r.updated_at || '');
          const cached = imageCache.get(id);
          return !cached || cached.updatedAt !== updatedKey;
        })
        .map((r) => String(r.id || ''))
        .filter(Boolean);

      // Phase 1: Deliver all products immediately (~10 KB metadata) so UI populates right away
      onData(buildMergedProducts(rows), initialized);

      // Phase 2: Stream missing/updated images in small batches without blocking catalog visibility
      if (idsNeedingImage.length > 0 && active) {
        const IMAGE_BATCH_SIZE = 6;
        for (let i = 0; i < idsNeedingImage.length; i += IMAGE_BATCH_SIZE) {
          if (!active || !supabase) break;
          const batchIds = idsNeedingImage.slice(i, i + IMAGE_BATCH_SIZE);
          const { data: imgRows, error: imgErr } = await supabase
            .from('products')
            .select('id, updated_at, image')
            .in('id', batchIds);

          if (!active) return;
          if (imgErr) {
            console.warn('Aviso ao carregar imagens do Supabase:', imgErr.message);
            continue;
          }

          for (const imgRow of (imgRows || []) as Record<string, unknown>[]) {
            const id = String(imgRow.id || '');
            const updatedKey = String(imgRow.updated_at || '');
            const rowMatch = rows.find((r) => String(r.id || '') === id);
            const resolvedKey = rowMatch ? String(rowMatch.updated_at || '') : updatedKey;
            imageCache.set(id, {
              updatedAt: resolvedKey,
              image: String(imgRow.image || ''),
            });
          }

          onData(buildMergedProducts(rows), initialized);
        }
      }
    } catch (err) {
      console.warn('Falha ao consultar produtos no Supabase:', err);
      scheduleRetry();
    } finally {
      inFlight = false;
      if (active && rerunRequested) {
        rerunRequested = false;
        void fetchLatest();
      }
    }
  };

  void fetchLatest();

  let channel: ReturnType<NonNullable<typeof supabase>['channel']> | null = null;
  try {
    channel = supabase
      .channel(`raffa-products-${++realtimeChannelSeq}`)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'products' }, (payload) => {
        const nextRow = payload.new as Record<string, unknown> | undefined;
        const prevRow = payload.old as Record<string, unknown> | undefined;
        if (nextRow?.id) imageCache.delete(String(nextRow.id));
        if (prevRow?.id) imageCache.delete(String(prevRow.id));
        void fetchLatest();
      })
      .on('postgres_changes', { event: '*', schema: 'public', table: 'catalog_meta' }, () => {
        void fetchLatest();
      })
      .subscribe();
  } catch (err) {
    console.warn('Aviso ao subscrever realtime de produtos:', err);
  }

  const pollTimer = setInterval(() => {
    if (
      active &&
      (typeof document === 'undefined' || document.visibilityState === 'visible') &&
      (typeof navigator === 'undefined' || navigator.onLine !== false)
    ) {
      void fetchLatest();
    }
  }, 12000);

  const handleSyncTrigger = () => {
    void fetchLatest();
  };
  const handleVisibility = () => {
    if (typeof document !== 'undefined' && document.visibilityState === 'visible') {
      void fetchLatest();
    }
  };
  if (typeof window !== 'undefined') {
    window.addEventListener('focus', handleSyncTrigger);
    window.addEventListener('online', handleSyncTrigger);
  }
  if (typeof document !== 'undefined') {
    document.addEventListener('visibilitychange', handleVisibility);
  }

  return () => {
    active = false;
    clearInterval(pollTimer);
    if (retryTimer) {
      clearTimeout(retryTimer);
      retryTimer = null;
    }
    if (typeof window !== 'undefined') {
      window.removeEventListener('focus', handleSyncTrigger);
      window.removeEventListener('online', handleSyncTrigger);
    }
    if (typeof document !== 'undefined') {
      document.removeEventListener('visibilitychange', handleVisibility);
    }
    if (channel) {
      void supabase?.removeChannel(channel);
    }
  };
}

export async function upsertCloudProduct(product: ProductItem): Promise<void> {
  if (!supabase) return;
  const pin = requireAdminPin();

  const safeImage = await ensureCloudSafeImage(product.image);
  const row = buildProductRow(product, safeImage);

  const { error } = await supabase.rpc('raffa_upsert_product', {
    p_pin: pin,
    p_row: row,
  });
  if (error) {
    throw formatRpcError('Erro Supabase ao guardar produto', error);
  }
}

export async function seedAndSyncCatalogToCloud(products: ProductItem[]): Promise<void> {
  if (!supabase) {
    throw new Error('Supabase não configurado nas variáveis de ambiente.');
  }
  const pin = requireAdminPin();

  const prepared = await Promise.all(
    products.map(async (p) => {
      const safeImage = await ensureCloudSafeImage(p.image);
      return buildProductRow(p, safeImage);
    })
  );

  const CHUNK = 12;
  for (let i = 0; i < prepared.length; i += CHUNK) {
    const chunk = prepared.slice(i, i + CHUNK);
    const { error: upsertErr } = await supabase.rpc('raffa_upsert_products_chunk', {
      p_pin: pin,
      p_rows: chunk,
    });
    if (upsertErr) {
      throw formatRpcError('Erro ao enviar lote para Supabase', upsertErr);
    }
  }

  const keepIds = prepared.map((r) => String(r.id));
  const { error: finErr } = await supabase.rpc('raffa_finalize_products_sync', {
    p_pin: pin,
    p_keep_ids: keepIds,
  });
  if (finErr) {
    throw formatRpcError('Erro ao finalizar sincronização no Supabase', finErr);
  }
}

export async function deleteCloudProduct(productId: string): Promise<void> {
  if (!supabase) return;
  const pin = requireAdminPin();

  const id = sanitizeDocId(productId);
  const { error } = await supabase.rpc('raffa_delete_products', {
    p_pin: pin,
    p_ids: [id],
  });
  if (error) {
    throw formatRpcError('Erro ao eliminar produto no Supabase', error);
  }
}

export async function deleteMultipleCloudProducts(productIds: string[]): Promise<void> {
  if (!supabase || productIds.length === 0) return;
  const pin = requireAdminPin();

  const cleanIds = productIds.map((rawId) => sanitizeDocId(rawId));
  const { error } = await supabase.rpc('raffa_delete_products', {
    p_pin: pin,
    p_ids: cleanIds,
  });
  if (error) {
    throw formatRpcError('Erro ao eliminar produtos no Supabase', error);
  }
}

// ============================================================================
// CLOUD FEATURED INFO SYNC (SUPABASE)
// ============================================================================

export function subscribeCloudFeaturedInfo(
  onData: (items: FeaturedInfoItem[], cloudInitialized: boolean) => void
): () => void {
  if (!isSupabaseConfigured || !supabase) {
    return () => undefined;
  }

  let active = true;
  let inFlight = false;
  let rerunRequested = false;
  let retryCount = 0;
  let retryTimer: ReturnType<typeof setTimeout> | null = null;

  const scheduleRetry = () => {
    if (!active || retryTimer) return;
    const delayMs = Math.min(12000, 1500 * Math.pow(2, retryCount));
    retryCount = Math.min(retryCount + 1, 4);
    retryTimer = setTimeout(() => {
      retryTimer = null;
      if (active) {
        void fetchLatest();
      }
    }, delayMs);
  };

  const fetchLatest = async () => {
    if (!supabase || !active) return;
    if (inFlight) {
      rerunRequested = true;
      return;
    }

    inFlight = true;
    try {
      const [{ data: metaRow, error: metaErr }, { data: rows, error: listErr }] = await Promise.all([
        supabase.from('catalog_meta').select('initialized').eq('key', 'featured').maybeSingle(),
        supabase.from('featured_info').select('*').order('created_at', { ascending: false }),
      ]);

      if (!active) return;
      if (metaErr || listErr) {
        console.warn('Aviso ao ler destaques Supabase:', metaErr?.message || listErr?.message);
        scheduleRetry();
        return;
      }

      retryCount = 0;
      if (retryTimer) {
        clearTimeout(retryTimer);
        retryTimer = null;
      }

      const initialized = Boolean(metaRow?.initialized) || (rows && rows.length > 0);
      const mapped = (rows || []).map((row) => mapRowToFeatured(row as Record<string, unknown>));
      onData(mapped, initialized);
    } catch (err) {
      console.warn('Falha ao consultar destaques no Supabase:', err);
      scheduleRetry();
    } finally {
      inFlight = false;
      if (active && rerunRequested) {
        rerunRequested = false;
        void fetchLatest();
      }
    }
  };

  void fetchLatest();

  let channel: ReturnType<NonNullable<typeof supabase>['channel']> | null = null;
  try {
    channel = supabase
      .channel(`raffa-featured-${++realtimeChannelSeq}`)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'featured_info' }, () => {
        void fetchLatest();
      })
      .on('postgres_changes', { event: '*', schema: 'public', table: 'catalog_meta' }, () => {
        void fetchLatest();
      })
      .subscribe();
  } catch (err) {
    console.warn('Aviso ao subscrever realtime de destaques:', err);
  }

  const pollTimer = setInterval(() => {
    if (
      active &&
      (typeof document === 'undefined' || document.visibilityState === 'visible') &&
      (typeof navigator === 'undefined' || navigator.onLine !== false)
    ) {
      void fetchLatest();
    }
  }, 20000);

  const handleSyncTrigger = () => {
    void fetchLatest();
  };
  const handleVisibility = () => {
    if (typeof document !== 'undefined' && document.visibilityState === 'visible') {
      void fetchLatest();
    }
  };
  if (typeof window !== 'undefined') {
    window.addEventListener('focus', handleSyncTrigger);
    window.addEventListener('online', handleSyncTrigger);
  }
  if (typeof document !== 'undefined') {
    document.addEventListener('visibilitychange', handleVisibility);
  }

  return () => {
    active = false;
    clearInterval(pollTimer);
    if (retryTimer) {
      clearTimeout(retryTimer);
      retryTimer = null;
    }
    if (typeof window !== 'undefined') {
      window.removeEventListener('focus', handleSyncTrigger);
      window.removeEventListener('online', handleSyncTrigger);
    }
    if (typeof document !== 'undefined') {
      document.removeEventListener('visibilitychange', handleVisibility);
    }
    if (channel) {
      void supabase?.removeChannel(channel);
    }
  };
}

export async function upsertCloudFeaturedInfo(item: FeaturedInfoItem): Promise<void> {
  if (!supabase) return;
  const pin = requireAdminPin();

  const safeImageUrl = item.imageUrl ? await ensureCloudSafeImage(item.imageUrl) : undefined;
  const row = buildFeaturedRow(item, safeImageUrl);

  const { error } = await supabase.rpc('raffa_upsert_featured', {
    p_pin: pin,
    p_row: row,
  });
  if (error) {
    throw formatRpcError('Erro ao guardar destaque no Supabase', error);
  }
}

export async function syncFeaturedInfoToCloud(items: FeaturedInfoItem[]): Promise<void> {
  if (!supabase) return;
  const pin = requireAdminPin();

  const prepared = await Promise.all(
    items.map(async (item) => {
      const safeImageUrl = item.imageUrl ? await ensureCloudSafeImage(item.imageUrl) : undefined;
      return buildFeaturedRow(item, safeImageUrl);
    })
  );

  const { error } = await supabase.rpc('raffa_sync_featured', {
    p_pin: pin,
    p_rows: prepared,
  });
  if (error) {
    throw formatRpcError('Erro ao sincronizar destaques Supabase', error);
  }
}

export async function deleteCloudFeaturedInfo(infoId: string): Promise<void> {
  if (!supabase) return;
  const pin = requireAdminPin();

  const { error } = await supabase.rpc('raffa_delete_featured', {
    p_pin: pin,
    p_id: sanitizeDocId(infoId),
  });
  if (error) {
    throw formatRpcError('Erro ao eliminar destaque no Supabase', error);
  }
}

// ============================================================================
// CLOUD BRAND LOGO SYNC (SUPABASE)
// ============================================================================

export function subscribeCloudBrandLogo(onData: (logoImage: string | null) => void): () => void {
  if (!isSupabaseConfigured || !supabase) {
    return () => undefined;
  }

  let active = true;
  let inFlight = false;

  const fetchLatest = async () => {
    if (!supabase || !active || inFlight) return;
    inFlight = true;
    try {
      const { data, error } = await supabase
        .from('brand_settings')
        .select('logo_image')
        .eq('id', 'logo')
        .maybeSingle();

      if (!active || error) return;
      if (data) {
        onData(typeof data.logo_image === 'string' && data.logo_image ? data.logo_image : null);
      }
    } catch (err) {
      console.warn('Aviso ao ler logótipo Supabase:', err);
    } finally {
      inFlight = false;
    }
  };

  void fetchLatest();

  let channel: ReturnType<NonNullable<typeof supabase>['channel']> | null = null;
  try {
    channel = supabase
      .channel(`raffa-brand-${++realtimeChannelSeq}`)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'brand_settings' }, () => {
        void fetchLatest();
      })
      .subscribe();
  } catch (err) {
    console.warn('Aviso ao subscrever realtime do logótipo:', err);
  }

  const pollTimer = setInterval(() => {
    if (
      active &&
      (typeof document === 'undefined' || document.visibilityState === 'visible') &&
      (typeof navigator === 'undefined' || navigator.onLine !== false)
    ) {
      void fetchLatest();
    }
  }, 30000);

  const handleSyncTrigger = () => {
    void fetchLatest();
  };
  const handleVisibility = () => {
    if (typeof document !== 'undefined' && document.visibilityState === 'visible') {
      void fetchLatest();
    }
  };
  if (typeof window !== 'undefined') {
    window.addEventListener('focus', handleSyncTrigger);
    window.addEventListener('online', handleSyncTrigger);
  }
  if (typeof document !== 'undefined') {
    document.addEventListener('visibilitychange', handleVisibility);
  }

  return () => {
    active = false;
    clearInterval(pollTimer);
    if (typeof window !== 'undefined') {
      window.removeEventListener('focus', handleSyncTrigger);
      window.removeEventListener('online', handleSyncTrigger);
    }
    if (typeof document !== 'undefined') {
      document.removeEventListener('visibilitychange', handleVisibility);
    }
    if (channel) {
      void supabase?.removeChannel(channel);
    }
  };
}

export async function saveCloudBrandLogo(logoImage: string | null): Promise<void> {
  if (!supabase) return;
  const pin = requireAdminPin();

  const safeLogo = logoImage ? await ensureCloudSafeImage(logoImage) : null;
  const { error } = await supabase.rpc('raffa_save_brand_logo', {
    p_pin: pin,
    p_logo: safeLogo,
  });

  if (error) {
    throw formatRpcError('Erro ao guardar logótipo no Supabase', error);
  }
}

// ============================================================================
// CLOUD QUOTES & CONTACT MESSAGES (SUPABASE)
// ============================================================================

export async function saveCloudQuote(
  quote: QuoteFormData & { id?: string; totalMzn?: number; source?: 'quote_modal' | 'cart_order' }
): Promise<void> {
  if (!supabase) return;
  const id = sanitizeDocId(
    quote.id || `quote-${Date.now()}-${Math.random().toString(36).slice(2, 6)}`
  );

  const row: Record<string, unknown> = {
    id,
    name: String(quote.name || 'Cliente').slice(0, 150),
    phone: String(quote.phone || '').slice(0, 50),
    location: String(quote.location || 'Ribaué / Nampula').slice(0, 200),
    selected_category: String(quote.selectedCategory || 'Geral').slice(0, 150),
    selected_product: String(quote.selectedProduct || '').slice(0, 1000),
    area_or_quantity: String(quote.areaOrQuantity || 'A definir').slice(0, 200),
    notes: quote.notes ? String(quote.notes).slice(0, 2000) : null,
    total_mzn:
      typeof quote.totalMzn === 'number' && !Number.isNaN(quote.totalMzn) ? quote.totalMzn : null,
    source: quote.source === 'quote_modal' || quote.source === 'cart_order' ? quote.source : null,
    status: 'pending',
  };

  try {
    const { error } = await supabase.from('quotes').insert(row);
    if (error) {
      console.warn('Erro ao enviar pedido para Supabase:', error.message);
    }
  } catch (err) {
    console.warn('Erro ao enviar pedido para Supabase:', err);
  }
}

export async function loadCloudQuotes(): Promise<QuoteRecord[]> {
  if (!supabase) return [];
  const pin = requireAdminPin();

  const { data, error } = await supabase.rpc('raffa_list_quotes', { p_pin: pin });

  if (error) {
    throw formatRpcError('Erro ao carregar pedidos do Supabase', error);
  }

  return ((data || []) as Record<string, unknown>[]).map((raw) => ({
    id: String(raw.id || ''),
    name: String(raw.name || ''),
    phone: String(raw.phone || ''),
    location: String(raw.location || ''),
    selectedCategory: String(raw.selected_category || ''),
    selectedProduct: String(raw.selected_product || ''),
    areaOrQuantity: String(raw.area_or_quantity || ''),
    notes: typeof raw.notes === 'string' ? raw.notes : '',
    status: (raw.status as QuoteRecord['status']) || 'pending',
    totalMzn: raw.total_mzn !== null && raw.total_mzn !== undefined ? Number(raw.total_mzn) : undefined,
    source: raw.source === 'quote_modal' || raw.source === 'cart_order' ? raw.source : undefined,
    createdAt: toTimestampMs(raw.created_at),
    updatedAt: raw.updated_at ? toTimestampMs(raw.updated_at) : undefined,
  }));
}

export async function updateCloudQuoteStatus(
  quoteId: string,
  status: 'pending' | 'contacted' | 'resolved'
): Promise<void> {
  if (!supabase) return;
  const pin = requireAdminPin();

  const { error } = await supabase.rpc('raffa_update_quote_status', {
    p_pin: pin,
    p_id: sanitizeDocId(quoteId),
    p_status: status,
  });

  if (error) {
    throw formatRpcError('Erro ao atualizar pedido no Supabase', error);
  }
}

export async function deleteCloudQuote(quoteId: string): Promise<void> {
  if (!supabase) return;
  const pin = requireAdminPin();

  const { error } = await supabase.rpc('raffa_delete_quote', {
    p_pin: pin,
    p_id: sanitizeDocId(quoteId),
  });
  if (error) {
    throw formatRpcError('Erro ao eliminar pedido no Supabase', error);
  }
}

export async function saveCloudContact(messageData: {
  id?: string;
  name: string;
  email?: string;
  phone?: string;
  subject?: string;
  message: string;
}): Promise<void> {
  if (!supabase) return;
  const id = sanitizeDocId(
    messageData.id || `contact-${Date.now()}-${Math.random().toString(36).slice(2, 6)}`
  );

  const row: Record<string, unknown> = {
    id,
    name: String(messageData.name || 'Cliente').slice(0, 150),
    email: messageData.email ? String(messageData.email).slice(0, 150) : null,
    phone: messageData.phone ? String(messageData.phone).slice(0, 50) : null,
    subject: messageData.subject ? String(messageData.subject).slice(0, 200) : null,
    message: String(messageData.message || '-').slice(0, 2500),
    status: 'pending',
  };

  try {
    const { error } = await supabase.from('contact_messages').insert(row);
    if (error) {
      console.warn('Erro ao enviar mensagem para Supabase:', error.message);
    }
  } catch (err) {
    console.warn('Erro ao enviar mensagem para Supabase:', err);
  }
}

export async function loadCloudContacts(): Promise<ContactMessageRecord[]> {
  if (!supabase) return [];
  const pin = requireAdminPin();

  const { data, error } = await supabase.rpc('raffa_list_contacts', { p_pin: pin });

  if (error) {
    throw formatRpcError('Erro ao carregar mensagens do Supabase', error);
  }

  return ((data || []) as Record<string, unknown>[]).map((raw) => ({
    id: String(raw.id || ''),
    name: String(raw.name || ''),
    email: typeof raw.email === 'string' ? raw.email : undefined,
    phone: typeof raw.phone === 'string' ? raw.phone : undefined,
    subject: typeof raw.subject === 'string' ? raw.subject : undefined,
    message: String(raw.message || ''),
    status: raw.status === 'resolved' ? 'resolved' : 'pending',
    createdAt: toTimestampMs(raw.created_at),
    updatedAt: raw.updated_at ? toTimestampMs(raw.updated_at) : undefined,
  }));
}

export async function updateCloudContactStatus(
  contactId: string,
  status: 'pending' | 'resolved'
): Promise<void> {
  if (!supabase) return;
  const pin = requireAdminPin();

  const { error } = await supabase.rpc('raffa_update_contact_status', {
    p_pin: pin,
    p_id: sanitizeDocId(contactId),
    p_status: status,
  });

  if (error) {
    throw formatRpcError('Erro ao atualizar mensagem no Supabase', error);
  }
}

export async function deleteCloudContact(contactId: string): Promise<void> {
  if (!supabase) return;
  const pin = requireAdminPin();

  const { error } = await supabase.rpc('raffa_delete_contact', {
    p_pin: pin,
    p_id: sanitizeDocId(contactId),
  });
  if (error) {
    throw formatRpcError('Erro ao eliminar mensagem no Supabase', error);
  }
}
