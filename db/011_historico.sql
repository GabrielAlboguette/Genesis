-- =====================================================================
-- Gênesis: Ascension — Site do sistema
-- 011_historico.sql — histórico de alterações das fichas (só o GM vê)
-- e "desfazer" (volta a ficha para como estava antes de uma alteração).
-- =====================================================================

CREATE TABLE IF NOT EXISTS fichas_historico (
    id        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    ficha_id  uuid NOT NULL REFERENCES fichas(id) ON DELETE CASCADE,
    user_id   text REFERENCES perfis(user_id) ON DELETE SET NULL,
    quando    timestamptz NOT NULL DEFAULT now(),
    mudancas  jsonb NOT NULL,      -- [{campo, de, para}]
    antes     jsonb NOT NULL       -- a ficha inteira antes da alteração (para desfazer)
);
CREATE INDEX IF NOT EXISTS ix_historico_ficha ON fichas_historico(ficha_id, id DESC);

ALTER TABLE fichas_historico ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON fichas_historico TO authenticated;
REVOKE ALL ON fichas_historico FROM anonymous;
DROP POLICY IF EXISTS historico_gm ON fichas_historico;
CREATE POLICY historico_gm ON fichas_historico FOR SELECT TO authenticated USING (is_gm());

-- Diferenças entre duas versões da ficha
CREATE OR REPLACE FUNCTION ficha_diferencas(a fichas, b fichas) RETURNS jsonb
LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
    v   jsonb := '[]'::jsonb;
    k   text;
    s   text;
    va  jsonb;
    vb  jsonb;
BEGIN
    IF a.nome_personagem IS DISTINCT FROM b.nome_personagem THEN
        v := v || jsonb_build_object('campo', 'nome', 'de', a.nome_personagem, 'para', b.nome_personagem);
    END IF;
    IF a.raca IS DISTINCT FROM b.raca THEN
        v := v || jsonb_build_object('campo', 'raca', 'de', a.raca, 'para', b.raca);
    END IF;
    IF a.classe IS DISTINCT FROM b.classe THEN
        v := v || jsonb_build_object('campo', 'classe', 'de', a.classe, 'para', b.classe);
    END IF;
    IF a.cor IS DISTINCT FROM b.cor THEN
        v := v || jsonb_build_object('campo', 'cor', 'de', a.cor, 'para', b.cor);
    END IF;
    IF a.nivel IS DISTINCT FROM b.nivel THEN
        v := v || jsonb_build_object('campo', 'nivel', 'de', a.nivel, 'para', b.nivel);
    END IF;

    FOR k IN SELECT DISTINCT x FROM (
        SELECT jsonb_object_keys(COALESCE(a.dados, '{}'::jsonb)) AS x
        UNION SELECT jsonb_object_keys(COALESCE(b.dados, '{}'::jsonb))) t
    LOOP
        va := a.dados -> k;
        vb := b.dados -> k;
        CONTINUE WHEN va IS NOT DISTINCT FROM vb;

        IF jsonb_typeof(va) = 'object' AND jsonb_typeof(vb) = 'object' AND k IN ('atributos', 'pd_usados') THEN
            FOR s IN SELECT DISTINCT y FROM (
                SELECT jsonb_object_keys(va) AS y UNION SELECT jsonb_object_keys(vb)) t2
            LOOP
                IF (va -> s) IS DISTINCT FROM (vb -> s) THEN
                    v := v || jsonb_build_object('campo', k || '.' || s, 'de', va -> s, 'para', vb -> s);
                END IF;
            END LOOP;
        ELSIF COALESCE(jsonb_typeof(va), 'null') NOT IN ('object', 'array')
          AND COALESCE(jsonb_typeof(vb), 'null') NOT IN ('object', 'array') THEN
            v := v || jsonb_build_object('campo', k, 'de', va, 'para', vb);
        ELSIF jsonb_typeof(va) = 'array' OR jsonb_typeof(vb) = 'array' THEN
            v := v || jsonb_build_object('campo', k,
                'de', CASE WHEN jsonb_typeof(va) = 'array' THEN jsonb_array_length(va) END,
                'para', CASE WHEN jsonb_typeof(vb) = 'array' THEN jsonb_array_length(vb) END,
                'lista', true);
        ELSE
            v := v || jsonb_build_object('campo', k, 'de', NULL, 'para', 'alterado');
        END IF;
    END LOOP;
    RETURN v;
END $$;

CREATE OR REPLACE FUNCTION tg_fichas_historico() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_mud  jsonb := ficha_diferencas(OLD, NEW);
    v_user text := auth.user_id()::text;
BEGIN
    IF jsonb_array_length(v_mud) = 0 THEN
        RETURN NEW;
    END IF;
    IF v_user IS NOT NULL AND NOT EXISTS (SELECT 1 FROM perfis WHERE user_id = v_user) THEN
        v_user := NULL;
    END IF;
    INSERT INTO fichas_historico (ficha_id, user_id, mudancas, antes)
    VALUES (NEW.id, v_user, v_mud, to_jsonb(OLD));

    -- guarda as 300 alterações mais recentes de cada ficha
    DELETE FROM fichas_historico
    WHERE ficha_id = NEW.id
      AND id < (SELECT min(id) FROM (SELECT id FROM fichas_historico WHERE ficha_id = NEW.id ORDER BY id DESC LIMIT 300) u);
    RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS trg_fichas_historico ON fichas;
CREATE TRIGGER trg_fichas_historico
    AFTER UPDATE ON fichas
    FOR EACH ROW EXECUTE FUNCTION tg_fichas_historico();

-- Desfazer: volta a ficha para como estava ANTES da alteração escolhida
-- (isso também desfaz o que veio depois; e fica registrado no histórico)
CREATE OR REPLACE FUNCTION ficha_restaurar(p_historico_id bigint) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_antes jsonb;
    v_ficha uuid;
BEGIN
    IF NOT is_gm() THEN
        RAISE EXCEPTION 'Só o Mestre pode desfazer alterações';
    END IF;
    SELECT antes, ficha_id INTO v_antes, v_ficha FROM fichas_historico WHERE id = p_historico_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Registro não encontrado';
    END IF;
    UPDATE fichas SET
        nome_personagem = v_antes ->> 'nome_personagem',
        raca            = v_antes ->> 'raca',
        classe          = v_antes ->> 'classe',
        cor             = v_antes ->> 'cor',
        nivel           = (v_antes ->> 'nivel')::int,
        dados           = v_antes -> 'dados'
    WHERE id = v_ficha;
END $$;

REVOKE ALL ON FUNCTION ficha_restaurar(bigint) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION ficha_restaurar(bigint) TO authenticated;
