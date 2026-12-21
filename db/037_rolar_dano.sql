-- Rolagem de dano a partir da ficha com expressão livre (ex.: 2d6+1d4+5).
-- Usada pelo botão "Rolar dano" das armas e pelos Adeptos Elementais nas magias
-- (p_rerrolar_1: cada dado que tirar 1 é rolado de novo uma vez).
-- Vai para a aba Rolagens e para o chat (gatilho tg_rolagens_chat), como as outras rolagens da ficha.
CREATE OR REPLACE FUNCTION rolar_dano(
    p_ficha_id   uuid,
    p_rotulo     text,
    p_expr       text,
    p_rerrolar_1 boolean DEFAULT false,
    p_secreta    boolean DEFAULT false
) RETURNS rolagens
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $function$
DECLARE
    v_uid      text := auth.user_id()::text;
    v_ficha    fichas;
    v_expr     text := lower(regexp_replace(COALESCE(p_expr, ''), '\s', '', 'g'));
    v_calc     text;
    v_detalhe  text;
    v_m        text[];
    v_qtd      int;
    v_lados    int;
    v_soma     bigint;
    v_val      int;
    v_txt      text[];
    v_todos    int[] := ARRAY[]::int[];
    v_total    bigint;
    v_natural  int;
    v_n_dados  int := 0;
    v_linha    rolagens;
    i          int;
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
    IF v_expr = '' OR length(v_expr) > 120 OR v_expr !~ '^[0-9d+\-*/()]+$'
       OR v_expr ~ '--' OR v_expr ~ '/\*' OR v_expr ~ '\*/' OR v_expr !~ 'd' THEN
        RAISE EXCEPTION 'Dano inválido. Use algo como 1d8, 2d6+3 ou 1d10+1d4';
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
        v_soma := 0;
        v_txt := ARRAY[]::text[];
        FOR i IN 1..v_qtd LOOP
            v_val := floor(random() * v_lados)::int + 1;
            IF COALESCE(p_rerrolar_1, false) AND v_val = 1 THEN
                v_val := floor(random() * v_lados)::int + 1;
                v_txt := v_txt || ('1→' || v_val);
            ELSE
                v_txt := v_txt || v_val::text;
            END IF;
            v_todos := v_todos || v_val;
            v_soma := v_soma + v_val;
        END LOOP;
        IF v_qtd = 1 AND v_lados = 20 AND v_natural IS NULL THEN
            v_natural := v_todos[array_length(v_todos, 1)];
        END IF;
        v_calc := regexp_replace(v_calc, '(\d*)d(\d+)', '(' || v_soma || ')');
        v_detalhe := regexp_replace(v_detalhe, '(\d*)d(\d+)',
            COALESCE(NULLIF(v_m[1], ''), '1') || 'D' || v_m[2] || '[' || array_to_string(v_txt, ',') || ']');
    END LOOP;
    v_detalhe := lower(v_detalhe);

    IF v_calc !~ '^[0-9+\-*/()]+$' THEN
        RAISE EXCEPTION 'Dano inválido';
    END IF;
    BEGIN
        EXECUTE 'SELECT (' || v_calc || ')::bigint' INTO v_total;
    EXCEPTION WHEN OTHERS THEN
        RAISE EXCEPTION 'Dano inválido (confira os parênteses e os sinais)';
    END;

    INSERT INTO rolagens (ficha_id, user_id, rotulo, expressao, dados, modificador, total, modo, secreta, d20_natural)
    VALUES (p_ficha_id, v_uid, left(COALESCE(p_rotulo, 'Dano'), 120), v_detalhe, v_todos,
            (v_total - (SELECT COALESCE(sum(x), 0) FROM unnest(v_todos) x))::int,
            LEAST(GREATEST(v_total, -2147483648), 2147483647)::int,
            'normal', COALESCE(p_secreta, false), v_natural)
    RETURNING * INTO v_linha;

    IF v_linha.secreta AND NOT is_gm() THEN
        v_linha.dados := '{}';
        v_linha.total := 0;
        v_linha.modificador := 0;
        v_linha.d20_natural := NULL;
        v_linha.expressao := 'rolagem secreta — só o Mestre vê o resultado';
    END IF;
    RETURN v_linha;
END $function$;

REVOKE ALL ON FUNCTION rolar_dano(uuid, text, text, boolean, boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION rolar_dano(uuid, text, text, boolean, boolean) TO authenticated;
