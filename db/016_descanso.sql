-- =====================================================================
-- Gênesis: Ascension — 016_descanso.sql
-- P.D. só voltam no Descanso longo dado pelo Mestre.
-- Exceção: Vontade Arcana do Feiticeiro (nível 2+), que paga Sanidade
-- (6 × nível da magia) para recuperar 1 P.D.; essa Sanidade volta no descanso.
-- =====================================================================

-- Jogador não consegue "devolver" P.D. gastos (nem pela API).
CREATE OR REPLACE FUNCTION tg_fichas_pd_protegido() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_old        jsonb := COALESCE(OLD.dados -> 'pd_usados', '{}'::jsonb);
    v_new        jsonb := COALESCE(NEW.dados -> 'pd_usados', '{}'::jsonb);
    v_k          text;
    v_o          int;
    v_n          int;
    v_recup      int := 0;
    v_sv_old     int := COALESCE((OLD.dados ->> 'sanidade_vontade')::int, 0);
    v_sv_new     int := COALESCE((NEW.dados ->> 'sanidade_vontade')::int, 0);
    v_feiticeiro boolean;
    v_corrigido  jsonb;
BEGIN
    IF is_gm() THEN
        RETURN NEW;
    END IF;

    -- a Sanidade paga na Vontade Arcana só volta no descanso do Mestre
    IF v_sv_new < v_sv_old THEN
        NEW.dados := jsonb_set(NEW.dados, '{sanidade_vontade}', to_jsonb(v_sv_old));
        v_sv_new := v_sv_old;
    END IF;

    FOR v_k, v_o IN SELECT key, value::text::int FROM jsonb_each(v_old) LOOP
        v_n := COALESCE((v_new ->> v_k)::int, 0);
        IF v_n < v_o THEN
            v_recup := v_recup + (v_o - v_n);
        END IF;
    END LOOP;
    IF v_recup = 0 THEN
        RETURN NEW;
    END IF;

    v_feiticeiro := EXISTS (
        SELECT 1 FROM jsonb_array_elements(COALESCE(NEW.dados -> 'classes', '[]'::jsonb)) c
        WHERE c ->> 'classe' = 'Feiticeiro' AND COALESCE((c ->> 'nivel')::int, 0) >= 2);

    IF v_feiticeiro AND (v_sv_new - v_sv_old) >= 6 * v_recup THEN
        RETURN NEW;   -- Vontade Arcana paga
    END IF;

    -- senão, os P.D. continuam gastos
    v_corrigido := v_new;
    FOR v_k, v_o IN SELECT key, value::text::int FROM jsonb_each(v_old) LOOP
        v_n := COALESCE((v_new ->> v_k)::int, 0);
        IF v_n < v_o THEN
            v_corrigido := jsonb_set(v_corrigido, ARRAY[v_k], to_jsonb(v_o));
        END IF;
    END LOOP;
    NEW.dados := jsonb_set(NEW.dados, '{pd_usados}', v_corrigido);
    RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS trg_fichas_pd ON fichas;
CREATE TRIGGER trg_fichas_pd
    BEFORE UPDATE ON fichas
    FOR EACH ROW EXECUTE FUNCTION tg_fichas_pd_protegido();

-- Descanso longo (só o Mestre): zera os P.D., devolve a Sanidade da Vontade Arcana
-- e, se pedido, cura HP e Barreira. Avisa no chat.
CREATE OR REPLACE FUNCTION descanso_longo(p_fichas uuid[], p_curar boolean DEFAULT false) RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_n     integer;
    v_nomes text;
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
        || jsonb_build_object('sanidade_vontade', 0)
        || CASE WHEN p_curar THEN jsonb_build_object('hp_dano', 0, 'barreira_dano', 0) ELSE '{}'::jsonb END
    WHERE id = ANY(p_fichas);
    GET DIAGNOSTICS v_n = ROW_COUNT;

    SELECT string_agg(nome_personagem, ', ' ORDER BY nome_personagem) INTO v_nomes
    FROM fichas WHERE id = ANY(p_fichas);

    IF v_n > 0 THEN
        INSERT INTO mensagens (user_id, autor, tipo, texto)
        VALUES (auth.user_id()::text, 'Mestre', 'sistema',
                '🌙 Descanso longo: ' || v_nomes || '. P.D. recuperados'
                || CASE WHEN p_curar THEN ', HP e Barreira restaurados.' ELSE '.' END);
    END IF;
    RETURN v_n;
END $$;

REVOKE ALL ON FUNCTION descanso_longo(uuid[], boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION descanso_longo(uuid[], boolean) TO authenticated;
