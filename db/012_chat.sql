-- =====================================================================
-- Gênesis: Ascension — Site do sistema
-- 012_chat.sql — chat da mesa: conversa, sussurros, handouts do GM,
-- comando /r (rolagem livre sorteada no servidor) e as rolagens das
-- fichas aparecendo no chat.
-- =====================================================================

CREATE TABLE IF NOT EXISTS mensagens (
    id            bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id       text NOT NULL DEFAULT auth.user_id() REFERENCES perfis(user_id) ON DELETE CASCADE,
    ficha_id      uuid REFERENCES fichas(id) ON DELETE SET NULL,   -- falar "como" o personagem
    autor         text NOT NULL DEFAULT '',                        -- preenchido pelo servidor
    tipo          text NOT NULL DEFAULT 'texto' CHECK (tipo IN ('texto', 'rolagem', 'handout', 'sistema')),
    texto         text NOT NULL DEFAULT '' CHECK (length(texto) <= 4000),
    para_user_id  text REFERENCES perfis(user_id) ON DELETE CASCADE, -- sussurro do GM para um jogador
    para_nome     text,                                            -- preenchido pelo servidor
    para_gm       boolean NOT NULL DEFAULT false,                  -- sussurro para o Mestre
    somente_gm    boolean NOT NULL DEFAULT false,                  -- só o Mestre vê (rolagem secreta, NPC)
    rolagem       jsonb,
    imagem        text CHECK (imagem IS NULL OR length(imagem) < 900000),
    criado_em     timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ix_mensagens_id ON mensagens(id DESC);

ALTER TABLE mensagens ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT ON mensagens TO authenticated;
GRANT DELETE ON mensagens TO authenticated;
REVOKE ALL ON mensagens FROM anonymous;

DROP POLICY IF EXISTS mensagens_ver ON mensagens;
CREATE POLICY mensagens_ver ON mensagens FOR SELECT TO authenticated USING (
    is_gm()
    OR (NOT somente_gm AND (
            user_id = auth.user_id()
         OR para_user_id = auth.user_id()
         OR (para_user_id IS NULL AND NOT para_gm))));

-- Pelo site só se escreve texto (e handout, se for o Mestre).
-- Rolagens entram só pelo servidor (chat_rolar e as fichas).
DROP POLICY IF EXISTS mensagens_escrever ON mensagens;
CREATE POLICY mensagens_escrever ON mensagens FOR INSERT TO authenticated WITH CHECK (
    user_id = auth.user_id()
    AND rolagem IS NULL
    AND (tipo = 'texto' OR (tipo = 'handout' AND is_gm()))
    AND (para_user_id IS NULL OR is_gm())
    AND (NOT somente_gm OR is_gm()));

DROP POLICY IF EXISTS mensagens_apagar ON mensagens;
CREATE POLICY mensagens_apagar ON mensagens FOR DELETE TO authenticated USING (is_gm());

-- Quem fala: o nome do personagem (se a ficha for de quem escreve, ou se for o GM)
-- ou o nome do perfil. O cliente não consegue se passar por outra pessoa.
CREATE OR REPLACE FUNCTION tg_mensagens_autor() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_nome text;
BEGIN
    IF NEW.tipo IN ('texto', 'handout') OR NEW.autor = '' THEN
        v_nome := NULL;
        IF NEW.ficha_id IS NOT NULL THEN
            SELECT f.nome_personagem INTO v_nome FROM fichas f
            WHERE f.id = NEW.ficha_id
              AND (f.dono_id = NEW.user_id
                   OR EXISTS (SELECT 1 FROM perfis p WHERE p.user_id = NEW.user_id AND p.papel = 'gm'));
            IF v_nome IS NULL THEN
                NEW.ficha_id := NULL;
            END IF;
        END IF;
        IF v_nome IS NULL THEN
            SELECT p.nome INTO v_nome FROM perfis p WHERE p.user_id = NEW.user_id;
        END IF;
        NEW.autor := COALESCE(NULLIF(v_nome, ''), 'Alguém');
    END IF;
    IF NEW.para_user_id IS NOT NULL THEN
        SELECT p.nome INTO NEW.para_nome FROM perfis p WHERE p.user_id = NEW.para_user_id;
        NEW.para_gm := false;
    ELSE
        NEW.para_nome := NULL;
    END IF;
    NEW.criado_em := now();
    RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS trg_mensagens_autor ON mensagens;
CREATE TRIGGER trg_mensagens_autor
    BEFORE INSERT ON mensagens
    FOR EACH ROW EXECUTE FUNCTION tg_mensagens_autor();

-- /r — rolagem livre. Aceita dados (NdM), números, + - * / e parênteses.
-- Ex.: 1d20+5*4 · 2d6+3 · (1d8+2)*2 · d20
-- A divisão arredonda para baixo.
CREATE OR REPLACE FUNCTION chat_rolar(
    p_expr     text,
    p_rotulo   text DEFAULT NULL,
    p_ficha_id uuid DEFAULT NULL,
    p_para     text DEFAULT NULL,
    p_para_gm  boolean DEFAULT false
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_user     text := auth.user_id()::text;
    v_expr     text := lower(regexp_replace(COALESCE(p_expr, ''), '\s', '', 'g'));
    v_calc     text;
    v_detalhe  text;
    v_m        text[];
    v_qtd      int;
    v_lados    int;
    v_soma     bigint;
    v_vals     int[];
    v_total    bigint;
    v_natural  int;
    v_n_dados  int := 0;
    v_id       bigint;
    i          int;
BEGIN
    IF v_user IS NULL OR NOT EXISTS (SELECT 1 FROM perfis WHERE user_id = v_user) THEN
        RAISE EXCEPTION 'Entre na sua conta para rolar';
    END IF;
    IF p_para IS NOT NULL AND NOT is_gm() THEN
        RAISE EXCEPTION 'Só o Mestre sussurra para jogadores';
    END IF;
    IF v_expr = '' OR length(v_expr) > 120 OR v_expr !~ '^[0-9d+\-*/()]+$'
       OR v_expr ~ '--' OR v_expr ~ '/\*' OR v_expr ~ '\*/' THEN
        RAISE EXCEPTION 'Rolagem inválida. Exemplos: /r 1d20+5  ·  /r 2d6*2  ·  /r (1d8+2)*2';
    END IF;

    v_calc := v_expr;
    v_detalhe := v_expr;
    LOOP
        v_m := regexp_match(v_calc, '(\d*)d(\d+)');
        EXIT WHEN v_m IS NULL;
        v_qtd := COALESCE(NULLIF(v_m[1], ''), '1')::int;
        v_lados := v_m[2]::int;
        IF v_qtd < 1 OR v_qtd > 100 OR v_lados < 2 OR v_lados > 1000 THEN
            RAISE EXCEPTION 'Dados entre 1 e 100, com 2 a 1000 lados';
        END IF;
        v_n_dados := v_n_dados + v_qtd;
        IF v_n_dados > 200 THEN
            RAISE EXCEPTION 'Dados demais numa rolagem só';
        END IF;
        v_vals := ARRAY[]::int[];
        v_soma := 0;
        FOR i IN 1..v_qtd LOOP
            v_vals := v_vals || (floor(random() * v_lados)::int + 1);
            v_soma := v_soma + v_vals[i];
        END LOOP;
        IF v_qtd = 1 AND v_lados = 20 AND v_natural IS NULL THEN
            v_natural := v_vals[1];
        END IF;
        v_calc := regexp_replace(v_calc, '(\d*)d(\d+)', '(' || v_soma || ')');
        v_detalhe := regexp_replace(v_detalhe, '(\d*)d(\d+)',
            COALESCE(NULLIF(v_m[1], ''), '1') || 'D' || v_m[2] || '[' || array_to_string(v_vals, ',') || ']');
    END LOOP;
    v_detalhe := lower(v_detalhe);

    IF v_calc !~ '^[0-9+\-*/()]+$' THEN
        RAISE EXCEPTION 'Rolagem inválida';
    END IF;
    BEGIN
        EXECUTE 'SELECT (' || v_calc || ')::bigint' INTO v_total;
    EXCEPTION WHEN OTHERS THEN
        RAISE EXCEPTION 'Rolagem inválida (confira os parênteses e os sinais)';
    END;

    -- autor = '' → o gatilho preenche com o personagem ou o perfil
    INSERT INTO mensagens (user_id, ficha_id, autor, tipo, texto, para_user_id, para_gm, rolagem)
    VALUES (v_user, p_ficha_id, '', 'rolagem', COALESCE(left(p_rotulo, 200), ''), p_para,
            COALESCE(p_para_gm, false) AND p_para IS NULL,
            jsonb_build_object('expressao', v_expr, 'detalhe', v_detalhe, 'total', v_total, 'natural', v_natural))
    RETURNING id INTO v_id;

    RETURN (SELECT to_jsonb(m) FROM mensagens m WHERE m.id = v_id);
END $$;

REVOKE ALL ON FUNCTION chat_rolar(text, text, uuid, text, boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION chat_rolar(text, text, uuid, text, boolean) TO authenticated;

-- As rolagens das fichas e dos NPCs também aparecem no chat.
-- Secretas e de NPC: só o Mestre vê.
CREATE OR REPLACE FUNCTION tg_rolagens_chat() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_autor text;
BEGIN
    IF NEW.npc_id IS NOT NULL THEN
        SELECT nome INTO v_autor FROM npcs WHERE id = NEW.npc_id;
    ELSE
        SELECT nome_personagem INTO v_autor FROM fichas WHERE id = NEW.ficha_id;
    END IF;
    INSERT INTO mensagens (user_id, ficha_id, autor, tipo, texto, somente_gm, rolagem)
    VALUES (NEW.user_id, NEW.ficha_id, COALESCE(NULLIF(v_autor, ''), 'Alguém'), 'rolagem', NEW.rotulo,
            NEW.secreta OR NEW.npc_id IS NOT NULL,
            jsonb_build_object(
                'expressao', NEW.expressao,
                'detalhe', '[' || array_to_string(NEW.dados, ',') || ']'
                           || CASE WHEN NEW.modificador > 0 THEN '+' || NEW.modificador
                                   WHEN NEW.modificador < 0 THEN NEW.modificador::text ELSE '' END,
                'total', NEW.total,
                'natural', NEW.d20_natural,
                'modo', NEW.modo));
    RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS trg_rolagens_chat ON rolagens;
CREATE TRIGGER trg_rolagens_chat
    AFTER INSERT ON rolagens
    FOR EACH ROW EXECUTE FUNCTION tg_rolagens_chat();
