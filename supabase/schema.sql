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
