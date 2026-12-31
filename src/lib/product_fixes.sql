-- ==========================================================
-- CoralSkin GT - Corrección de fichas
-- Supabase → SQL Editor. La tienda lee los nombres de esta tabla.
-- ==========================================================

-- prod-11 (Patrick Ta) es tamaño mini
UPDATE public.products
SET name      = 'Mini Major Headlines Double Take Crème & Powder Blush Duo',
    full_name = 'MINI MAJOR HEADLINES DOUBLE TAKE CREME & POWDER BLUSH DUO'
WHERE product_id = 'prod-11'
RETURNING product_id, name, full_name;

-- prod-30 (NYX): pendiente de confirmar en la caja si es Fat Oil o Lip IV.
