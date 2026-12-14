-- =====================================================================
-- Gênesis: Ascension — Site do sistema
-- 009_discord.sql — configurações do Mestre (ex.: webhook do Discord)
-- =====================================================================

CREATE TABLE IF NOT EXISTS configuracoes (
    chave  text PRIMARY KEY,
    valor  text NOT NULL DEFAULT ''
);

ALTER TABLE configuracoes ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE, DELETE ON configuracoes TO authenticated;
REVOKE ALL ON configuracoes FROM anonymous;
DROP POLICY IF EXISTS configuracoes_gm ON configuracoes;
CREATE POLICY configuracoes_gm ON configuracoes FOR ALL TO authenticated USING (is_gm()) WITH CHECK (is_gm());

-- Os jogadores precisam do link do webhook para mandar as próprias rolagens ao canal
CREATE OR REPLACE FUNCTION discord_webhook() RETURNS text
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
    SELECT NULLIF(valor, '') FROM configuracoes WHERE chave = 'discord_webhook';
$$;
REVOKE ALL ON FUNCTION discord_webhook() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION discord_webhook() TO authenticated;
