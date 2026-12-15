-- 022_condicoes_dano_tempo.sql
-- 1) Condições do combate na ficha do jogador
-- 2) GM aplica dano/cura direto do chat (em personagem ou NPC do combate)
-- 3) Passagem de tempo por mesa: Fome, Sede, Exaustão e o dia do mundo
-- Fome (2), Sede (4) e Exaustão (6) são barras que começam cheias e descem.

ALTER TABLE mesas ADD COLUMN IF NOT EXISTS dia int NOT NULL DEFAULT 1;

-- 1) Condições ativas de uma ficha (em qualquer combate ativo). Dono ou GM.
CREATE OR REPLACE FUNCTION condicoes_da_ficha(p_ficha uuid) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
    SELECT COALESCE(jsonb_agg(jsonb_build_object(
               'nome', c.nome,
               'rodadas', (p -> 'duracoes' ->> c.nome)::int,
               'combate', cb.nome)), '[]'::jsonb)
    FROM combates cb
    CROSS JOIN LATERAL jsonb_array_elements(cb.participantes) AS p
    CROSS JOIN LATERAL jsonb_array_elements_text(COALESCE(p -> 'condicoes', '[]'::jsonb)) AS c(nome)
    WHERE cb.ativo
      AND p ->> 'tipo' = 'ficha'
      AND p ->> 'ref_id' = p_ficha::text
      AND (is_gm() OR EXISTS (SELECT 1 FROM fichas f WHERE f.id = p_ficha AND f.dono_id = auth.user_id()::text));
$$;
GRANT EXECUTE ON FUNCTION condicoes_da_ficha(uuid) TO authenticated;

-- 2) Dano (valor > 0) ou cura (valor < 0) pelo GM. Alvo: participante de um combate ou uma ficha.
CREATE OR REPLACE FUNCTION gm_aplicar(
    p_valor          int,
    p_ficha_id       uuid DEFAULT NULL,
    p_combate_id     uuid DEFAULT NULL,
    p_participante   text DEFAULT NULL,
    p_rotulo         text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_cb      combates;
    v_part    jsonb;
    v_idx     int;
    v_nome    text;
    v_res     jsonb;
    v_hp      int;
    v_bar     int;
    v_max     int;
    v_abs     int := 0;
    v_oculto  boolean := false;
    v_mesa    uuid;
    v_txt     text;
BEGIN
    IF NOT is_gm() THEN
        RAISE EXCEPTION 'Só o Mestre aplica dano pelo chat';
    END IF;
    IF p_valor IS NULL OR p_valor = 0 OR abs(p_valor) > 100000 THEN
        RAISE EXCEPTION 'Valor inválido';
    END IF;

    IF p_combate_id IS NOT NULL AND p_participante IS NOT NULL THEN
        SELECT * INTO v_cb FROM combates WHERE id = p_combate_id FOR UPDATE;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Combate não encontrado';
        END IF;
        SELECT e.p, e.i - 1 INTO v_part, v_idx
        FROM jsonb_array_elements(v_cb.participantes) WITH ORDINALITY AS e(p, i)
        WHERE e.p ->> 'id' = p_participante;
        IF v_part IS NULL THEN
            RAISE EXCEPTION 'Esse alvo não está mais no combate';
        END IF;
        v_nome := v_part ->> 'nome';
        v_oculto := COALESCE((v_part ->> 'oculto')::boolean, false);
        v_mesa := v_cb.mesa_id;
        IF v_part ->> 'tipo' = 'ficha' THEN
            p_ficha_id := (v_part ->> 'ref_id')::uuid;
        ELSE
            v_hp  := COALESCE((v_part ->> 'hp')::int, 0);
            v_bar := COALESCE((v_part ->> 'barreira')::int, 0);
            v_max := (v_part ->> 'hp_max')::int;
            IF p_valor > 0 THEN
                v_abs := least(p_valor, greatest(v_bar, 0));
                v_bar := v_bar - v_abs;
                v_hp  := v_hp - (p_valor - v_abs);
            ELSE
                v_hp := least(v_hp - p_valor, COALESCE(v_max, v_hp - p_valor));
            END IF;
            UPDATE combates
            SET participantes = jsonb_set(participantes, ARRAY[v_idx::text],
                                          v_part || jsonb_build_object('hp', v_hp, 'barreira', v_bar))
            WHERE id = p_combate_id;
            v_res := jsonb_build_object('hp', v_hp, 'barreira', v_bar, 'absorvido', v_abs);
        END IF;
    END IF;

    IF v_res IS NULL AND p_ficha_id IS NOT NULL THEN
        v_res := ficha_aplicar_dano(p_ficha_id, p_valor);
        v_abs := COALESCE((v_res ->> 'absorvido')::int, 0);
        SELECT nome_personagem, COALESCE(v_mesa, mesa_id) INTO v_nome, v_mesa FROM fichas WHERE id = p_ficha_id;
    END IF;

    IF v_res IS NULL THEN
        RAISE EXCEPTION 'Escolha um alvo';
    END IF;

    v_txt := CASE WHEN p_valor > 0
                  THEN '💥 ' || p_valor || ' de dano em ' || COALESCE(v_nome, '?')
                       || CASE WHEN v_abs > 0 THEN ' (' || v_abs || ' na Barreira)' ELSE '' END
                  ELSE '💚 ' || (-p_valor) || ' de cura em ' || COALESCE(v_nome, '?') END
             || COALESCE(' · ' || NULLIF(left(p_rotulo, 120), ''), '');
    INSERT INTO mensagens (user_id, autor, tipo, texto, somente_gm, mesa_id)
    VALUES (auth.user_id()::text, 'Mestre', 'sistema', v_txt, v_oculto, v_mesa);
    RETURN v_res;
END $$;
REVOKE ALL ON FUNCTION gm_aplicar(int, uuid, uuid, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION gm_aplicar(int, uuid, uuid, text, text) TO authenticated;

-- 3) Passa um dia para as fichas de uma mesa (mesa nula = fichas sem mesa).
--    Fome e Sede descem 1; Exaustão desce 1 só para quem ficou sem dormir.
--    Fome zerada: 1d6 de dano ao acordar. Sede zerada: desmaia. Exaustão zerada: colapso.
CREATE OR REPLACE FUNCTION passar_dia(p_mesa uuid DEFAULT NULL, p_sem_dormir uuid[] DEFAULT '{}')
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_dia    int;
    f        record;
    v_fome   int;
    v_sede   int;
    v_ex     int;
    v_dano   int;
    v_linhas text[] := '{}';
    v_n      int := 0;
BEGIN
    IF NOT is_gm() THEN
        RAISE EXCEPTION 'Só o Mestre passa o tempo';
    END IF;
    IF p_mesa IS NOT NULL THEN
        UPDATE mesas SET dia = dia + 1 WHERE id = p_mesa RETURNING dia INTO v_dia;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Mesa não encontrada';
        END IF;
    ELSE
        INSERT INTO configuracoes (chave, valor) VALUES ('dia_sem_mesa', '2')
        ON CONFLICT (chave) DO UPDATE
            SET valor = (COALESCE(NULLIF(configuracoes.valor, '')::int, 1) + 1)::text
        RETURNING valor::int INTO v_dia;
    END IF;

    FOR f IN
        SELECT id, nome_personagem, dados FROM fichas
        WHERE mesa_id IS NOT DISTINCT FROM p_mesa
        ORDER BY nome_personagem
        FOR UPDATE
    LOOP
        v_fome := greatest(0, COALESCE((f.dados ->> 'fome')::int, 2) - 1);
        v_sede := greatest(0, COALESCE((f.dados ->> 'sede')::int, 4) - 1);
        v_ex   := COALESCE((f.dados ->> 'exaustao')::int, 6);
        IF f.id = ANY(COALESCE(p_sem_dormir, '{}')) THEN
            v_ex := greatest(0, v_ex - 1);
        END IF;
        v_dano := CASE WHEN v_fome = 0 THEN floor(random() * 6)::int + 1 ELSE 0 END;

        UPDATE fichas
        SET dados = dados || jsonb_build_object(
                'fome', v_fome, 'sede', v_sede, 'exaustao', v_ex,
                'hp_dano', COALESCE((dados ->> 'hp_dano')::int, 0) + v_dano)
        WHERE id = f.id;

        v_n := v_n + 1;
        v_linhas := v_linhas || (
            '• ' || f.nome_personagem || ': Fome ' || v_fome || '/2 · Sede ' || v_sede || '/4 · Exaustão ' || v_ex || '/6'
            || CASE WHEN v_dano > 0 THEN ' · faminto: ' || v_dano || ' de dano (1d6)' ELSE '' END
            || CASE WHEN v_sede = 0 THEN ' · desmaiou de sede' ELSE '' END
            || CASE WHEN v_ex = 0 THEN ' · colapso total' ELSE '' END);
    END LOOP;

    INSERT INTO mensagens (user_id, autor, tipo, texto, mesa_id)
    VALUES (auth.user_id()::text, 'Tempo', 'sistema',
            '🌅 Começa o dia ' || v_dia || '.'
            || CASE WHEN v_n > 0 THEN chr(10) || array_to_string(v_linhas, chr(10)) ELSE '' END,
            p_mesa);
    RETURN jsonb_build_object('dia', v_dia, 'fichas', v_n);
END $$;
REVOKE ALL ON FUNCTION passar_dia(uuid, uuid[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION passar_dia(uuid, uuid[]) TO authenticated;

-- Descanso longo completo também remove 1 nível de Exaustão (a barra sobe 1, até 6)
CREATE OR REPLACE FUNCTION descanso_longo(p_fichas uuid[], p_curar boolean DEFAULT false)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_n     integer;
    v_mesas uuid[];
BEGIN
    IF NOT is_gm() THEN
        RAISE EXCEPTION 'Só o Mestre pode dar descanso longo';
    END IF;
    UPDATE fichas SET dados =
        jsonb_set(
          jsonb_set(dados, '{pd_usados}', '{}'::jsonb),
          '{sanidade_perda}',
          to_jsonb(GREATEST(0, COALESCE((dados ->> 'sanidade_perda')::int, 0)
                               - COALESCE((dados ->> 'sanidade_vontade')::int, 0))))
        || jsonb_build_object('sanidade_vontade', 0,
                              'exaustao', LEAST(6, COALESCE((dados ->> 'exaustao')::int, 6) + 1))
        || CASE WHEN p_curar THEN jsonb_build_object('hp_dano', 0, 'barreira_dano', 0) ELSE '{}'::jsonb END
    WHERE id = ANY(p_fichas);
    GET DIAGNOSTICS v_n = ROW_COUNT;
    SELECT array_agg(DISTINCT mesa_id) INTO v_mesas FROM fichas WHERE id = ANY(p_fichas);
    IF v_n > 0 THEN
        INSERT INTO mensagens (user_id, autor, tipo, texto, mesa_id)
        SELECT auth.user_id()::text, 'Mestre', 'sistema',
               '🌙 Descanso longo: ' ||
               (SELECT string_agg(f.nome_personagem, ', ' ORDER BY f.nome_personagem)
                FROM fichas f WHERE f.id = ANY(p_fichas) AND f.mesa_id IS NOT DISTINCT FROM m.mesa)
               || '. P.D. recuperados, 1 nível de Exaustão a menos'
               || CASE WHEN p_curar THEN ', HP e Barreira restaurados.' ELSE '.' END,
               m.mesa
        FROM unnest(v_mesas) AS m(mesa);
    END IF;
    RETURN v_n;
END $$;
