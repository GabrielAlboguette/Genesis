-- 021_lore_por_mesa.sql — Cada entrada da Campanha (lore, sessão, quest) pode ser liberada
-- só para algumas mesas. Lista vazia = todas as mesas.
ALTER TABLE campanha ADD COLUMN IF NOT EXISTS mesas uuid[] NOT NULL DEFAULT '{}';
DROP POLICY IF EXISTS campanha_ver ON campanha;
CREATE POLICY campanha_ver ON campanha FOR SELECT TO authenticated USING (
    (visivel AND tipo <> 'nota' AND (cardinality(mesas) = 0 OR mesas && minhas_mesas()))
    OR is_gm());
