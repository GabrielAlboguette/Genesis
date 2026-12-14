-- Gênesis: Ascension — 019_macros.sql
-- Macros do chat: atalhos de rolagem/mensagem de cada usuário (só o dono vê e edita).
CREATE TABLE IF NOT EXISTS macros (
    id        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id   text NOT NULL DEFAULT auth.user_id() REFERENCES perfis(user_id) ON DELETE CASCADE,
    nome      text NOT NULL CHECK (length(nome) BETWEEN 1 AND 40),
    comando   text NOT NULL CHECK (length(comando) BETWEEN 1 AND 300),
    ordem     int NOT NULL DEFAULT 0,
    criado_em timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ix_macros_user ON macros(user_id, ordem, id);
ALTER TABLE macros ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE, DELETE ON macros TO authenticated;
REVOKE ALL ON macros FROM anonymous;
DROP POLICY IF EXISTS macros_dono ON macros;
CREATE POLICY macros_dono ON macros FOR ALL TO authenticated
    USING (user_id = auth.user_id()) WITH CHECK (user_id = auth.user_id());
