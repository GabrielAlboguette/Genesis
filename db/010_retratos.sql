-- =====================================================================
-- Gênesis: Ascension — Site do sistema
-- 010_retratos.sql — retrato do personagem enviado pelo site.
-- O navegador reduz a imagem (~400 px, JPEG) antes de enviar; aqui fica o
-- "data URL" dela. Mesma regra das fichas: dono e GM.
-- =====================================================================

CREATE TABLE IF NOT EXISTS retratos (
    ficha_id       uuid PRIMARY KEY REFERENCES fichas(id) ON DELETE CASCADE,
    imagem         text NOT NULL CHECK (length(imagem) < 400000),
    atualizado_em  timestamptz NOT NULL DEFAULT now()
);

DROP TRIGGER IF EXISTS trg_retratos_atualizado ON retratos;
CREATE TRIGGER trg_retratos_atualizado BEFORE UPDATE ON retratos
    FOR EACH ROW EXECUTE FUNCTION tg_set_atualizado_em();

ALTER TABLE retratos ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE, DELETE ON retratos TO authenticated;
REVOKE ALL ON retratos FROM anonymous;

DROP POLICY IF EXISTS retratos_dono_ou_gm ON retratos;
CREATE POLICY retratos_dono_ou_gm ON retratos FOR ALL TO authenticated
    USING (EXISTS (SELECT 1 FROM fichas f WHERE f.id = ficha_id AND (f.dono_id = auth.user_id()::text OR is_gm())))
    WITH CHECK (EXISTS (SELECT 1 FROM fichas f WHERE f.id = ficha_id AND (f.dono_id = auth.user_id()::text OR is_gm())));
