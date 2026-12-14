-- =====================================================================
-- Gênesis: Ascension — Site do sistema
-- 008_campanha.sql — diário da campanha, quests e lore liberada aos poucos.
-- Jogadores só leem o que o Mestre revelou (visivel = true).
-- =====================================================================

CREATE TABLE IF NOT EXISTS campanha (
    id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tipo           text NOT NULL CHECK (tipo IN ('sessao', 'quest', 'lore', 'nota')),
    titulo         text NOT NULL DEFAULT '',
    conteudo       text NOT NULL DEFAULT '',
    visivel        boolean NOT NULL DEFAULT false,
    status         text,          -- quests: ativa | concluida | falhou
    data_sessao    date,          -- sessões
    criado_em      timestamptz NOT NULL DEFAULT now(),
    atualizado_em  timestamptz NOT NULL DEFAULT now()
);

DROP TRIGGER IF EXISTS trg_campanha_atualizado ON campanha;
CREATE TRIGGER trg_campanha_atualizado BEFORE UPDATE ON campanha
    FOR EACH ROW EXECUTE FUNCTION tg_set_atualizado_em();

ALTER TABLE campanha ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE, DELETE ON campanha TO authenticated;
REVOKE ALL ON campanha FROM anonymous;

DROP POLICY IF EXISTS campanha_ver ON campanha;
CREATE POLICY campanha_ver ON campanha FOR SELECT TO authenticated
    USING ((visivel AND tipo <> 'nota') OR is_gm());

DROP POLICY IF EXISTS campanha_gm ON campanha;
CREATE POLICY campanha_gm ON campanha FOR ALL TO authenticated
    USING (is_gm()) WITH CHECK (is_gm());
