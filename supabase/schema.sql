-- ============================================================================
-- Raffa Aliados do Campo - Esquema Supabase (PostgreSQL + RLS + RPC + Realtime)
-- Execute este script no SQL Editor do seu projeto Supabase.
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.admins (
  email TEXT PRIMARY KEY,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO public.admins (email)
VALUES ('raffaaliadosdocampo@gmail.com')
ON CONFLICT (email) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.app_settings (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.app_settings ENABLE ROW LEVEL SECURITY;

-- PIN inicial padrão (4029) guardado apenas em hash SHA-256 na base de dados
INSERT INTO public.app_settings (key, value)
VALUES (
  'admin_pin_hash',
  encode(pg_catalog.sha256('raffa-pin-v1:4029'::bytea), 'hex')
)
ON CONFLICT (key) DO NOTHING;

CREATE OR REPLACE FUNCTION public.is_raffa_admin()
RETURNS BOOLEAN
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    auth.role() = 'authenticated'
    AND (
      lower(coalesce(auth.jwt() ->> 'email', '')) = 'raffaaliadosdocampo@gmail.com'
      OR EXISTS (
        SELECT 1
        FROM public.admins a
        WHERE lower(a.email) = lower(coalesce(auth.jwt() ->> 'email', ''))
      )
    );
$$;

CREATE OR REPLACE FUNCTION public.assert_raffa_pin(p_pin TEXT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_expected TEXT;
  v_actual TEXT;
BEGIN
  IF public.is_raffa_admin() THEN
    RETURN;
  END IF;

  SELECT value INTO v_expected
  FROM public.app_settings
  WHERE key = 'admin_pin_hash';

  IF v_expected IS NULL THEN
    v_expected := encode(pg_catalog.sha256('raffa-pin-v1:4029'::bytea), 'hex');
  END IF;

  v_actual := encode(pg_catalog.sha256(('raffa-pin-v1:' || coalesce(p_pin, ''))::bytea), 'hex');

  IF v_actual <> v_expected THEN
    RAISE EXCEPTION 'Código PIN de administrador inválido' USING ERRCODE = '42501';
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.assert_raffa_pin(TEXT) FROM PUBLIC;

CREATE TABLE IF NOT EXISTS public.catalog_meta (
  key TEXT PRIMARY KEY,
  initialized BOOLEAN NOT NULL DEFAULT FALSE,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.products (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  category TEXT NOT NULL,
  category_label TEXT NOT NULL,
  tagline TEXT NOT NULL DEFAULT '',
  description TEXT NOT NULL DEFAULT '',
  image TEXT NOT NULL,
  popular BOOLEAN NOT NULL DEFAULT FALSE,
  is_user_created BOOLEAN NOT NULL DEFAULT FALSE,
  sub_category TEXT,
  badge TEXT,
  price_mzn NUMERIC,
  price_unit TEXT,
  stock_status TEXT NOT NULL DEFAULT 'available',
  varieties JSONB,
  specs JSONB,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.featured_info (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  category TEXT NOT NULL,
  category_label TEXT NOT NULL,
  summary TEXT NOT NULL DEFAULT '',
  highlight_style TEXT NOT NULL DEFAULT 'amber',
  action_type TEXT NOT NULL DEFAULT 'whatsapp',
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  badge_text TEXT,
  details TEXT,
  action_text TEXT,
  action_url_or_message TEXT,
  image_url TEXT,
  date_text TEXT,
  priority_order INTEGER,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.brand_settings (
  id TEXT PRIMARY KEY,
  logo_image TEXT,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.quotes (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  phone TEXT NOT NULL DEFAULT '',
  location TEXT NOT NULL DEFAULT '',
  selected_category TEXT NOT NULL DEFAULT '',
  selected_product TEXT NOT NULL DEFAULT '',
  area_or_quantity TEXT NOT NULL DEFAULT '',
  notes TEXT,
  total_mzn NUMERIC,
  source TEXT,
  status TEXT NOT NULL DEFAULT 'pending',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.contact_messages (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  email TEXT,
  phone TEXT,
  subject TEXT,
  message TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Ativar Row Level Security (RLS) em todas as tabelas
ALTER TABLE public.admins ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.catalog_meta ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.products ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.featured_info ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.brand_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.quotes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.contact_messages ENABLE ROW LEVEL SECURITY;

-- Políticas para admins
DROP POLICY IF EXISTS "Admins read own row" ON public.admins;
CREATE POLICY "Admins read own row"
  ON public.admins FOR SELECT
  USING (
    auth.role() = 'authenticated'
    AND lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  );

-- Políticas para catalog_meta (leitura pública, escrita via RPC admin ou Supabase Admin)
DROP POLICY IF EXISTS "Public read catalog_meta" ON public.catalog_meta;
CREATE POLICY "Public read catalog_meta"
  ON public.catalog_meta FOR SELECT
  USING (TRUE);

DROP POLICY IF EXISTS "Admin write catalog_meta" ON public.catalog_meta;
CREATE POLICY "Admin write catalog_meta"
  ON public.catalog_meta FOR ALL
  USING (public.is_raffa_admin())
  WITH CHECK (public.is_raffa_admin());

-- Políticas para products (leitura pública, escrita via RPC admin ou Supabase Admin)
DROP POLICY IF EXISTS "Public read products" ON public.products;
CREATE POLICY "Public read products"
  ON public.products FOR SELECT
  USING (TRUE);

DROP POLICY IF EXISTS "Admin write products" ON public.products;
CREATE POLICY "Admin write products"
  ON public.products FOR ALL
  USING (public.is_raffa_admin())
  WITH CHECK (public.is_raffa_admin());

-- Políticas para featured_info (leitura pública, escrita via RPC admin ou Supabase Admin)
DROP POLICY IF EXISTS "Public read featured_info" ON public.featured_info;
CREATE POLICY "Public read featured_info"
  ON public.featured_info FOR SELECT
  USING (TRUE);

DROP POLICY IF EXISTS "Admin write featured_info" ON public.featured_info;
CREATE POLICY "Admin write featured_info"
  ON public.featured_info FOR ALL
  USING (public.is_raffa_admin())
  WITH CHECK (public.is_raffa_admin());

-- Políticas para brand_settings (leitura pública, escrita via RPC admin ou Supabase Admin)
DROP POLICY IF EXISTS "Public read brand_settings" ON public.brand_settings;
CREATE POLICY "Public read brand_settings"
  ON public.brand_settings FOR SELECT
  USING (TRUE);

DROP POLICY IF EXISTS "Admin write brand_settings" ON public.brand_settings;
CREATE POLICY "Admin write brand_settings"
  ON public.brand_settings FOR ALL
  USING (public.is_raffa_admin())
  WITH CHECK (public.is_raffa_admin());

-- Políticas para quotes (clientes podem enviar, gestão apenas via RPC admin ou Supabase Admin)
DROP POLICY IF EXISTS "Public insert quotes" ON public.quotes;
CREATE POLICY "Public insert quotes"
  ON public.quotes FOR INSERT
  WITH CHECK (char_length(trim(name)) > 0);

DROP POLICY IF EXISTS "Admin manage quotes" ON public.quotes;
CREATE POLICY "Admin manage quotes"
  ON public.quotes FOR SELECT
  USING (public.is_raffa_admin());

DROP POLICY IF EXISTS "Admin update quotes" ON public.quotes;
CREATE POLICY "Admin update quotes"
  ON public.quotes FOR UPDATE
  USING (public.is_raffa_admin())
  WITH CHECK (public.is_raffa_admin());

DROP POLICY IF EXISTS "Admin delete quotes" ON public.quotes;
CREATE POLICY "Admin delete quotes"
  ON public.quotes FOR DELETE
  USING (public.is_raffa_admin());

-- Políticas para contact_messages (clientes podem enviar, gestão apenas via RPC admin ou Supabase Admin)
DROP POLICY IF EXISTS "Public insert contact_messages" ON public.contact_messages;
CREATE POLICY "Public insert contact_messages"
  ON public.contact_messages FOR INSERT
  WITH CHECK (char_length(trim(name)) > 0 AND char_length(trim(message)) > 0);

DROP POLICY IF EXISTS "Admin manage contact_messages" ON public.contact_messages;
CREATE POLICY "Admin manage contact_messages"
  ON public.contact_messages FOR SELECT
  USING (public.is_raffa_admin());

DROP POLICY IF EXISTS "Admin update contact_messages" ON public.contact_messages;
CREATE POLICY "Admin update contact_messages"
  ON public.contact_messages FOR UPDATE
  USING (public.is_raffa_admin())
  WITH CHECK (public.is_raffa_admin());

DROP POLICY IF EXISTS "Admin delete contact_messages" ON public.contact_messages;
CREATE POLICY "Admin delete contact_messages"
  ON public.contact_messages FOR DELETE
  USING (public.is_raffa_admin());

-- ============================================================================
-- Funções RPC seguras para sincronização automática após verificação do PIN
-- ============================================================================

CREATE OR REPLACE FUNCTION public.raffa_verify_admin_pin(p_pin TEXT)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  PERFORM public.assert_raffa_pin(p_pin);
  RETURN TRUE;
EXCEPTION WHEN insufficient_privilege THEN
  RETURN FALSE;
END;
$$;
GRANT EXECUTE ON FUNCTION public.raffa_verify_admin_pin(TEXT) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.raffa_change_admin_pin(p_old_pin TEXT, p_new_pin TEXT)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  PERFORM public.assert_raffa_pin(p_old_pin);
  IF coalesce(p_new_pin, '') !~ '^\d{4}$' THEN
    RAISE EXCEPTION 'O novo PIN deve ter exatamente 4 dígitos numéricos.';
  END IF;

  INSERT INTO public.app_settings (key, value, updated_at)
  VALUES (
    'admin_pin_hash',
    encode(pg_catalog.sha256(('raffa-pin-v1:' || p_new_pin)::bytea), 'hex'),
    NOW()
  )
  ON CONFLICT (key) DO UPDATE SET
    value = EXCLUDED.value,
    updated_at = NOW();

  RETURN TRUE;
END;
$$;
GRANT EXECUTE ON FUNCTION public.raffa_change_admin_pin(TEXT, TEXT) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.raffa_upsert_product(p_pin TEXT, p_row JSONB)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  PERFORM public.assert_raffa_pin(p_pin);

  INSERT INTO public.products (
    id, name, category, category_label, tagline, description, image,
    popular, is_user_created, sub_category, badge, price_mzn, price_unit,
    stock_status, varieties, specs, updated_at
  )
  VALUES (
    p_row ->> 'id',
    coalesce(p_row ->> 'name', 'Produto'),
    coalesce(p_row ->> 'category', 'horticolas'),
    coalesce(p_row ->> 'category_label', 'Sementes'),
    coalesce(p_row ->> 'tagline', ''),
    coalesce(p_row ->> 'description', ''),
    coalesce(p_row ->> 'image', ''),
    coalesce((p_row ->> 'popular')::BOOLEAN, FALSE),
    coalesce((p_row ->> 'is_user_created')::BOOLEAN, FALSE),
    NULLIF(p_row ->> 'sub_category', ''),
    NULLIF(p_row ->> 'badge', ''),
    NULLIF(p_row ->> 'price_mzn', '')::NUMERIC,
    NULLIF(p_row ->> 'price_unit', ''),
    coalesce(NULLIF(p_row ->> 'stock_status', ''), 'available'),
    NULLIF(p_row -> 'varieties', 'null'::JSONB),
    NULLIF(p_row -> 'specs', 'null'::JSONB),
    NOW()
  )
  ON CONFLICT (id) DO UPDATE SET
    name = EXCLUDED.name,
    category = EXCLUDED.category,
    category_label = EXCLUDED.category_label,
    tagline = EXCLUDED.tagline,
    description = EXCLUDED.description,
    image = EXCLUDED.image,
    popular = EXCLUDED.popular,
    is_user_created = EXCLUDED.is_user_created,
    sub_category = EXCLUDED.sub_category,
    badge = EXCLUDED.badge,
    price_mzn = EXCLUDED.price_mzn,
    price_unit = EXCLUDED.price_unit,
    stock_status = EXCLUDED.stock_status,
    varieties = EXCLUDED.varieties,
    specs = EXCLUDED.specs,
    updated_at = NOW();

  INSERT INTO public.catalog_meta (key, initialized, updated_at)
  VALUES ('catalog', TRUE, NOW())
  ON CONFLICT (key) DO UPDATE SET initialized = TRUE, updated_at = NOW();
END;
$$;
GRANT EXECUTE ON FUNCTION public.raffa_upsert_product(TEXT, JSONB) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.raffa_upsert_products_chunk(p_pin TEXT, p_rows JSONB)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  PERFORM public.assert_raffa_pin(p_pin);

  INSERT INTO public.products (
    id, name, category, category_label, tagline, description, image,
    popular, is_user_created, sub_category, badge, price_mzn, price_unit,
    stock_status, varieties, specs, updated_at
  )
  SELECT
    elem ->> 'id',
    coalesce(elem ->> 'name', 'Produto'),
    coalesce(elem ->> 'category', 'horticolas'),
    coalesce(elem ->> 'category_label', 'Sementes'),
    coalesce(elem ->> 'tagline', ''),
    coalesce(elem ->> 'description', ''),
    coalesce(elem ->> 'image', ''),
    coalesce((elem ->> 'popular')::BOOLEAN, FALSE),
    coalesce((elem ->> 'is_user_created')::BOOLEAN, FALSE),
    NULLIF(elem ->> 'sub_category', ''),
    NULLIF(elem ->> 'badge', ''),
    NULLIF(elem ->> 'price_mzn', '')::NUMERIC,
    NULLIF(elem ->> 'price_unit', ''),
    coalesce(NULLIF(elem ->> 'stock_status', ''), 'available'),
    NULLIF(elem -> 'varieties', 'null'::JSONB),
    NULLIF(elem -> 'specs', 'null'::JSONB),
    NOW()
  FROM jsonb_array_elements(coalesce(p_rows, '[]'::JSONB)) AS elem
  ON CONFLICT (id) DO UPDATE SET
    name = EXCLUDED.name,
    category = EXCLUDED.category,
    category_label = EXCLUDED.category_label,
    tagline = EXCLUDED.tagline,
    description = EXCLUDED.description,
    image = EXCLUDED.image,
    popular = EXCLUDED.popular,
    is_user_created = EXCLUDED.is_user_created,
    sub_category = EXCLUDED.sub_category,
    badge = EXCLUDED.badge,
    price_mzn = EXCLUDED.price_mzn,
    price_unit = EXCLUDED.price_unit,
    stock_status = EXCLUDED.stock_status,
    varieties = EXCLUDED.varieties,
    specs = EXCLUDED.specs,
    updated_at = NOW();
END;
$$;
GRANT EXECUTE ON FUNCTION public.raffa_upsert_products_chunk(TEXT, JSONB) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.raffa_finalize_products_sync(p_pin TEXT, p_keep_ids TEXT[])
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  PERFORM public.assert_raffa_pin(p_pin);

  DELETE FROM public.products
  WHERE NOT (id = ANY(coalesce(p_keep_ids, ARRAY[]::TEXT[])));

  INSERT INTO public.catalog_meta (key, initialized, updated_at)
  VALUES ('catalog', TRUE, NOW())
  ON CONFLICT (key) DO UPDATE SET initialized = TRUE, updated_at = NOW();
END;
$$;
GRANT EXECUTE ON FUNCTION public.raffa_finalize_products_sync(TEXT, TEXT[]) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.raffa_delete_products(p_pin TEXT, p_ids TEXT[])
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  PERFORM public.assert_raffa_pin(p_pin);

  INSERT INTO public.catalog_meta (key, initialized, updated_at)
  VALUES ('catalog', TRUE, NOW())
  ON CONFLICT (key) DO UPDATE SET initialized = TRUE, updated_at = NOW();

  DELETE FROM public.products
  WHERE id = ANY(coalesce(p_ids, ARRAY[]::TEXT[]));
END;
$$;
GRANT EXECUTE ON FUNCTION public.raffa_delete_products(TEXT, TEXT[]) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.raffa_upsert_featured(p_pin TEXT, p_row JSONB)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  PERFORM public.assert_raffa_pin(p_pin);

  INSERT INTO public.featured_info (
    id, title, category, category_label, summary, highlight_style,
    action_type, is_active, badge_text, details, action_text,
    action_url_or_message, image_url, date_text, priority_order, updated_at
  )
  VALUES (
    p_row ->> 'id',
    coalesce(p_row ->> 'title', 'Comunicado'),
    coalesce(p_row ->> 'category', 'campanha'),
    coalesce(p_row ->> 'category_label', 'Campanha'),
    coalesce(p_row ->> 'summary', ''),
    coalesce(p_row ->> 'highlight_style', 'amber'),
    coalesce(p_row ->> 'action_type', 'whatsapp'),
    coalesce((p_row ->> 'is_active')::BOOLEAN, TRUE),
    NULLIF(p_row ->> 'badge_text', ''),
    NULLIF(p_row ->> 'details', ''),
    NULLIF(p_row ->> 'action_text', ''),
    NULLIF(p_row ->> 'action_url_or_message', ''),
    NULLIF(p_row ->> 'image_url', ''),
    NULLIF(p_row ->> 'date_text', ''),
    NULLIF(p_row ->> 'priority_order', '')::INTEGER,
    NOW()
  )
  ON CONFLICT (id) DO UPDATE SET
    title = EXCLUDED.title,
    category = EXCLUDED.category,
    category_label = EXCLUDED.category_label,
    summary = EXCLUDED.summary,
    highlight_style = EXCLUDED.highlight_style,
    action_type = EXCLUDED.action_type,
    is_active = EXCLUDED.is_active,
    badge_text = EXCLUDED.badge_text,
    details = EXCLUDED.details,
    action_text = EXCLUDED.action_text,
    action_url_or_message = EXCLUDED.action_url_or_message,
    image_url = EXCLUDED.image_url,
    date_text = EXCLUDED.date_text,
    priority_order = EXCLUDED.priority_order,
    updated_at = NOW();

  INSERT INTO public.catalog_meta (key, initialized, updated_at)
  VALUES ('featured', TRUE, NOW())
  ON CONFLICT (key) DO UPDATE SET initialized = TRUE, updated_at = NOW();
END;
$$;
GRANT EXECUTE ON FUNCTION public.raffa_upsert_featured(TEXT, JSONB) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.raffa_sync_featured(p_pin TEXT, p_rows JSONB)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_keep_ids TEXT[];
BEGIN
  PERFORM public.assert_raffa_pin(p_pin);

  SELECT coalesce(array_agg(elem ->> 'id'), ARRAY[]::TEXT[])
  INTO v_keep_ids
  FROM jsonb_array_elements(coalesce(p_rows, '[]'::JSONB)) AS elem;

  INSERT INTO public.featured_info (
    id, title, category, category_label, summary, highlight_style,
    action_type, is_active, badge_text, details, action_text,
    action_url_or_message, image_url, date_text, priority_order, updated_at
  )
  SELECT
    elem ->> 'id',
    coalesce(elem ->> 'title', 'Comunicado'),
    coalesce(elem ->> 'category', 'campanha'),
    coalesce(elem ->> 'category_label', 'Campanha'),
    coalesce(elem ->> 'summary', ''),
    coalesce(elem ->> 'highlight_style', 'amber'),
    coalesce(elem ->> 'action_type', 'whatsapp'),
    coalesce((elem ->> 'is_active')::BOOLEAN, TRUE),
    NULLIF(elem ->> 'badge_text', ''),
    NULLIF(elem ->> 'details', ''),
    NULLIF(elem ->> 'action_text', ''),
    NULLIF(elem ->> 'action_url_or_message', ''),
    NULLIF(elem ->> 'image_url', ''),
    NULLIF(elem ->> 'date_text', ''),
    NULLIF(elem ->> 'priority_order', '')::INTEGER,
    NOW()
  FROM jsonb_array_elements(coalesce(p_rows, '[]'::JSONB)) AS elem
  ON CONFLICT (id) DO UPDATE SET
    title = EXCLUDED.title,
    category = EXCLUDED.category,
    category_label = EXCLUDED.category_label,
    summary = EXCLUDED.summary,
    highlight_style = EXCLUDED.highlight_style,
    action_type = EXCLUDED.action_type,
    is_active = EXCLUDED.is_active,
    badge_text = EXCLUDED.badge_text,
    details = EXCLUDED.details,
    action_text = EXCLUDED.action_text,
    action_url_or_message = EXCLUDED.action_url_or_message,
    image_url = EXCLUDED.image_url,
    date_text = EXCLUDED.date_text,
    priority_order = EXCLUDED.priority_order,
    updated_at = NOW();

  DELETE FROM public.featured_info
  WHERE NOT (id = ANY(v_keep_ids));

  INSERT INTO public.catalog_meta (key, initialized, updated_at)
  VALUES ('featured', TRUE, NOW())
  ON CONFLICT (key) DO UPDATE SET initialized = TRUE, updated_at = NOW();
END;
$$;
GRANT EXECUTE ON FUNCTION public.raffa_sync_featured(TEXT, JSONB) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.raffa_delete_featured(p_pin TEXT, p_id TEXT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  PERFORM public.assert_raffa_pin(p_pin);

  INSERT INTO public.catalog_meta (key, initialized, updated_at)
  VALUES ('featured', TRUE, NOW())
  ON CONFLICT (key) DO UPDATE SET initialized = TRUE, updated_at = NOW();

  DELETE FROM public.featured_info WHERE id = p_id;
END;
$$;
GRANT EXECUTE ON FUNCTION public.raffa_delete_featured(TEXT, TEXT) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.raffa_save_brand_logo(p_pin TEXT, p_logo TEXT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  PERFORM public.assert_raffa_pin(p_pin);

  INSERT INTO public.brand_settings (id, logo_image, updated_at)
  VALUES ('logo', p_logo, NOW())
  ON CONFLICT (id) DO UPDATE SET
    logo_image = EXCLUDED.logo_image,
    updated_at = NOW();
END;
$$;
GRANT EXECUTE ON FUNCTION public.raffa_save_brand_logo(TEXT, TEXT) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.raffa_list_quotes(p_pin TEXT)
RETURNS SETOF public.quotes
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  PERFORM public.assert_raffa_pin(p_pin);
  RETURN QUERY SELECT * FROM public.quotes ORDER BY created_at DESC;
END;
$$;
GRANT EXECUTE ON FUNCTION public.raffa_list_quotes(TEXT) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.raffa_update_quote_status(p_pin TEXT, p_id TEXT, p_status TEXT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  PERFORM public.assert_raffa_pin(p_pin);
  UPDATE public.quotes
  SET status = coalesce(p_status, 'pending'), updated_at = NOW()
  WHERE id = p_id;
END;
$$;
GRANT EXECUTE ON FUNCTION public.raffa_update_quote_status(TEXT, TEXT, TEXT) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.raffa_delete_quote(p_pin TEXT, p_id TEXT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  PERFORM public.assert_raffa_pin(p_pin);
  DELETE FROM public.quotes WHERE id = p_id;
END;
$$;
GRANT EXECUTE ON FUNCTION public.raffa_delete_quote(TEXT, TEXT) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.raffa_list_contacts(p_pin TEXT)
RETURNS SETOF public.contact_messages
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  PERFORM public.assert_raffa_pin(p_pin);
  RETURN QUERY SELECT * FROM public.contact_messages ORDER BY created_at DESC;
END;
$$;
GRANT EXECUTE ON FUNCTION public.raffa_list_contacts(TEXT) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.raffa_update_contact_status(p_pin TEXT, p_id TEXT, p_status TEXT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  PERFORM public.assert_raffa_pin(p_pin);
  UPDATE public.contact_messages
  SET status = coalesce(p_status, 'pending'), updated_at = NOW()
  WHERE id = p_id;
END;
$$;
GRANT EXECUTE ON FUNCTION public.raffa_update_contact_status(TEXT, TEXT, TEXT) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.raffa_delete_contact(p_pin TEXT, p_id TEXT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  PERFORM public.assert_raffa_pin(p_pin);
  DELETE FROM public.contact_messages WHERE id = p_id;
END;
$$;
GRANT EXECUTE ON FUNCTION public.raffa_delete_contact(TEXT, TEXT) TO anon, authenticated;

-- Ativar Realtime para atualizações imediatas em todos os dispositivos
DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.catalog_meta;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.products;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.featured_info;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.brand_settings;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

-- Garantir que eventos DELETE e UPDATE sejam transmitidos na íntegra pelo Realtime
ALTER TABLE public.catalog_meta REPLICA IDENTITY FULL;
ALTER TABLE public.products REPLICA IDENTITY FULL;
ALTER TABLE public.featured_info REPLICA IDENTITY FULL;
ALTER TABLE public.brand_settings REPLICA IDENTITY FULL;

-- Carga inicial idempotente dos 36 produtos padrão do catálogo
-- Só executa se o catálogo ainda não tiver sido inicializado (não restaura itens eliminados posteriormente)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.catalog_meta WHERE key = 'catalog' AND initialized = TRUE
  ) THEN
    INSERT INTO public.products (
      id, name, category, category_label, tagline, description, image,
      popular, is_user_created, sub_category, badge, price_mzn, price_unit,
      stock_status, varieties, specs
    )
    VALUES
      ('milho-hibrido-alta-produtividade', 'Sementes de Milho Híbrido & OPV', 'milho', 'Milho', 'Variedades de alta produtividade e resistência à seca', 'Sementes com excelente empalhamento, sabugo fino e grão pesado. Ideais para solos de Ribaué, Malema e toda a região de Nampula com alta resposta à adubação.', 'https://images.unsplash.com/photo-1551754655-cd27e38d2076?auto=format&fit=crop&w=800&q=80', TRUE, FALSE, NULL, 'Mais Vendido', NULL, NULL, 'available', '["PAN 53 / PAN 67","SC 513 / SC 719","Matuba (OPV)","Zm 521"]'::JSONB, '{"cycleDays":"110 - 135 dias","seedRatePerHa":"20 - 25 kg / hectare","recommendedSpacing":"75 - 80 cm entre linhas × 25 - 30 cm entre plantas (1 planta/cova)","potentialYield":"4.5 a 7.5 Toneladas / ha","packaging":"Embalagens de 2 kg, 5 kg, 10 kg e 25 kg"}'::JSONB),
      ('feijao-variedades', 'Variedades de Feijão Selecionadas', 'feijao', 'Feijão', 'Feijão Boer, Nhemba, Manteiga e Holandês', 'Sementes de leguminosas altamente proteicas com excelente fixação biológica de azoto no solo e alta procura no mercado moçambicano.', 'https://images.unsplash.com/photo-1588681664899-f142ff2dc9b1?auto=format&fit=crop&w=800&q=80', TRUE, FALSE, NULL, 'Essencial', NULL, NULL, 'available', '["Feijão Boer (Caxoco / Pigeon Pea)","Feijão Nhemba (IT-16 / Vigna)","Feijão Manteiga / Calima","Feijão Holandês / Sugar Beans"]'::JSONB, '{"cycleDays":"65 - 90 dias (Nhemba/Manteiga) | 140 - 180 dias (Boer)","seedRatePerHa":"20 - 45 kg / hectare (conforme a variedade)","recommendedSpacing":"50 cm entre linhas × 20 cm entre plantas","potentialYield":"1.2 a 2.5 Toneladas / ha","packaging":"Sacos de 1 kg, 5 kg, 10 kg e 25 kg"}'::JSONB),
      ('arroz-certificadas', 'Sementes de Arroz Certificadas', 'arroz', 'Arroz', 'Sementes certificadas para a sua lavoura', 'Grãos longos, aromáticos e de excelente cozimento. Sementes vigorosas com alta taxa de perfilhamento e tolerância a manchas foliares.', 'https://images.unsplash.com/photo-1536304993881-ff6e9eefa2a6?auto=format&fit=crop&w=800&q=80', TRUE, FALSE, NULL, 'Certificado', NULL, NULL, 'available', '["Limpopo (ITA 312)","Chibi","Nélica 4 (Sequeiro)","Macassane"]'::JSONB, '{"cycleDays":"115 - 130 dias","seedRatePerHa":"35 - 45 kg / hectare (transplante) | 60 - 80 kg (sementeira directa)","recommendedSpacing":"20 cm × 20 cm no transplante","potentialYield":"3.5 a 6.0 Toneladas / ha","packaging":"Sacos de 5 kg, 10 kg e 25 kg"}'::JSONB),
      ('horticola-abobora-branca', 'Sementes de Abóbora Branca / Moranga (Livre de OGM)', 'horticolas', 'Hortícolas', 'Fruto grande e achatado com polpa alaranjada doce e excelente conservação', 'Sementes selecionadas de polinização aberta (OGM Free). Produz abóboras grandes de casca branca-acinzentada estriada e polpa densa, doce e nutritiva. Planta vigorosa e rústica, com excelente aproveitamento comercial dos frutos e das folhas tenras (marracha).', 'https://images.unsplash.com/photo-1570586435833-893240e5c35d?auto=format&fit=crop&w=800&q=80', TRUE, FALSE, 'cucurbitaceas', 'Livre de OGM', NULL, NULL, 'available', '["Abóbora Branca Regional Moçambicana","Moranga de Mesa","Abóbora Coroa"]'::JSONB, '{"cycleDays":"100 - 120 dias","seedRatePerHa":"2.0 a 3.0 kg / hectare (2 a 3 sementes por cova)","recommendedSpacing":"2.0 m entre linhas × 1.5 m a 2.0 m entre covas","potentialYield":"18 a 30 Toneladas / ha","packaging":"Envelopes de 50g, 100g e latas herméticas de 500g"}'::JSONB),
      ('horticola-acelga-verde', 'Acelga Verde de Talo Branco (Lucullus / Fordhook)', 'horticolas', 'Hortícolas', 'Folhas verde-escuras crespas e talos brancos carnosos e suculentos', 'Variedade de alto rendimento foliar e rebrotamento rápido após sucessivos cortes. Folhas amplas e crespas com talos grossos e crocantes de cor branca leitosa. Rica em ferro, cálcio e vitaminas A e C.', 'https://images.unsplash.com/photo-1540420773420-3366772f4999?auto=format&fit=crop&w=800&q=80', FALSE, FALSE, 'folhosas', 'Cortes Sucessivos', NULL, NULL, 'available', '["Fordhook Giant","Lucullus","Verde de Talo Largo"]'::JSONB, '{"cycleDays":"50 - 65 dias (colheita contínua por vários meses)","seedRatePerHa":"3.0 a 4.0 kg / ha (sementeira directa) ou 1.5 kg (transplante)","recommendedSpacing":"40 cm entre linhas × 25 cm entre plantas","potentialYield":"25 a 40 Toneladas / ha em múltiplos cortes","packaging":"Envelopes de 10g, 50g e 100g"}'::JSONB),
      ('horticola-acelga-rubra', 'Acelga Rubra / Rhubarb Chard (Talo Vermelho-Rubi)', 'horticolas', 'Hortícolas', 'Talos e nervuras vermelho-rubi intenso com alto apelo comercial', 'Variedade especial de acelga com talos e nervuras carmesim vibrantes e folhas verde-escuras brilhantes. Proporciona um contraste visual excecional no mercado e restaurantes, com excelente valor nutritivo e sabor suave.', 'https://images.unsplash.com/photo-1524179091875-bf99a9a6fa97?auto=format&fit=crop&w=800&q=80', FALSE, FALSE, 'folhosas', 'Mercado Gourmet', NULL, NULL, 'available', '["Rhubarb Chard","Ruby Red","Vulcan"]'::JSONB, '{"cycleDays":"55 - 70 dias","seedRatePerHa":"3.0 a 4.0 kg / ha","recommendedSpacing":"40 cm entre linhas × 25 cm entre plantas","potentialYield":"20 a 35 Toneladas / ha","packaging":"Envelopes herméticos de 10g e 50g"}'::JSONB),
      ('horticola-alho-frances', 'Alho-Francês / Alho-Poró (Carentan / Musselburgh)', 'horticolas', 'Hortícolas', 'Fuste grosso, branco e comprido com folhas verde-azuladas', 'Hortaliça aromática de fuste branco longo e uniforme. Tolera bem variações de temperatura e apresenta excelente textura e aroma requintado para a culinária e comércio em maços frescos.', 'https://images.unsplash.com/photo-1587049352846-4a222e784d38?auto=format&fit=crop&w=800&q=80', FALSE, FALSE, 'folhosas', 'Aroma Suave', NULL, NULL, 'available', '["Carentan","Giant Musselburgh","Electra"]'::JSONB, '{"cycleDays":"90 - 120 dias após transplante","seedRatePerHa":"1.5 a 2.5 kg / hectare em alfobre","recommendedSpacing":"30 - 40 cm entre linhas × 15 cm entre plantas","potentialYield":"20 a 30 Toneladas / ha","packaging":"Envelopes de 10g, 50g e latas de 100g"}'::JSONB),
      ('horticola-beringela-redonda', 'Beringela Redonda / Gota (Black Beauty / Florida)', 'horticolas', 'Hortícolas', 'Frutos ovais e volumosos roxo-escuro brilhante e polpa firme', 'Planta arbustiva vigorosa e de alta carga produtiva. Produz beringelas volumosas de formato arredondado a piriforme, casca lustrosa quase preta e polpa branca e consistente com baixíssimo amargor.', 'https://images.unsplash.com/photo-1615485290382-441e4d049cb5?auto=format&fit=crop&w=800&q=80', TRUE, FALSE, 'frutos', 'Alta Rentabilidade', NULL, NULL, 'available', '["Black Beauty","Florida Market","Long Purple"]'::JSONB, '{"cycleDays":"75 - 90 dias após transplante","seedRatePerHa":"200g a 300g / hectare (em viveiro/alfobre)","recommendedSpacing":"80 - 100 cm entre linhas × 50 - 60 cm entre plantas","potentialYield":"25 a 45 Toneladas / ha","packaging":"Envelopes de 10g, 50g e latas de 100g"}'::JSONB),
      ('horticola-beterraba-detroit', 'Beterraba de Mesa (Detroit Dark Red / Early Wonder)', 'horticolas', 'Hortícolas', 'Raízes redondas uniformes de polpa vermelho-sangue doce e firme', 'Cultivar clássica de raiz globular, casca lisa e polpa vermelho-escura intensa sem anéis brancos lenhosos. Apresenta elevado teor de açúcar e folhas vigorosas com talos avermelhados comestíveis.', 'https://images.unsplash.com/photo-1593105544559-ecb03bf76f82?auto=format&fit=crop&w=800&q=80', TRUE, FALSE, 'raizes', 'Ciclo Rápido', NULL, NULL, 'available', '["Detroit Dark Red","Early Wonder Tall Top","Crimson Globe"]'::JSONB, '{"cycleDays":"60 - 75 dias","seedRatePerHa":"8.0 a 12.0 kg / ha (sementeira directa)","recommendedSpacing":"25 - 30 cm entre linhas × 10 cm entre plantas após desbaste","potentialYield":"20 a 35 Toneladas / ha","packaging":"Envelopes de 25g, 100g e latas de 500g"}'::JSONB),
      ('horticola-cebola-roxa', 'Cebola Roxa / Vermelha (Red Creole / Bombay Red)', 'horticolas', 'Hortícolas', 'Bulbos firmes de casca roxa-avermelhada e excelente conservação', 'Variedade de dias curtos perfeitamente adaptada ao clima de Nampula. Produz bulbos compactos, ligeiramente achatados, com camadas roxas marcantes, sabor pungente característico e altíssima durabilidade pós-colheita.', 'https://images.unsplash.com/photo-1618512496248-a07fe83aa8cb?auto=format&fit=crop&w=800&q=80', TRUE, FALSE, 'raizes', 'Excelente Armazenamento', NULL, NULL, 'available', '["Red Creole","Bombay Red","Red Tropicana F1"]'::JSONB, '{"cycleDays":"120 - 140 dias","seedRatePerHa":"3.5 a 4.5 kg / ha em viveiro para transplante","recommendedSpacing":"20 cm entre linhas × 10 - 12 cm entre plantas","potentialYield":"25 a 38 Toneladas / ha","packaging":"Latas herméticas de 50g, 100g e 500g"}'::JSONB),
      ('horticola-cebola-amarela', 'Cebola Dourada / Amarela (Texas Grano / Baia)', 'horticolas', 'Hortícolas', 'Bulbos arredondados de casca dourada e polpa branca doce e sumarenta', 'Cebola precoce de dias curtos, muito procurada pelo mercado pela sua suavidade e polpa carnuda. Excelente vigor germinativo e uniformidade no tamanho dos bulbos.', 'https://images.unsplash.com/photo-1508747703725-719777637510?auto=format&fit=crop&w=800&q=80', TRUE, FALSE, 'raizes', 'Alta Produtividade', NULL, NULL, 'available', '["Texas Early Grano 502","Baia Periférica","Granex 33 F1"]'::JSONB, '{"cycleDays":"115 - 135 dias","seedRatePerHa":"3.5 a 4.5 kg / hectare","recommendedSpacing":"20 cm entre linhas × 10 cm entre covas","potentialYield":"30 a 45 Toneladas / ha","packaging":"Latas herméticas de 50g, 100g e 500g"}'::JSONB),
      ('horticola-brocolos-calabrese', 'Brócolos / Brócolis de Cabeça & Ramoso (Calabrese)', 'horticolas', 'Hortícolas', 'Cabeça central densa verde-azulada e emissão de rebentos laterais', 'Planta de porte médio e folhas largas que protegem a inflorescência central compacta. Após a colheita da cabeça principal, continua a produzir múltiplos rebentos laterais tenros para colheitas sucessivas.', 'https://images.unsplash.com/photo-1459411621453-7b03977f4bfc?auto=format&fit=crop&w=800&q=80', FALSE, FALSE, 'folhosas', 'Rebentos Laterais', NULL, NULL, 'available', '["Calabrese Natalino","Early Green","Green Sprouting"]'::JSONB, '{"cycleDays":"65 - 80 dias após transplante","seedRatePerHa":"300g a 400g / hectare em alfobre","recommendedSpacing":"60 cm entre linhas × 40 cm entre plantas","potentialYield":"15 a 22 Toneladas / ha","packaging":"Envelopes de 10g, 50g e 100g"}'::JSONB),
      ('horticola-couve-chinesa', 'Couve Chinesa / Pak Choi / Pe-tsai (Michihili)', 'horticolas', 'Hortícolas', 'Cabeça cilíndrica e alongada com folhas tenras e nervuras brancas', 'Hortaliça de crescimento muito rápido e formato cilíndrico compacto. As folhas internas são amarelo-esbranquiçadas e extremamente crocantes, ideais para saladas frescas, refogados e ensopados.', 'https://images.unsplash.com/photo-1594282486552-05b4d80fbb9f?auto=format&fit=crop&w=800&q=80', FALSE, FALSE, 'folhosas', 'Ciclo Precoce', NULL, NULL, 'available', '["Michihili","Granat","Pak Choi Canton"]'::JSONB, '{"cycleDays":"50 - 65 dias","seedRatePerHa":"1.0 a 1.5 kg / hectare","recommendedSpacing":"40 cm entre linhas × 30 cm entre plantas","potentialYield":"25 a 35 Toneladas / ha","packaging":"Envelopes de 10g, 50g e 100g"}'::JSONB),
      ('horticola-couve-tronchuda', 'Couve Tronchuda Portuguesa / Couve Galega', 'horticolas', 'Hortícolas', 'Folhas largas onduladas e carnudas com colheita sucessiva', 'Couve tradicional rústica com folhas amplas de cor verde vibrante e nervuras centrais brancas e carnudas. Planta muito resistente que permite colher as folhas exteriores periodicamente enquanto o caule continua a emitir nova folhagem.', 'https://images.unsplash.com/photo-1524179091875-bf99a9a6fa97?auto=format&fit=crop&w=800&q=80', TRUE, FALSE, 'folhosas', 'Colheita Prolongada', NULL, NULL, 'available', '["Tronchuda Portuguesa","Couve Galega de Folhas","Couve Penca"]'::JSONB, '{"cycleDays":"70 - 90 dias (colheita contínua por até 6 meses)","seedRatePerHa":"300g a 500g / ha em alfobre","recommendedSpacing":"60 cm entre linhas × 50 cm entre plantas","potentialYield":"30 a 50 Toneladas / ha acumuladas","packaging":"Envelopes de 10g, 50g, 100g e latas de 500g"}'::JSONB),
      ('horticola-couve-manteiga', 'Couve Manteiga da Geórgia (Folhas Verdes Escuras)', 'horticolas', 'Hortícolas', 'Folhas lisas, verde-escuras, macias e sem amargor', 'Uma das couves de folhas mais populares e consumidas. Não forma repolho fechado, mas sim uma copa vigorosa de folhas tenras verde-escuras, altamente nutritivas e de fácil digestão. Muito tolerante ao calor.', 'https://images.unsplash.com/photo-1576045057995-568f588f82fb?auto=format&fit=crop&w=800&q=80', TRUE, FALSE, 'folhosas', 'Mais Consumida', NULL, NULL, 'available', '["Manteiga da Geórgia","Vates Collard","Georgia Southern"]'::JSONB, '{"cycleDays":"60 - 75 dias (colheita semanal de folhas)","seedRatePerHa":"350g a 500g / ha","recommendedSpacing":"50 - 60 cm entre linhas × 40 cm entre plantas","potentialYield":"25 a 40 Toneladas / ha","packaging":"Envelopes de 10g, 50g e latas de 100g / 500g"}'::JSONB),
      ('horticola-couve-lombarda', 'Couve Lombarda / Repolho Crespo (Savoy Cabbage)', 'horticolas', 'Hortícolas', 'Cabeça arredondada volumosa de folhas rugosas verde-esmeralda', 'Couve de cabeça com folhas fortemente enrugadas e bolhosas, textura tenra e sabor mais suave e adocicado do que o repolho liso. Cabeças pesadas e compactas com miolo amarelo claro.', 'https://images.unsplash.com/photo-1550142411-1b012688d227?auto=format&fit=crop&w=800&q=80', FALSE, FALSE, 'folhosas', 'Textura Macia', NULL, NULL, 'available', '["Vertus Savoy","King of Savoy","Wirosa F1"]'::JSONB, '{"cycleDays":"85 - 105 dias após transplante","seedRatePerHa":"250g a 350g / ha em alfobre","recommendedSpacing":"60 cm entre linhas × 50 cm entre plantas","potentialYield":"30 a 45 Toneladas / ha","packaging":"Envelopes herméticos de 10g e 50g"}'::JSONB),
      ('horticola-melancia-crimson', 'Melancia Listrada (Crimson Sweet / Charleston)', 'horticolas', 'Hortícolas', 'Frutos grandes e ovalados com estrias escuras e polpa vermelha doce', 'Frutos de 10 a 15 kg com casca verde-clara e faixas verde-escuras. Polpa vermelho-brilhante, firme, muito açucarada (alto brix) e com sementes pequenas. Casca resistente ao transporte para mercados distantes.', 'https://images.unsplash.com/photo-1587049352847-4a222e784d38?auto=format&fit=crop&w=800&q=80', TRUE, FALSE, 'cucurbitaceas', 'Fruto Grande & Doce', NULL, NULL, 'available', '["Crimson Sweet","Charleston Grey","Jubilee"]'::JSONB, '{"cycleDays":"80 - 95 dias","seedRatePerHa":"1.5 a 2.5 kg / hectare (2 sementes por cova)","recommendedSpacing":"2.5 m entre linhas × 1.5 m entre covas","potentialYield":"35 a 60 Toneladas / ha","packaging":"Latas de 100g, 250g e 500g"}'::JSONB),
      ('horticola-melancia-sugar-baby', 'Melancia Escura / Sugar Baby (Black Diamond)', 'horticolas', 'Hortícolas', 'Frutos redondos compactos com casca verde-escura e polpa sumarenta', 'Variedade precoce de frutos esféricos de tamanho médio (4 a 7 kg), casca verde-escura profunda quase negra e polpa vermelha viva, muito sumarenta e adocicada. Ideal para venda rápida e consumo familiar.', 'https://images.unsplash.com/photo-1589984662646-e7b2e4962f18?auto=format&fit=crop&w=800&q=80', TRUE, FALSE, 'cucurbitaceas', 'Precoce & Compacta', NULL, NULL, 'available', '["Sugar Baby","Black Diamond","Early Sugar"]'::JSONB, '{"cycleDays":"75 - 85 dias","seedRatePerHa":"1.5 a 2.0 kg / hectare","recommendedSpacing":"2.0 m entre linhas × 1.0 a 1.2 m entre covas","potentialYield":"25 a 45 Toneladas / ha","packaging":"Envelopes de 50g e latas de 100g / 500g"}'::JSONB),
      ('horticola-nabo-globo-roxo', 'Nabo de Mesa / Nabo Globo Roxo (Purple Top Globe)', 'horticolas', 'Hortícolas', 'Raiz esférica bicolor (topo roxo e base branca) crocante e tenra', 'Raízes lisas e redondas com a parte superior exposta ao sol arroxeada e a base enterrada de cor branca pura. Polpa branca macia e suculenta de sabor suave. Folhas verdes também nutritivas e comestíveis.', 'https://images.unsplash.com/photo-1590779033100-9f60a05a013d?auto=format&fit=crop&w=800&q=80', FALSE, FALSE, 'raizes', 'Super Rápido (45d)', NULL, NULL, 'available', '["Purple Top White Globe","Tokyo Cross F1","Snowball"]'::JSONB, '{"cycleDays":"45 - 60 dias (um dos ciclos mais rápidos)","seedRatePerHa":"3.0 a 4.5 kg / ha em sementeira directa","recommendedSpacing":"25 cm entre linhas × 10 cm entre plantas após desbaste","potentialYield":"20 a 30 Toneladas / ha","packaging":"Envelopes de 20g, 100g e latas de 500g"}'::JSONB),
      ('horticola-pimento-verde', 'Pimento / Pimentão Doce Verde (California Wonder)', 'horticolas', 'Hortícolas', 'Frutos em bloco de 3 a 4 lóbulos com paredes espessas e aromáticas', 'Planta de caule ereto e folhas largas que fornecem boa proteção solar aos frutos. Produz pimentos volumosos e pesados, de formato cúbico, paredes grossas e resistentes a pancadas de transporte.', 'https://images.unsplash.com/photo-1563565375-f3fdfdbefa83?auto=format&fit=crop&w=800&q=80', TRUE, FALSE, 'frutos', 'Paredes Espessas', NULL, NULL, 'available', '["California Wonder 300","Yolo Wonder","Hercules F1"]'::JSONB, '{"cycleDays":"75 - 90 dias após transplante","seedRatePerHa":"200g a 300g / ha em alfobre","recommendedSpacing":"70 - 80 cm entre linhas × 40 - 50 cm entre plantas","potentialYield":"25 a 40 Toneladas / ha","packaging":"Envelopes de 10g, 50g e latas herméticas de 100g"}'::JSONB),
      ('horticola-pimenta-cayenne', 'Pimenta Longa / Malagueta / Piripiri (Cayenne Slim)', 'horticolas', 'Hortícolas', 'Frutos afilados alongados vermelho vivo de alta pungência e picância', 'Planta muito prolífica com grande carga de frutos afilados de 10 a 15 cm. Quando maduros adquirem um vermelho brilhante intenso, excelente aroma e alto teor de capsaicina. Ideal para venda fresca ou secagem para pó e molhos.', 'https://images.unsplash.com/photo-1588252303782-cb80119abd6d?auto=format&fit=crop&w=800&q=80', TRUE, FALSE, 'frutos', 'Picância Forte', NULL, NULL, 'available', '["Cayenne Long Slim","Malagueta Vermelha","Habanero / Piripiri"]'::JSONB, '{"cycleDays":"80 - 100 dias após transplante","seedRatePerHa":"150g a 250g / ha em alfobre","recommendedSpacing":"60 - 70 cm entre linhas × 40 cm entre plantas","potentialYield":"10 a 18 Toneladas / ha de frutos frescos","packaging":"Envelopes de 10g, 50g e 100g"}'::JSONB),
      ('horticola-quiabo-clemson', 'Quiabo / Okra Sem Espinhos (Clemson Spineless)', 'horticolas', 'Hortícolas', 'Vagens retas, verdes e tenras sem espinhos com colheita contínua', 'Planta arbustiva vigorosa que se desenvolve muito bem sob temperaturas elevadas em Moçambique. Produz vagens pentagonais retas de cor verde-esmeralda, sem espinhos nas pontas, mantendo-se macias e crocantes se colhidas regularmente.', 'https://images.unsplash.com/photo-1425543103986-22abb7d7e8d2?auto=format&fit=crop&w=800&q=80', TRUE, FALSE, 'frutos', 'Sem Espinhos', NULL, NULL, 'available', '["Clemson Spineless 80","Santa Cruz 47","Emerald Green"]'::JSONB, '{"cycleDays":"50 - 60 dias (colheita a cada 2 ou 3 dias)","seedRatePerHa":"6.0 a 8.0 kg / hectare em sementeira directa","recommendedSpacing":"80 cm entre linhas × 30 cm entre covas","potentialYield":"12 a 20 Toneladas / ha","packaging":"Envelopes de 50g, 100g e latas de 500g"}'::JSONB),
      ('horticola-repolho-redondo', 'Couve Repolho Redondo (Copenhagen / Gloria F1)', 'horticolas', 'Hortícolas', 'Cabeça esférica compacta, firme e pesada de excelente durabilidade', 'Variedade padrão de grande sucesso comercial na província de Nampula. Produz cabeças redondas e densas de 2 a 3.5 kg, com folhas externas verde-médio e interior compacto. Alta tolerância ao rachamento de campo e ao calor.', 'https://images.unsplash.com/photo-1594282486552-05b4d80fbb9f?auto=format&fit=crop&w=800&q=80', TRUE, FALSE, 'folhosas', 'Campeão de Vendas', NULL, NULL, 'available', '["Copenhagen Market","Gloria F1","Coração de Boi","Marcanta F1"]'::JSONB, '{"cycleDays":"75 - 95 dias após transplante","seedRatePerHa":"200g a 300g / ha em alfobre","recommendedSpacing":"50 - 60 cm entre linhas × 40 - 50 cm entre plantas","potentialYield":"40 a 65 Toneladas / ha","packaging":"Latas herméticas de 50g, 100g e 500g"}'::JSONB),
      ('horticola-tomate-roma-vf', 'Tomate Saladete Determinado (Roma VF / Chucha)', 'horticolas', 'Hortícolas', 'Frutos ovalados e alongados com polpa grossa e resistente ao transporte', 'Planta de crescimento determinado, com maturação concentrada. Produz tomates firmes em formato de pera/chucha, de cor vermelha intensa, pouca água livre e polpa espessa. Resistente a Fusarium e Verticillium.', 'https://images.unsplash.com/photo-1592924357228-91a4daadcfea?auto=format&fit=crop&w=800&q=80', TRUE, FALSE, 'frutos', 'Polpa Espessa', NULL, NULL, 'available', '["Roma VF","Chucha Saladete","San Marzano"]'::JSONB, '{"cycleDays":"70 - 85 dias após transplante","seedRatePerHa":"150g a 200g / ha em viveiro protegido","recommendedSpacing":"80 - 100 cm entre linhas × 40 cm entre plantas","potentialYield":"40 a 60 Toneladas / ha","packaging":"Latas herméticas de 50g, 100g e 500g"}'::JSONB),
      ('horticola-tomate-rio-grande', 'Tomate Redondo / Saladete (Rio Grande / Cal J)', 'horticolas', 'Hortícolas', 'Planta rústica e altamente produtiva com frutos firmes e vermelhos', 'Um dos cultivares mais plantados em Moçambique devido à sua rusticidade e adaptação a solos quentes. Frutos em bloco ovalado uniforme de 90 a 120g, com alta tolerância a pragas e excelente pós-colheita.', 'https://images.unsplash.com/photo-1546094096-0df4bcaaa337?auto=format&fit=crop&w=800&q=80', TRUE, FALSE, 'frutos', 'Muito Rústico', NULL, NULL, 'available', '["Rio Grande","Cal J","Nema 1401 F1"]'::JSONB, '{"cycleDays":"75 - 85 dias após transplante","seedRatePerHa":"150g a 250g / ha em viveiro","recommendedSpacing":"80 cm entre linhas × 40 cm entre plantas","potentialYield":"45 a 70 Toneladas / ha","packaging":"Latas herméticas de 50g, 100g e 500g"}'::JSONB),
      ('horticola-tomate-cereja', 'Tomate Cereja Doce (Sweet Cherry / Mini Tomate)', 'horticolas', 'Hortícolas', 'Cachos abundantes com pequenos frutos muito doces e brilhantes', 'Planta indeterminada vigorosa que produz cachos longos e carregados de mini tomates esféricos de 15 a 25g. Apresenta elevado teor de açúcar (brix alto), casca firme e resistente ao rachamento, com alto valor comercial.', 'https://images.unsplash.com/photo-1561136594-7f68413baa99?auto=format&fit=crop&w=800&q=80', TRUE, FALSE, 'frutos', 'Alto Valor de Mercado', NULL, NULL, 'available', '["Sweet Cherry","Cherry Roma","Gardener’s Delight"]'::JSONB, '{"cycleDays":"65 - 75 dias após transplante","seedRatePerHa":"120g a 180g / ha em viveiro","recommendedSpacing":"80 - 100 cm entre linhas × 50 cm entre plantas com tutoramento","potentialYield":"25 a 40 Toneladas / ha","packaging":"Envelopes herméticos de 5g, 10g e 50g"}'::JSONB),
      ('gergelim-oleaginosas', 'Gergelim & Sementes Oleaginosas', 'gergelim', 'Gergelim & Outras', 'Expanda a sua produção e garanta renda em dinheiro', 'Variedades comerciais de gergelim branco de alta pureza e teor de óleo, além de sementes de amendoim e soja recomendadas para o corredor de Nampula.', 'https://images.unsplash.com/photo-1508873696983-2df5293cb32f?auto=format&fit=crop&w=800&q=80', TRUE, FALSE, NULL, 'Cultura de Rendimento', NULL, NULL, 'available', '["Gergelim Branco Selecionado (Lindi White / Nicarágua)","Amendoim JL 24 / Nametil / CG7","Soja TGx 1904","Girassol"]'::JSONB, '{"cycleDays":"90 - 110 dias (Gergelim)","seedRatePerHa":"5 - 8 kg / ha (Gergelim) | 60 - 80 kg / ha (Amendoim)","recommendedSpacing":"50 cm entre linhas × 15 - 20 cm entre plantas","potentialYield":"800 a 1.500 kg / ha de gergelim exportação","packaging":"Embalagens de 1 kg, 5 kg e 25 kg"}'::JSONB),
      ('fertilizantes-linha-completa', 'Linha de Adubos & Fertilizantes NPK/Ureia', 'insumos', 'Fertilizantes', 'Nutrição equilibrada para arranque e enchimento', 'Adubos granulados de alta solubilidade e fácil aplicação para solos arenosos e franco-argilosos.', 'https://images.unsplash.com/photo-1628352081506-83c43123ed6d?auto=format&fit=crop&w=800&q=80', FALSE, FALSE, NULL, 'Essencial', NULL, NULL, 'available', '["NPK 12-24-12 (Adubo de Fundo)","Ureia 46% Nitrogénio (Cobertura)","NPK 10-20-10","Sulfato de Amónio"]'::JSONB, '{"cycleDays":"Aplicação no plantio e cobertura (3 a 5 semanas)","seedRatePerHa":"100 a 200 kg / ha de acordo com a análise de solo","recommendedSpacing":"Lateral à linha de semeadura","potentialYield":"Aumento de 40% a 100% no rendimento","packaging":"Sacos de 50 kg e fracionados de 5 kg / 10 kg / 25 kg"}'::JSONB),
      ('agroquimico-insecticida-ampligo-cipermetrina', 'Insecticidas de Amplo Espectro (Lagarta-do-Cartucho & Brocas)', 'agroquimicos', 'Agroquímicos', 'Ação rápida de choque e proteção residual para milho, feijão e hortícolas', 'Soluções fitossanitárias homologadas para combate eficaz contra a lagarta-do-cartucho (Spodoptera frugiperda), afídeos, mosca-branca e lagartas desfolhadoras.', 'https://images.unsplash.com/photo-1592417817098-8f3d6eb22500?auto=format&fit=crop&w=800&q=80', TRUE, FALSE, 'insecticidas', 'Alta Eficácia', NULL, NULL, 'available', '["Ampligo 150 ZC (Clorantraniliprole + Lambda)","Cipermetrina 200 EC","Lambda-Cialotrina 5% EC","Belt / Flubendiamida"]'::JSONB, '{"cycleDays":"Aplicar aos primeiros sinais da praga","seedRatePerHa":"150 ml a 300 ml / hectare (ou 15-20 ml por pulverizador de 16L)","recommendedSpacing":"Pulverização direcionada ao cartucho e folhas","potentialYield":"Evita perdas de até 70% na safra","packaging":"Frascos dosadores de 100 ml, 250 ml, 500 ml e 1 Litro"}'::JSONB),
      ('agroquimico-fungicida-mancozeb-ridomil', 'Fungicidas Preventivos e Sistémicos (Míldio, Oídio e Ferrugem)', 'agroquimicos', 'Agroquímicos', 'Proteção total da folhagem e frutos contra manchas e podridões', 'Fungicidas de contacto e sistémicos de comprovada eficácia para tomateiros, cebolas, batata e feijoeiro. Evita a queima das folhas e mantém a cultura verde e produtiva.', 'https://images.unsplash.com/photo-1574943320219-553eb213f72d?auto=format&fit=crop&w=800&q=80', FALSE, FALSE, 'fungicidas', 'Proteção Total', NULL, NULL, 'available', '["Mancozeb 80% WP (Dithane)","Ridomil Gold MZ (Mefenoxam + Mancozeb)","Oxicloreto de Cobre 50%","Score 250 EC (Difenoconazol)"]'::JSONB, '{"cycleDays":"Aplicações preventivas a cada 7 - 14 dias","seedRatePerHa":"1.5 a 2.5 kg / hectare (ou 40-50g por pulverizador de 16L)","recommendedSpacing":"Cobertura uniforme da face superior e inferior da folha","potentialYield":"Preserva 100% da integridade comercial da colheita","packaging":"Sacos e pacotes aluminizados de 100g, 500g e 1 kg"}'::JSONB),
      ('agroquimico-herbicidas-glifosato-atrazina', 'Herbicidas Pré e Pós-Emergentes (Limpeza de Machamba)', 'agroquimicos', 'Agroquímicos', 'Controlo seguro de capins e ervas de folha larga sem danificar o solo', 'Herbicidas formulados para dessecação rápida e desmatação pré-sementeira, além de seleções seguras pós-emergentes para campos de milho.', 'https://images.unsplash.com/photo-1500937386664-56d1dfef3854?auto=format&fit=crop&w=800&q=80', FALSE, FALSE, 'herbicidas', 'Rendimento', NULL, NULL, 'available', '["Glifosato 480 SL (Herbicida Total Sistémico)","Atrazina 500 SC (Seletivo para Milho)","Paraquat 200 SL (Dessecante de Contacto)","2,4-D Amina (Folha Larga)"]'::JSONB, '{"cycleDays":"Aplicação antes do plantio ou pós-emergência dirigida","seedRatePerHa":"2.0 a 4.0 Litros / hectare","recommendedSpacing":"Aplicação com bico leque em dias sem vento forte","potentialYield":"Reduz custos de monda manual em mais de 60%","packaging":"Galões de 1 Litro, 5 Litros e 20 Litros"}'::JSONB),
      ('agroquimico-tratamento-sementes-graos', 'Tratamento de Sementes & Conservação de Grãos (Pó de Celeiro)', 'agroquimicos', 'Agroquímicos', 'Proteja sementes no solo e grãos armazenados no celeiro contra carunchos', 'Inseticidas em pó de longa duração para proteger o milho e feijão colhido contra o gorgulho/caruncho (Prostephanus truncatus e Sitophilus), além de pó para tratamento pré-plantio.', 'https://images.unsplash.com/photo-1536304993881-ff6e9eefa2a6?auto=format&fit=crop&w=800&q=80', TRUE, FALSE, 'conservacao', 'Pós-Colheita', NULL, NULL, 'available', '["Actellic Super Dust (Pirimifos-metil + Permetrina)","Shumba Dust","Apron Star (Tratamento de Semente)","Celphos / Pastilhas de Fosfeto"]'::JSONB, '{"cycleDays":"Proteção garantida por 6 a 12 meses de armazenamento","seedRatePerHa":"50g de pó para cada saco de 50 kg de grão","recommendedSpacing":"Mistura homogénea com o grão seco e limpo","potentialYield":"Elimina perdas pós-colheita por ataque de insetos","packaging":"Sachets de 50g, 100g, 200g e baldes de 1 kg"}'::JSONB),
      ('equipamento-pulverizador-costal-manual', 'Pulverizador Costal Manual Reforçado 16L & 20L', 'equipamentos', 'Equipamentos', 'Tanque em polietileno resistente a UV com lança metálica e bicos ajustáveis', 'Equipamento essencial e ergonómico para a aplicação precisa de defensivos agrícolas e adubos foliares. Pressão constante, alças almofadadas e manutenção facilitada com peças sobressalentes disponíveis.', 'https://images.unsplash.com/photo-1589923188900-85dae523342b?auto=format&fit=crop&w=800&q=80', TRUE, FALSE, 'pulverizadores', 'Mais Vendido', NULL, NULL, 'available', '["Pulverizador Manual 16 Litros","Pulverizador Manual 20 Litros","Lança Telescópica de Latão 1.5m","Kit de Bicos (Leque, Cone Duplo, Espelho)"]'::JSONB, '{"cycleDays":"Uso contínuo durante todas as fases da cultura","seedRatePerHa":"Capacidade do reservatório: 16 Litros / 20 Litros","recommendedSpacing":"Pressão de trabalho: 0.2 a 0.4 MPa (2 a 4 bar)","potentialYield":"Rendimento de cobertura: 1 a 2 hectares / dia","packaging":"Caixa individual com conjunto de vedações e 3 bicos"}'::JSONB),
      ('equipamento-pulverizador-eletrico-bateria', 'Pulverizador Costal Elétrico a Bateria Recarregável (16L/20L)', 'equipamentos', 'Equipamentos', 'Sem esforço manual de bombeamento: pulverização constante e alta velocidade', 'Pulverizador elétrico equipado com bateria de lítio de longa duração (até 6 a 8 horas de trabalho contínuo). Regulador de pressão eletrónico e voltímetro de carga, ideal para grandes parcelas de machamba.', 'https://images.unsplash.com/photo-1592417817098-8f3d6eb22500?auto=format&fit=crop&w=800&q=80', TRUE, FALSE, 'pulverizadores', 'Alta Performance', NULL, NULL, 'available', '["Modelo 16L Bateria 12V 8Ah","Modelo 20L Bateria 12V 12Ah Dupla Função (Manual + Elétrico)"]'::JSONB, '{"cycleDays":"Autonomia de 6 a 8 horas por carga completa","seedRatePerHa":"Vazão regulável: 1.5 a 3.2 Litros / minuto","recommendedSpacing":"Pressão de até 0.5 MPa com jato contínuo","potentialYield":"Aumenta em 3x a velocidade de aplicação","packaging":"Completo com carregador bivolt, lança extensível e 4 bicos"}'::JSONB),
      ('equipamento-semeador-manual-matraca', 'Semeador & Adubador Manual de Precisão (Matraca)', 'equipamentos', 'Equipamentos', 'Semeie e adube milho e feijão de pé com rapidez e sem cansar as costas', 'Instrumento tradicional e robusto para sementeira direta sem necessidade de dobrar as costas. Regula a profundidade da cova e a quantidade de sementes por descarga, acelerando o plantio.', 'https://images.unsplash.com/photo-1574943320219-553eb213f72d?auto=format&fit=crop&w=800&q=80', FALSE, FALSE, 'semeadores', 'Inovação', NULL, NULL, 'available', '["Semeador Simples (Só Semente)","Semeador Duplo com Depósito de Adubo Conjugado","Bicos em Aço Inox Temperado"]'::JSONB, '{"cycleDays":"Utilizado no plantio direto e preparo de linha","seedRatePerHa":"Capacidade do reservatório: 3 a 5 kg de sementes","recommendedSpacing":"Profundidade regulável de 3.5 a 8.0 cm","potentialYield":"Permite semear 1 hectare em menos de 1 dia de trabalho","packaging":"Unidade individual pronta a usar com discos reguladores"}'::JSONB),
      ('equipamento-ferramentas-manuais-kit', 'Kit de Ferramentas Manuais Profissionais (Enxada, Catana & Ancinho)', 'equipamentos', 'Equipamentos', 'Aço forjado de alta durabilidade com cabos ergonómicos reforçados', 'Linha completa de ferramentas agrícolas essenciais para lavoura, sacha, roçagem e nivelamento de canteiros na machamba e no viveiro.', 'https://images.unsplash.com/photo-1589923188900-85dae523342b?auto=format&fit=crop&w=800&q=80', FALSE, FALSE, 'ferramentas', 'Durabilidade', NULL, NULL, 'available', '["Enxada Forjada 2.5 lb / 3.0 lb (Olho Redondo)","Catana Moçambicana 22\" e 24\" com Cabo de Madeira","Ancinho de 12 e 14 Dentes Reforçado","Pá de Bico e Pá Reta","Carrinho de Mão Agrícola 80L"]'::JSONB, '{"cycleDays":"Construção em aço carbono de alta têmpera","seedRatePerHa":"Apto para solos duros e com pedregulho","recommendedSpacing":"Manuseio confortável e equilibrado","potentialYield":"Vida útil prolongada de múltiplos anos","packaging":"Unidades avulsas ou conjuntos combinados"}'::JSONB)
    ON CONFLICT (id) DO NOTHING;

    INSERT INTO public.catalog_meta (key, initialized, updated_at)
    VALUES ('catalog', TRUE, NOW())
    ON CONFLICT (key) DO UPDATE SET initialized = TRUE, updated_at = NOW();
  END IF;
END $$;

-- Carga inicial idempotente dos 3 comunicados e destaques padrão
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.catalog_meta WHERE key = 'featured' AND initialized = TRUE
  ) THEN
    INSERT INTO public.featured_info (
      id, title, category, category_label, summary, highlight_style,
      action_type, is_active, badge_text, details, action_text,
      action_url_or_message, image_url, date_text, priority_order
    )
    VALUES
      ('info-sementes-campanha', 'Chegada de Sementes Certificadas (Matuba & Pan 53) para a Nova Campanha', 'sementes', 'Chegada de Sementes', 'Lotes frescos de sementes certificadas com taxa de germinação superior a 92%, adaptadas às condições de Ribaué e solos de Nampula. Disponíveis na loja de Namiconha.', 'amber', 'whatsapp', TRUE, '⭐ Destaque da Campanha', 'Variedades de alto rendimento testadas na região: Milho Matuba e Pan 53 com ciclo ajustado, excelente tolerância à seca e alta resistência a doenças foliares. Embalagens seladas com garantia de origem.', 'Reservar Lote no WhatsApp', 'Olá Raffa Aliados do Campo, gostaria de informações e reserva sobre as sementes certificadas em destaque (Matuba / Pan 53).', 'https://images.unsplash.com/photo-1551754655-cd27e38d2076?auto=format&fit=crop&w=800&q=80', 'Campanha Agrícola 2026 / 2027', 1),
      ('info-assistencia-tecnica', 'Assistência Técnica & Diagnóstico Gratuito na Machamba', 'comunicado', 'Apoio ao Produtor', 'A equipa da Raffa Aliados do Campo está disponível para visitas técnicas, análise rápida de solo, recomendação de adubação NPK e calibração de pulverizadores em Ribaué.', 'emerald', 'whatsapp', TRUE, '🤝 Parceria no Campo', 'Acompanhamos desde a preparação do terreno, cálculo da taxa de sementeira por hectare, épocas adequadas de adubação de cobertura com Ureia até ao controlo preventivo de pragas.', 'Falar com Agrónomo', 'Olá Raffa Aliados do Campo, gostaria de solicitar apoio técnico / visita agronómica para a minha machamba em Ribaué.', 'https://images.unsplash.com/photo-1592924357228-91a4daadcfea?auto=format&fit=crop&w=800&q=80', 'Atendimento Permanente', 2),
      ('info-alerta-lagarta', 'Alerta Fitossanitário: Prevenção & Maneio da Lagarta-do-Cartucho', 'alerta', 'Alerta Técnico', 'Orientações práticas para monitorar a sua lavoura de milho desde as primeiras semanas. Temos insecticidas específicos e pulverizadores costais calibrados em estoque.', 'red', 'quote', TRUE, '⚠️ Alerta Fitossanitário', 'A detecção precoce nos primeiros estágios vegetativos (V2 a V6) é vital para evitar perdas severas de rendimento. Aplique nas horas mais frescas com bico leque cónico regulado.', 'Pedir Defensivos & Equipamentos', 'Pulverizador e Defensivos para Lagarta do Cartucho', 'https://images.unsplash.com/photo-1589923188900-85dae523342b?auto=format&fit=crop&w=800&q=80', 'Alerta da Época', 3)
    ON CONFLICT (id) DO NOTHING;

    INSERT INTO public.catalog_meta (key, initialized, updated_at)
    VALUES ('featured', TRUE, NOW())
    ON CONFLICT (key) DO UPDATE SET initialized = TRUE, updated_at = NOW();
  END IF;
END $$;
