-- ==========================================================
-- CoralSkin GT - Permisos solo para administradores
-- Supabase → SQL Editor → New Query → pegar todo → Run
--
-- ANTES DE EJECUTAR:
--   1. La tienda con el nuevo checkout (createOrder sin leer el pedido de
--      vuelta) debe estar publicada; si no, la web deja de guardar pedidos.
--   2. Cambia CORREO_ADMIN_1 por el correo con el que entras a #/admin.
--      Para más administradores, agrega otra línea. No subas los correos
--      reales al repositorio: es público.
--
-- Todo corre en una transacción: si algo falla, no cambia nada.
-- Se puede ejecutar más de una vez.
-- ==========================================================

BEGIN;

-- 1. Lista de administradores, en un esquema que la API no expone
CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon;
GRANT USAGE ON SCHEMA private TO authenticated;

CREATE TABLE IF NOT EXISTS private.admin_users (
  user_id    uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE private.admin_users ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.admin_users FROM PUBLIC, anon, authenticated;

DO $$
DECLARE
  correos text[] := ARRAY[
    'CORREO_ADMIN_1'
  ];
  correo text;
BEGIN
  FOREACH correo IN ARRAY correos LOOP
    INSERT INTO private.admin_users (user_id)
    SELECT id FROM auth.users WHERE lower(email) = lower(trim(correo))
    ON CONFLICT (user_id) DO NOTHING;

    IF NOT EXISTS (
      SELECT 1 FROM private.admin_users a
      JOIN auth.users u ON u.id = a.user_id
      WHERE lower(u.email) = lower(trim(correo))
    ) THEN
      RAISE EXCEPTION 'No existe un usuario con el correo "%". No se cambió nada.', correo;
    END IF;
  END LOOP;
END $$;

CREATE OR REPLACE FUNCTION private.is_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1 FROM private.admin_users WHERE user_id = (SELECT auth.uid())
  );
$$;
REVOKE ALL ON FUNCTION private.is_admin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.is_admin() TO authenticated;

-- 2. Quitar todas las políticas anteriores de las tres tablas y del bucket
DO $$
DECLARE
  p record;
BEGIN
  FOR p IN
    SELECT schemaname, tablename, policyname
    FROM pg_policies
    WHERE (schemaname = 'public' AND tablename IN ('products', 'orders', 'order_items'))
       OR (schemaname = 'storage' AND tablename = 'objects'
           AND concat(qual, ' ', with_check) LIKE '%product-images%')
  LOOP
    EXECUTE format('DROP POLICY %I ON %I.%I', p.policyname, p.schemaname, p.tablename);
  END LOOP;
END $$;

ALTER TABLE public.products    ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.orders      ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.order_items ENABLE ROW LEVEL SECURITY;

-- 3. Productos: todos leen, solo administradores escriben
CREATE POLICY "Productos: lectura publica"
  ON public.products FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY "Productos: admin inserta"
  ON public.products FOR INSERT TO authenticated
  WITH CHECK ((SELECT private.is_admin()));
CREATE POLICY "Productos: admin actualiza"
  ON public.products FOR UPDATE TO authenticated
  USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));
CREATE POLICY "Productos: admin elimina"
  ON public.products FOR DELETE TO authenticated
  USING ((SELECT private.is_admin()));

-- 4. Pedidos: cualquiera crea, solo administradores leen y actualizan
CREATE POLICY "Pedidos: crear desde la tienda"
  ON public.orders FOR INSERT TO anon, authenticated WITH CHECK (true);
CREATE POLICY "Pedidos: admin lee"
  ON public.orders FOR SELECT TO authenticated
  USING ((SELECT private.is_admin()));
CREATE POLICY "Pedidos: admin actualiza"
  ON public.orders FOR UPDATE TO authenticated
  USING ((SELECT private.is_admin())) WITH CHECK ((SELECT private.is_admin()));

CREATE POLICY "Items: crear desde la tienda"
  ON public.order_items FOR INSERT TO anon, authenticated WITH CHECK (true);
CREATE POLICY "Items: admin lee"
  ON public.order_items FOR SELECT TO authenticated
  USING ((SELECT private.is_admin()));

-- 5. Bucket product-images: todos ven, solo administradores escriben
CREATE POLICY "Imagenes: lectura publica"
  ON storage.objects FOR SELECT TO anon, authenticated
  USING (bucket_id = 'product-images');
CREATE POLICY "Imagenes: admin sube"
  ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'product-images' AND (SELECT private.is_admin()));
CREATE POLICY "Imagenes: admin actualiza"
  ON storage.objects FOR UPDATE TO authenticated
  USING (bucket_id = 'product-images' AND (SELECT private.is_admin()))
  WITH CHECK (bucket_id = 'product-images' AND (SELECT private.is_admin()));
CREATE POLICY "Imagenes: admin elimina"
  ON storage.objects FOR DELETE TO authenticated
  USING (bucket_id = 'product-images' AND (SELECT private.is_admin()));

COMMIT;

-- 6. Comprobación: deben salir exactamente 13 filas, con nombres que empiezan
--    por "Productos:", "Pedidos:", "Items:" o "Imagenes:". Cualquier otra
--    fila es una política vieja que hay que revisar.
SELECT tablename, policyname, cmd, roles
FROM pg_policies
WHERE (schemaname = 'public' AND tablename IN ('products', 'orders', 'order_items'))
   OR (schemaname = 'storage' AND tablename = 'objects')
ORDER BY tablename, policyname;
