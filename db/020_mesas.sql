-- 020_mesas.sql — Várias mesas no mesmo mundo.
-- Cada ficha pertence a uma mesa (escolhida pelo GM). Chat, rolagens e combate
-- ficam separados por mesa. O GM escolhe a "mesa atual" e tudo o que ele manda
-- (chat, rolagens de NPC, combate novo) vai para ela. Sem mesa = vale para todas.

CREATE TABLE IF NOT EXISTS mesas (
    id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nome       text NOT NULL CHECK (length(nome) BETWEEN 1 AND 60),
    criado_em  timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE mesas ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE, DELETE ON mesas TO authenticated;
REVOKE ALL ON mesas FROM anonymous;
DROP POLICY IF EXISTS mesas_ver ON mesas;
CREATE POLICY mesas_ver ON mesas FOR SELECT TO authenticated USING (true);
DROP POLICY IF EXISTS mesas_gm ON mesas;
CREATE POLICY mesas_gm ON mesas FOR ALL TO authenticated USING (is_gm()) WITH CHECK (is_gm());

ALTER TABLE perfis    ADD COLUMN IF NOT EXISTS mesa_atual uuid REFERENCES mesas(id) ON DELETE SET NULL;
ALTER TABLE fichas    ADD COLUMN IF NOT EXISTS mesa_id uuid REFERENCES mesas(id) ON DELETE SET NULL;
ALTER TABLE mensagens ADD COLUMN IF NOT EXISTS mesa_id uuid REFERENCES mesas(id) ON DELETE CASCADE;
ALTER TABLE rolagens  ADD COLUMN IF NOT EXISTS mesa_id uuid REFERENCES mesas(id) ON DELETE SET NULL;
ALTER TABLE combates  ADD COLUMN IF NOT EXISTS mesa_id uuid REFERENCES mesas(id) ON DELETE SET NULL;
CREATE INDEX IF NOT EXISTS ix_mensagens_mesa ON mensagens(mesa_id, id DESC);
CREATE INDEX IF NOT EXISTS ix_fichas_mesa ON fichas(mesa_id);

-- Mesa de um usuário: para o GM, a mesa atual; para o jogador, a mesa da ficha mais recente
CREATE OR REPLACE FUNCTION mesa_do_usuario(p_user text) RETURNS uuid
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
    SELECT CASE
        WHEN EXISTS (SELECT 1 FROM perfis p WHERE p.user_id = p_user AND p.papel = 'gm')
            THEN (SELECT p.mesa_atual FROM perfis p WHERE p.user_id = p_user)
        ELSE (SELECT f.mesa_id FROM fichas f
              WHERE f.dono_id = p_user AND f.mesa_id IS NOT NULL
              ORDER BY f.atualizado_em DESC LIMIT 1)
    END;
$$;

-- Mesas em que o jogador logado tem personagem
CREATE OR REPLACE FUNCTION minhas_mesas() RETURNS uuid[]
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
    SELECT COALESCE(array_agg(DISTINCT f.mesa_id), '{}')
    FROM fichas f WHERE f.dono_id = auth.user_id()::text AND f.mesa_id IS NOT NULL;
$$;
GRANT EXECUTE ON FUNCTION minhas_mesas() TO authenticated;

-- O GM troca a mesa atual (null = todas)
DROP FUNCTION IF EXISTS gm_mesa_atual(uuid);
CREATE FUNCTION gm_mesa_atual(p_mesa uuid) RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
    IF NOT is_gm() THEN
        RAISE EXCEPTION 'Só o Mestre escolhe a mesa';
    END IF;
    UPDATE perfis SET mesa_atual = p_mesa WHERE user_id = auth.user_id()::text;
    RETURN 1;
END $$;
REVOKE ALL ON FUNCTION gm_mesa_atual(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION gm_mesa_atual(uuid) TO authenticated;

-- Fichas: só o GM muda a mesa; ficha nova de jogador entra na mesa dele
CREATE OR REPLACE FUNCTION tg_fichas_mesa() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
    IF is_gm() THEN
        RETURN NEW;
    END IF;
    IF TG_OP = 'INSERT' THEN
        NEW.mesa_id := mesa_do_usuario(NEW.dono_id);
    ELSE
        NEW.mesa_id := OLD.mesa_id;
    END IF;
    RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS trg_fichas_mesa ON fichas;
CREATE TRIGGER trg_fichas_mesa BEFORE INSERT OR UPDATE ON fichas
    FOR EACH ROW EXECUTE FUNCTION tg_fichas_mesa();

-- Mensagens: a mesa vem da ficha, senão do usuário. Jogador não escolhe mesa.
CREATE OR REPLACE FUNCTION tg_mensagens_mesa() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_gm boolean := EXISTS (SELECT 1 FROM perfis p WHERE p.user_id = NEW.user_id AND p.papel = 'gm');
BEGIN
    IF NEW.mesa_id IS NOT NULL AND v_gm THEN
        RETURN NEW;
    END IF;
    NEW.mesa_id := NULL;
    IF NEW.ficha_id IS NOT NULL THEN
        SELECT f.mesa_id INTO NEW.mesa_id FROM fichas f WHERE f.id = NEW.ficha_id;
    END IF;
    IF NEW.mesa_id IS NULL THEN
        NEW.mesa_id := mesa_do_usuario(NEW.user_id);
    END IF;
    RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS trg_mensagens_mesa ON mensagens;
CREATE TRIGGER trg_mensagens_mesa BEFORE INSERT ON mensagens
    FOR EACH ROW EXECUTE FUNCTION tg_mensagens_mesa();

-- Jogador só vê o que é da mesa dele (ou de todas), além do que ele mesmo mandou ou recebeu
DROP POLICY IF EXISTS mensagens_ver ON mensagens;
CREATE POLICY mensagens_ver ON mensagens FOR SELECT TO authenticated USING (
    is_gm()
    OR (NOT somente_gm AND (
            user_id = auth.user_id()
         OR para_user_id = auth.user_id()
         OR (para_user_id IS NULL AND NOT para_gm
             AND (mesa_id IS NULL OR mesa_id = ANY(minhas_mesas()))))));

-- Rolagens: mesma regra
CREATE OR REPLACE FUNCTION tg_rolagens_mesa() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
    NEW.mesa_id := NULL;
    IF NEW.ficha_id IS NOT NULL THEN
        SELECT f.mesa_id INTO NEW.mesa_id FROM fichas f WHERE f.id = NEW.ficha_id;
    END IF;
    IF NEW.mesa_id IS NULL THEN
        NEW.mesa_id := mesa_do_usuario(NEW.user_id);
    END IF;
    RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS trg_rolagens_mesa ON rolagens;
CREATE TRIGGER trg_rolagens_mesa BEFORE INSERT ON rolagens
    FOR EACH ROW EXECUTE FUNCTION tg_rolagens_mesa();

-- Combate novo vai para a mesa atual do GM
CREATE OR REPLACE FUNCTION tg_combates_mesa() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
    IF NEW.mesa_id IS NULL THEN
        NEW.mesa_id := mesa_do_usuario(auth.user_id()::text);
    END IF;
    RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS trg_combates_mesa ON combates;
CREATE TRIGGER trg_combates_mesa BEFORE INSERT ON combates
    FOR EACH ROW EXECUTE FUNCTION tg_combates_mesa();

-- O jogador vê só o combate da mesa dele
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
      AND (c.mesa_id IS NULL OR c.mesa_id = ANY(minhas_mesas()))
    ORDER BY c.atualizado_em DESC
    LIMIT 1;
$$;

-- Descanso longo: o aviso vai para a mesa das fichas (se forem todas da mesma)
CREATE OR REPLACE FUNCTION descanso_longo(p_fichas uuid[], p_curar boolean DEFAULT false)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_n     integer;
    v_nomes text;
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
        || jsonb_build_object('sanidade_vontade', 0)
        || CASE WHEN p_curar THEN jsonb_build_object('hp_dano', 0, 'barreira_dano', 0) ELSE '{}'::jsonb END
    WHERE id = ANY(p_fichas);
    GET DIAGNOSTICS v_n = ROW_COUNT;
    SELECT string_agg(nome_personagem, ', ' ORDER BY nome_personagem),
           array_agg(DISTINCT mesa_id)
      INTO v_nomes, v_mesas
    FROM fichas WHERE id = ANY(p_fichas);
    IF v_n > 0 THEN
        -- uma mensagem por mesa envolvida (mesa nula = todas)
        INSERT INTO mensagens (user_id, autor, tipo, texto, mesa_id)
        SELECT auth.user_id()::text, 'Mestre', 'sistema',
               '🌙 Descanso longo: ' ||
               (SELECT string_agg(f.nome_personagem, ', ' ORDER BY f.nome_personagem)
                FROM fichas f WHERE f.id = ANY(p_fichas) AND f.mesa_id IS NOT DISTINCT FROM m.mesa)
               || '. P.D. recuperados'
               || CASE WHEN p_curar THEN ', HP e Barreira restaurados.' ELSE '.' END,
               m.mesa
        FROM unnest(v_mesas) AS m(mesa);
    END IF;
    RETURN v_n;
END $$;

-- Limpar rolagens: só as da mesa atual do GM (ou todas, se ele estiver em "todas as mesas")
CREATE OR REPLACE FUNCTION limpar_rolagens() RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_n    integer;
    v_mesa uuid;
BEGIN
    IF NOT is_gm() THEN
        RAISE EXCEPTION 'Só o Mestre pode limpar as rolagens';
    END IF;
    v_mesa := mesa_do_usuario(auth.user_id()::text);
    DELETE FROM mensagens WHERE tipo = 'rolagem' AND (v_mesa IS NULL OR mesa_id = v_mesa);
    GET DIAGNOSTICS v_n = ROW_COUNT;
    RETURN v_n;
END $$;
