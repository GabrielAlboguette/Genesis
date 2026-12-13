-- =====================================================================
-- Gênesis: Ascension — Site do sistema
-- 001_schema.sql — tabelas, permissões (RLS) e rolagem segura
-- Rodar no SQL Editor do Neon, com Neon Auth e Data API habilitados.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. TABELAS
-- ---------------------------------------------------------------------

-- Quem é quem: um registro por usuário logado (id vem do Neon Auth)
CREATE TABLE IF NOT EXISTS perfis (
    user_id     text PRIMARY KEY,                 -- = auth.user_id()
    nome        text NOT NULL,
    papel       text NOT NULL DEFAULT 'jogador'
                CHECK (papel IN ('gm', 'jogador')),
    criado_em   timestamptz NOT NULL DEFAULT now()
);

-- Fichas: colunas para o que aparece em listas, JSONB para o resto
-- (atributos, perícias, PV, contadores de P.D., inventário...)
CREATE TABLE IF NOT EXISTS fichas (
    id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    dono_id         text NOT NULL REFERENCES perfis(user_id) ON DELETE CASCADE,
    nome_personagem text NOT NULL,
    raca            text,
    classe          text,
    cor             text,
    nivel           int  NOT NULL DEFAULT 1 CHECK (nivel BETWEEN 1 AND 30),
    dados           jsonb NOT NULL DEFAULT '{}'::jsonb,
    criado_em       timestamptz NOT NULL DEFAULT now(),
    atualizado_em   timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ix_fichas_dono ON fichas(dono_id);

-- Formato esperado de fichas.dados (exemplo):
-- {
--   "atributos":   { "FOR": 3, "DES": 2, "CON": 4, "INT": 1, "SAB": 2, "CAR": 3 },
--   "proficiencia": 2,
--   "pv":          { "atual": 30, "max": 30 },
--   "sanidade":    { "atual": 10, "max": 10 },
--   "pericias_proficientes": ["Forja", "Ciência"],
--   "pd_usados":   { "Fúria do Abismo": 1 },
--   "inventario":  [],
--   "anotacoes":   ""
-- }

-- Log de rolagens: só a função rolar() escreve aqui
CREATE TABLE IF NOT EXISTS rolagens (
    id           bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    ficha_id     uuid NOT NULL REFERENCES fichas(id) ON DELETE CASCADE,
    user_id      text NOT NULL,
    rotulo       text NOT NULL,          -- ex.: "Ataque — Lâmina do Juramento"
    expressao    text NOT NULL,          -- ex.: "1d20 + FOR(3) + PROF(2) + 1"
    dados        int[] NOT NULL,         -- cada dado que saiu
    modificador  int  NOT NULL,
    total        int  NOT NULL,
    criado_em    timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ix_rolagens_recentes ON rolagens(criado_em DESC);
CREATE INDEX IF NOT EXISTS ix_rolagens_ficha    ON rolagens(ficha_id);

-- Atualiza atualizado_em sozinho
CREATE OR REPLACE FUNCTION tg_set_atualizado_em() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
    NEW.atualizado_em := now();
    RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS trg_fichas_atualizado ON fichas;
CREATE TRIGGER trg_fichas_atualizado
    BEFORE UPDATE ON fichas
    FOR EACH ROW EXECUTE FUNCTION tg_set_atualizado_em();

-- ---------------------------------------------------------------------
-- 2. FUNÇÃO AUXILIAR: o usuário atual é GM?
-- SECURITY DEFINER para não cair em recursão no RLS de perfis.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION is_gm() RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
    SELECT EXISTS (
        SELECT 1 FROM perfis
        WHERE user_id = auth.user_id()::text AND papel = 'gm'
    );
$$;

-- ---------------------------------------------------------------------
-- 3. PERMISSÕES BASE (Data API usa o papel "authenticated")
-- ---------------------------------------------------------------------
GRANT USAGE ON SCHEMA public TO authenticated;

GRANT SELECT, INSERT          ON perfis   TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON fichas TO authenticated;
GRANT SELECT                  ON rolagens TO authenticated;   -- sem INSERT direto!

GRANT EXECUTE ON FUNCTION is_gm() TO authenticated;

-- Ninguém anônimo enxerga nada
REVOKE ALL ON perfis, fichas, rolagens FROM anonymous;

-- ---------------------------------------------------------------------
-- 4. ROW LEVEL SECURITY
-- ---------------------------------------------------------------------
ALTER TABLE perfis   ENABLE ROW LEVEL SECURITY;
ALTER TABLE fichas   ENABLE ROW LEVEL SECURITY;
ALTER TABLE rolagens ENABLE ROW LEVEL SECURITY;

-- PERFIS ---------------------------------------------------------------
DROP POLICY IF EXISTS perfis_ver ON perfis;
CREATE POLICY perfis_ver ON perfis FOR SELECT TO authenticated
    USING (user_id = auth.user_id()::text OR is_gm());

-- No primeiro login o jogador cria o próprio perfil, sempre como "jogador".
-- Virar GM só pelo SQL Editor (ver passo 6).
DROP POLICY IF EXISTS perfis_criar ON perfis;
CREATE POLICY perfis_criar ON perfis FOR INSERT TO authenticated
    WITH CHECK (user_id = auth.user_id()::text AND papel = 'jogador');

-- FICHAS ---------------------------------------------------------------
DROP POLICY IF EXISTS fichas_ver ON fichas;
CREATE POLICY fichas_ver ON fichas FOR SELECT TO authenticated
    USING (dono_id = auth.user_id()::text OR is_gm());

DROP POLICY IF EXISTS fichas_criar ON fichas;
CREATE POLICY fichas_criar ON fichas FOR INSERT TO authenticated
    WITH CHECK (dono_id = auth.user_id()::text OR is_gm());

DROP POLICY IF EXISTS fichas_editar ON fichas;
CREATE POLICY fichas_editar ON fichas FOR UPDATE TO authenticated
    USING      (dono_id = auth.user_id()::text OR is_gm())
    WITH CHECK (dono_id = auth.user_id()::text OR is_gm());

DROP POLICY IF EXISTS fichas_apagar ON fichas;
CREATE POLICY fichas_apagar ON fichas FOR DELETE TO authenticated
    USING (is_gm());

-- ROLAGENS -------------------------------------------------------------
DROP POLICY IF EXISTS rolagens_ver ON rolagens;
CREATE POLICY rolagens_ver ON rolagens FOR SELECT TO authenticated
    USING (user_id = auth.user_id()::text OR is_gm());

-- ---------------------------------------------------------------------
-- 5. ROLAGEM SEGURA — o dado é sorteado AQUI, nunca no navegador
--
-- Regra do Gênesis: 1d20 + valor puro do atributo (+ Proficiência se
-- proficiente). Também serve para dano: p_qtd=2, p_lados=6 → 2d6.
--
-- Chamada pela Data API: POST /rpc/rolar
--   { "p_ficha_id": "...", "p_rotulo": "Teste de Forja",
--     "p_qtd": 1, "p_lados": 20, "p_atributo": "FOR",
--     "p_proficiente": true, "p_bonus": 0 }
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION rolar(
    p_ficha_id    uuid,
    p_rotulo      text,
    p_qtd         int     DEFAULT 1,
    p_lados       int     DEFAULT 20,
    p_atributo    text    DEFAULT NULL,   -- 'FOR','DES','CON','INT','SAB','CAR' ou NULL
    p_proficiente boolean DEFAULT false,
    p_bonus       int     DEFAULT 0        -- bônus situacional, aparece no log do GM
) RETURNS rolagens
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_ficha  fichas;
    v_uid    text := auth.user_id()::text;
    v_dados  int[] := '{}';
    v_attr   int := 0;
    v_prof   int := 0;
    v_mod    int;
    v_expr   text;
    v_linha  rolagens;
    i        int;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Não autenticado';
    END IF;

    SELECT * INTO v_ficha FROM fichas WHERE id = p_ficha_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Ficha não encontrada';
    END IF;
    IF v_ficha.dono_id <> v_uid AND NOT is_gm() THEN
        RAISE EXCEPTION 'Essa ficha não é sua';
    END IF;

    IF p_qtd NOT BETWEEN 1 AND 20 THEN
        RAISE EXCEPTION 'Quantidade de dados inválida (1 a 20)';
    END IF;
    IF p_lados NOT IN (2, 4, 6, 8, 10, 12, 20, 100) THEN
        RAISE EXCEPTION 'Dado inválido: d%', p_lados;
    END IF;
    IF p_bonus NOT BETWEEN -20 AND 20 THEN
        RAISE EXCEPTION 'Bônus fora do limite (-20 a 20)';
    END IF;

    -- Valores vêm da ficha salva, não do navegador
    IF p_atributo IS NOT NULL THEN
        IF p_atributo NOT IN ('FOR','DES','CON','INT','SAB','CAR') THEN
            RAISE EXCEPTION 'Atributo inválido: %', p_atributo;
        END IF;
        v_attr := COALESCE((v_ficha.dados -> 'atributos' ->> p_atributo)::int, 0);
    END IF;
    IF p_proficiente THEN
        v_prof := COALESCE((v_ficha.dados ->> 'proficiencia')::int, 0);
    END IF;

    FOR i IN 1..p_qtd LOOP
        v_dados := v_dados || (1 + floor(random() * p_lados))::int;
    END LOOP;

    v_mod  := v_attr + v_prof + p_bonus;
    v_expr := format('%sd%s', p_qtd, p_lados)
           || CASE WHEN p_atributo IS NOT NULL THEN format(' + %s(%s)', p_atributo, v_attr) ELSE '' END
           || CASE WHEN p_proficiente THEN format(' + PROF(%s)', v_prof) ELSE '' END
           || CASE WHEN p_bonus <> 0 THEN format(' %s %s',
                    CASE WHEN p_bonus > 0 THEN '+' ELSE '-' END, abs(p_bonus)) ELSE '' END;

    INSERT INTO rolagens (ficha_id, user_id, rotulo, expressao, dados, modificador, total)
    VALUES (p_ficha_id, v_uid, left(p_rotulo, 120), v_expr, v_dados, v_mod,
            (SELECT sum(d) FROM unnest(v_dados) d)::int + v_mod)
    RETURNING * INTO v_linha;

    RETURN v_linha;
END $$;

REVOKE ALL ON FUNCTION rolar(uuid, text, int, int, text, boolean, int) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION rolar(uuid, text, int, int, text, boolean, int) TO authenticated;

-- ---------------------------------------------------------------------
-- 6. VIRAR GM (rodar UMA vez, depois de fazer seu primeiro login no site
--    ou de criar seu usuário no painel do Neon Auth)
-- ---------------------------------------------------------------------
-- INSERT INTO perfis (user_id, nome, papel)
-- VALUES ('<SEU_USER_ID_DO_NEON_AUTH>', 'Alba', 'gm')
-- ON CONFLICT (user_id) DO UPDATE SET papel = 'gm';
