-- =====================================================================
-- Gênesis: Ascension — Site do sistema
-- 006_rolagens_avancadas.sql — vantagem/desvantagem, bônus situacional,
-- rolagem secreta (só o GM vê) e registro do dado natural (crítico/falha).
-- =====================================================================

ALTER TABLE rolagens ADD COLUMN IF NOT EXISTS modo text NOT NULL DEFAULT 'normal'
    CHECK (modo IN ('normal', 'vantagem', 'desvantagem'));
ALTER TABLE rolagens ADD COLUMN IF NOT EXISTS secreta boolean NOT NULL DEFAULT false;
ALTER TABLE rolagens ADD COLUMN IF NOT EXISTS d20_natural int;   -- d20 que valeu (só em 1d20)

-- Rolagem secreta: nem quem rolou vê o resultado; só o GM
DROP POLICY IF EXISTS rolagens_ver ON rolagens;
CREATE POLICY rolagens_ver ON rolagens FOR SELECT TO authenticated
    USING ((user_id = auth.user_id()::text AND NOT secreta) OR is_gm());

-- Nova assinatura (a antiga sai para não haver ambiguidade na Data API)
DROP FUNCTION IF EXISTS rolar(uuid, text, int, int, text, boolean, int);

CREATE OR REPLACE FUNCTION rolar(
    p_ficha_id    uuid,
    p_rotulo      text,
    p_qtd         int     DEFAULT 1,
    p_lados       int     DEFAULT 20,
    p_atributo    text    DEFAULT NULL,
    p_proficiente boolean DEFAULT false,
    p_bonus       int     DEFAULT 0,
    p_modo        text    DEFAULT 'normal',   -- normal | vantagem | desvantagem (só em 1d20)
    p_secreta     boolean DEFAULT false
) RETURNS rolagens
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_ficha   fichas;
    v_uid     text := auth.user_id()::text;
    v_dados   int[] := '{}';
    v_attr    int := 0;
    v_prof    int := 0;
    v_mod     int;
    v_soma    int;
    v_natural int;
    v_modo    text := COALESCE(p_modo, 'normal');
    v_expr    text;
    v_linha   rolagens;
    a         int;
    b         int;
    i         int;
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
    IF v_modo NOT IN ('normal', 'vantagem', 'desvantagem') THEN
        RAISE EXCEPTION 'Modo inválido: %', v_modo;
    END IF;
    -- vantagem/desvantagem só fazem sentido em 1d20
    IF NOT (p_qtd = 1 AND p_lados = 20) THEN
        v_modo := 'normal';
    END IF;

    IF p_atributo IS NOT NULL THEN
        IF p_atributo NOT IN ('FOR','DES','CON','INT','SAB','CAR') THEN
            RAISE EXCEPTION 'Atributo inválido: %', p_atributo;
        END IF;
        v_attr := ficha_atributo_total(v_ficha.dados, p_atributo);
    END IF;
    IF p_proficiente THEN
        v_prof := ficha_proficiencia(v_ficha.nivel);
    END IF;

    IF v_modo = 'normal' THEN
        FOR i IN 1..p_qtd LOOP
            v_dados := v_dados || (1 + floor(random() * p_lados))::int;
        END LOOP;
        v_soma := (SELECT sum(d) FROM unnest(v_dados) d)::int;
        IF p_qtd = 1 AND p_lados = 20 THEN
            v_natural := v_dados[1];
        END IF;
    ELSE
        a := (1 + floor(random() * 20))::int;
        b := (1 + floor(random() * 20))::int;
        v_dados := ARRAY[a, b];
        v_natural := CASE WHEN v_modo = 'vantagem' THEN greatest(a, b) ELSE least(a, b) END;
        v_soma := v_natural;
    END IF;

    v_mod  := v_attr + v_prof + p_bonus;
    v_expr := format('%sd%s', p_qtd, p_lados)
           || CASE v_modo WHEN 'vantagem' THEN ' (vantagem)' WHEN 'desvantagem' THEN ' (desvantagem)' ELSE '' END
           || CASE WHEN p_atributo IS NOT NULL THEN format(' + %s(%s)', p_atributo, v_attr) ELSE '' END
           || CASE WHEN p_proficiente THEN format(' + PROF(%s)', v_prof) ELSE '' END
           || CASE WHEN p_bonus <> 0 THEN format(' %s %s', CASE WHEN p_bonus > 0 THEN '+' ELSE '-' END, abs(p_bonus)) ELSE '' END;

    INSERT INTO rolagens (ficha_id, user_id, rotulo, expressao, dados, modificador, total, modo, secreta, d20_natural)
    VALUES (p_ficha_id, v_uid, left(p_rotulo, 120), v_expr, v_dados, v_mod, v_soma + v_mod,
            v_modo, COALESCE(p_secreta, false), v_natural)
    RETURNING * INTO v_linha;

    -- Jogador que rola em segredo não recebe o resultado
    IF v_linha.secreta AND NOT is_gm() THEN
        v_linha.dados := '{}';
        v_linha.total := 0;
        v_linha.modificador := 0;
        v_linha.d20_natural := NULL;
        v_linha.expressao := 'rolagem secreta — só o Mestre vê o resultado';
    END IF;

    RETURN v_linha;
END $$;

REVOKE ALL ON FUNCTION rolar(uuid, text, int, int, text, boolean, int, text, boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION rolar(uuid, text, int, int, text, boolean, int, text, boolean) TO authenticated;
