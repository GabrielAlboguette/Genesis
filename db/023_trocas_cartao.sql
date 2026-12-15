-- 023_trocas_cartao.sql
-- 1) Trocas entre jogadores: Korins ou itens do inventário de uma ficha para outra (mesma mesa)
-- 2) Cartão do personagem: página só de leitura, pública se o dono marcar "cartao_publico"

-- Personagens da mesma mesa (para escolher a quem dar). Dono da ficha ou GM.
CREATE OR REPLACE FUNCTION fichas_para_troca(p_ficha uuid)
RETURNS TABLE (id uuid, nome text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
    SELECT f.id, f.nome_personagem
    FROM fichas o
    JOIN fichas f ON f.id <> o.id AND f.mesa_id IS NOT DISTINCT FROM o.mesa_id
    WHERE o.id = p_ficha
      AND (o.dono_id = auth.user_id()::text OR is_gm())
    ORDER BY f.nome_personagem;
$$;
GRANT EXECUTE ON FUNCTION fichas_para_troca(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION transferir(
    p_de        uuid,
    p_para      uuid,
    p_korins    int     DEFAULT 0,
    p_item      int     DEFAULT NULL,   -- posição no inventário (0 = primeiro)
    p_item_nome text    DEFAULT NULL,   -- confere que é o item certo
    p_qtd       numeric DEFAULT 1
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    o       fichas;
    d       fichas;
    v_saldo int;
    v_inv   jsonb;
    v_dest  jsonb;
    v_it    jsonb;
    v_q     numeric;
    v_idx   int;
    v_partes text[] := '{}';
BEGIN
    SELECT * INTO o FROM fichas WHERE id = p_de FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Ficha não encontrada';
    END IF;
    IF o.dono_id <> auth.user_id()::text AND NOT is_gm() THEN
        RAISE EXCEPTION 'Essa ficha não é sua';
    END IF;
    IF p_para = p_de THEN
        RAISE EXCEPTION 'Escolha outro personagem';
    END IF;
    SELECT * INTO d FROM fichas WHERE id = p_para FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Personagem de destino não encontrado';
    END IF;
    IF d.mesa_id IS DISTINCT FROM o.mesa_id AND NOT is_gm() THEN
        RAISE EXCEPTION 'Só dá para trocar com personagens da sua mesa';
    END IF;

    -- Korins
    IF COALESCE(p_korins, 0) < 0 THEN
        RAISE EXCEPTION 'Valor inválido';
    END IF;
    IF COALESCE(p_korins, 0) > 0 THEN
        v_saldo := COALESCE((o.dados ->> 'korins')::int, 0);
        IF v_saldo < p_korins THEN
            RAISE EXCEPTION 'Korins insuficientes (você tem % ₭)', v_saldo;
        END IF;
        o.dados := jsonb_set(o.dados, '{korins}', to_jsonb(v_saldo - p_korins));
        d.dados := jsonb_set(d.dados, '{korins}', to_jsonb(COALESCE((d.dados ->> 'korins')::int, 0) + p_korins));
        v_partes := v_partes || (p_korins || ' ₭');
    END IF;

    -- Item
    IF p_item IS NOT NULL THEN
        v_inv := COALESCE(o.dados -> 'inventario', '[]'::jsonb);
        v_it := v_inv -> p_item;
        IF v_it IS NULL OR v_it ->> 'nome' IS DISTINCT FROM p_item_nome THEN
            RAISE EXCEPTION 'O inventário mudou. Recarregue a ficha e tente de novo.';
        END IF;
        v_q := COALESCE((v_it ->> 'quantidade')::numeric, 1);
        IF p_qtd IS NULL OR p_qtd <= 0 OR p_qtd > v_q THEN
            RAISE EXCEPTION 'Quantidade inválida (você tem %)', v_q;
        END IF;
        IF p_qtd = v_q THEN
            v_inv := v_inv - p_item;
        ELSE
            v_inv := jsonb_set(v_inv, ARRAY[p_item::text, 'quantidade'], to_jsonb(v_q - p_qtd));
        END IF;
        o.dados := jsonb_set(o.dados, '{inventario}', v_inv);

        -- no destino, junta com um item igual (mesmo nome, peso e descrição)
        v_dest := COALESCE(d.dados -> 'inventario', '[]'::jsonb);
        SELECT e.i - 1 INTO v_idx
        FROM jsonb_array_elements(v_dest) WITH ORDINALITY AS e(x, i)
        WHERE e.x ->> 'nome' = v_it ->> 'nome'
          AND (e.x ->> 'peso_unitario') IS NOT DISTINCT FROM (v_it ->> 'peso_unitario')
          AND (e.x ->> 'descricao') IS NOT DISTINCT FROM (v_it ->> 'descricao')
        LIMIT 1;
        IF v_idx IS NOT NULL THEN
            v_dest := jsonb_set(v_dest, ARRAY[v_idx::text, 'quantidade'],
                                to_jsonb(COALESCE((v_dest -> v_idx ->> 'quantidade')::numeric, 1) + p_qtd));
        ELSE
            v_dest := v_dest || jsonb_build_array(v_it || jsonb_build_object('quantidade', p_qtd));
        END IF;
        d.dados := jsonb_set(d.dados, '{inventario}', v_dest);
        v_partes := v_partes || (CASE WHEN p_qtd = 1 THEN '' ELSE trim(to_char(p_qtd, 'FM999999990.##')) || '× ' END || (v_it ->> 'nome'));
    END IF;

    IF cardinality(v_partes) = 0 THEN
        RAISE EXCEPTION 'Nada para dar';
    END IF;

    UPDATE fichas SET dados = o.dados WHERE id = o.id;
    UPDATE fichas SET dados = d.dados WHERE id = d.id;

    INSERT INTO mensagens (user_id, autor, tipo, texto, mesa_id)
    VALUES (auth.user_id()::text, 'Troca', 'sistema',
            '🤝 ' || o.nome_personagem || ' deu ' || array_to_string(v_partes, ' e ') || ' a ' || d.nome_personagem || '.',
            o.mesa_id);

    RETURN jsonb_build_object('de', o.nome_personagem, 'para', d.nome_personagem);
END $$;
REVOKE ALL ON FUNCTION transferir(uuid, uuid, int, int, text, numeric) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION transferir(uuid, uuid, int, int, text, numeric) TO authenticated;

-- Cartão do personagem: só os dados de apresentação.
-- Qualquer pessoa vê se o dono marcou "cartao_publico"; o dono e o GM veem sempre.
CREATE OR REPLACE FUNCTION cartao_personagem(p_id uuid) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
    SELECT jsonb_build_object(
        'id', f.id,
        'nome', f.nome_personagem,
        'raca', f.raca,
        'cor', f.cor,
        'nivel', f.nivel,
        'classe', f.classe,
        'classes', COALESCE(f.dados -> 'classes', '[]'::jsonb),
        'sub_raca', f.dados ->> 'sub_raca',
        'alias', f.dados ->> 'alias',
        'idade', f.dados ->> 'idade',
        'altura', f.dados ->> 'altura',
        'alinhamento', f.dados ->> 'alinhamento',
        'historia', f.dados ->> 'historia',
        'retrato', COALESCE((SELECT r.imagem FROM retratos r WHERE r.ficha_id = f.id), NULLIF(f.dados ->> 'retrato_url', '')),
        'emocao', (SELECT c.emocao FROM catalogo_cores c WHERE c.nome = f.cor),
        'publico', COALESCE((f.dados ->> 'cartao_publico')::boolean, false))
    FROM fichas f
    WHERE f.id = p_id
      AND (COALESCE((f.dados ->> 'cartao_publico')::boolean, false)
           OR f.dono_id = auth.user_id()::text
           OR is_gm());
$$;
GRANT EXECUTE ON FUNCTION cartao_personagem(uuid) TO anonymous, authenticated;
