-- =====================================================================
-- Gênesis: Ascension — Site do sistema
-- 007_combate_npcs.sql — NPCs/monstros (só o GM), combate com iniciativa
-- e rolagens de NPC.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. NPCs e monstros — só o GM vê e edita
--    dados: {hp, barreira, resistencia, iniciativa, atributos{FOR..CON},
--            ataques[{nome, acerto, dano}], habilidades, anotacoes}
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS npcs (
    id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nome           text NOT NULL,
    tipo           text NOT NULL DEFAULT 'npc' CHECK (tipo IN ('npc', 'monstro', 'chefe')),
    nivel          int  NOT NULL DEFAULT 1,
    dados          jsonb NOT NULL DEFAULT '{}'::jsonb,
    criado_em      timestamptz NOT NULL DEFAULT now(),
    atualizado_em  timestamptz NOT NULL DEFAULT now()
);

DROP TRIGGER IF EXISTS trg_npcs_atualizado ON npcs;
CREATE TRIGGER trg_npcs_atualizado BEFORE UPDATE ON npcs
    FOR EACH ROW EXECUTE FUNCTION tg_set_atualizado_em();

ALTER TABLE npcs ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE, DELETE ON npcs TO authenticated;
REVOKE ALL ON npcs FROM anonymous;
DROP POLICY IF EXISTS npcs_gm ON npcs;
CREATE POLICY npcs_gm ON npcs FOR ALL TO authenticated USING (is_gm()) WITH CHECK (is_gm());

-- ---------------------------------------------------------------------
-- 2. Combate — o GM controla; jogadores veem a ordem (sem HP dos NPCs)
--    participantes: [{id, tipo: ficha|npc, ref_id, nome, iniciativa,
--                     hp, hp_max, barreira, condicoes[], oculto}]
--    (o HP dos personagens fica na própria ficha: dados.hp_dano)
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS combates (
    id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nome           text NOT NULL DEFAULT 'Combate',
    ativo          boolean NOT NULL DEFAULT true,
    rodada         int NOT NULL DEFAULT 1,
    turno          int NOT NULL DEFAULT 0,
    participantes  jsonb NOT NULL DEFAULT '[]'::jsonb,
    criado_em      timestamptz NOT NULL DEFAULT now(),
    atualizado_em  timestamptz NOT NULL DEFAULT now()
);

DROP TRIGGER IF EXISTS trg_combates_atualizado ON combates;
CREATE TRIGGER trg_combates_atualizado BEFORE UPDATE ON combates
    FOR EACH ROW EXECUTE FUNCTION tg_set_atualizado_em();

ALTER TABLE combates ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE, DELETE ON combates TO authenticated;
REVOKE ALL ON combates FROM anonymous;
DROP POLICY IF EXISTS combates_gm ON combates;
CREATE POLICY combates_gm ON combates FOR ALL TO authenticated USING (is_gm()) WITH CHECK (is_gm());

-- Visão dos jogadores: só o combate ativo, sem HP de NPC e sem participantes ocultos
CREATE OR REPLACE FUNCTION combate_atual() RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
    SELECT jsonb_build_object(
        'id', c.id, 'nome', c.nome, 'rodada', c.rodada, 'turno', c.turno,
        'participantes', COALESCE((
            SELECT jsonb_agg(
                CASE WHEN p ->> 'tipo' = 'npc'
                     THEN (p - 'hp' - 'hp_max' - 'barreira') || jsonb_build_object(
                          'estado', CASE
                              WHEN (p ->> 'hp')::numeric <= 0 THEN 'caído'
                              WHEN (p ->> 'hp')::numeric <= (p ->> 'hp_max')::numeric / 2 THEN 'ferido'
                              ELSE 'de pé' END)
                     ELSE p END
                ORDER BY ord)
            FROM jsonb_array_elements(c.participantes) WITH ORDINALITY AS e(p, ord)
            WHERE NOT COALESCE((p ->> 'oculto')::boolean, false)
        ), '[]'::jsonb))
    FROM combates c
    WHERE c.ativo
    ORDER BY c.atualizado_em DESC
    LIMIT 1;
$$;
GRANT EXECUTE ON FUNCTION combate_atual() TO authenticated;

-- ---------------------------------------------------------------------
-- 3. Rolagens de NPC (o GM rola pelo NPC; jogadores não veem)
-- ---------------------------------------------------------------------
ALTER TABLE rolagens ALTER COLUMN ficha_id DROP NOT NULL;
ALTER TABLE rolagens ADD COLUMN IF NOT EXISTS npc_id uuid REFERENCES npcs(id) ON DELETE CASCADE;

CREATE OR REPLACE FUNCTION rolar_npc(
    p_npc_id   uuid,
    p_rotulo   text,
    p_qtd      int     DEFAULT 1,
    p_lados    int     DEFAULT 20,
    p_bonus    int     DEFAULT 0,
    p_modo     text    DEFAULT 'normal'
) RETURNS rolagens
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_uid     text := auth.user_id()::text;
    v_dados   int[] := '{}';
    v_soma    int;
    v_natural int;
    v_modo    text := COALESCE(p_modo, 'normal');
    v_linha   rolagens;
    a int; b int; i int;
BEGIN
    IF NOT is_gm() THEN
        RAISE EXCEPTION 'Só o Mestre rola por NPCs';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM npcs WHERE id = p_npc_id) THEN
        RAISE EXCEPTION 'NPC não encontrado';
    END IF;
    IF p_qtd NOT BETWEEN 1 AND 40 OR p_lados NOT IN (2, 4, 6, 8, 10, 12, 20, 100) THEN
        RAISE EXCEPTION 'Dados inválidos: %d%', p_qtd, p_lados;
    END IF;
    IF p_bonus NOT BETWEEN -100 AND 100 THEN
        RAISE EXCEPTION 'Bônus fora do limite';
    END IF;
    IF NOT (p_qtd = 1 AND p_lados = 20) OR v_modo NOT IN ('vantagem', 'desvantagem') THEN
        v_modo := 'normal';
    END IF;

    IF v_modo = 'normal' THEN
        FOR i IN 1..p_qtd LOOP
            v_dados := v_dados || (1 + floor(random() * p_lados))::int;
        END LOOP;
        v_soma := (SELECT sum(d) FROM unnest(v_dados) d)::int;
        IF p_qtd = 1 AND p_lados = 20 THEN v_natural := v_dados[1]; END IF;
    ELSE
        a := (1 + floor(random() * 20))::int;
        b := (1 + floor(random() * 20))::int;
        v_dados := ARRAY[a, b];
        v_natural := CASE WHEN v_modo = 'vantagem' THEN greatest(a, b) ELSE least(a, b) END;
        v_soma := v_natural;
    END IF;

    INSERT INTO rolagens (npc_id, user_id, rotulo, expressao, dados, modificador, total, modo, secreta, d20_natural)
    VALUES (p_npc_id, v_uid, left(p_rotulo, 120),
            format('%sd%s', p_qtd, p_lados)
              || CASE v_modo WHEN 'vantagem' THEN ' (vantagem)' WHEN 'desvantagem' THEN ' (desvantagem)' ELSE '' END
              || CASE WHEN p_bonus <> 0 THEN format(' %s %s', CASE WHEN p_bonus > 0 THEN '+' ELSE '-' END, abs(p_bonus)) ELSE '' END,
            v_dados, p_bonus, v_soma + p_bonus, v_modo, true, v_natural)
    RETURNING * INTO v_linha;
    RETURN v_linha;
END $$;

REVOKE ALL ON FUNCTION rolar_npc(uuid, text, int, int, int, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION rolar_npc(uuid, text, int, int, int, text) TO authenticated;

-- ---------------------------------------------------------------------
-- 4. Dano e cura em personagem, sem sobrescrever o resto da ficha
--    p_valor > 0 = dano (a Barreira absorve primeiro); p_valor < 0 = cura
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION ficha_aplicar_dano(p_ficha_id uuid, p_valor int) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_ficha     fichas;
    v_hp_dano   int;
    v_bar_dano  int;
    v_bar_max   int;
    v_absorvido int := 0;
BEGIN
    SELECT * INTO v_ficha FROM fichas WHERE id = p_ficha_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Ficha não encontrada';
    END IF;
    IF v_ficha.dono_id <> auth.user_id()::text AND NOT is_gm() THEN
        RAISE EXCEPTION 'Essa ficha não é sua';
    END IF;

    v_hp_dano  := COALESCE((v_ficha.dados ->> 'hp_dano')::int, 0);
    v_bar_dano := COALESCE((v_ficha.dados ->> 'barreira_dano')::int, 0);
    v_bar_max  := ficha_atributo_total(jsonb_build_object('equipamentos', v_ficha.dados -> 'equipamentos'), 'BARREIRA')
                  + COALESCE((v_ficha.dados ->> 'barreira_bonus')::int, 0);

    IF p_valor > 0 THEN
        v_absorvido := least(p_valor, greatest(v_bar_max - v_bar_dano, 0));
        v_bar_dano  := v_bar_dano + v_absorvido;
        v_hp_dano   := v_hp_dano + (p_valor - v_absorvido);
    ELSE
        v_hp_dano := greatest(0, v_hp_dano + p_valor);
    END IF;

    UPDATE fichas
    SET dados = dados || jsonb_build_object('hp_dano', v_hp_dano, 'barreira_dano', v_bar_dano)
    WHERE id = p_ficha_id;

    RETURN jsonb_build_object('hp_dano', v_hp_dano, 'barreira_dano', v_bar_dano, 'absorvido', v_absorvido);
END $$;

REVOKE ALL ON FUNCTION ficha_aplicar_dano(uuid, int) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION ficha_aplicar_dano(uuid, int) TO authenticated;
