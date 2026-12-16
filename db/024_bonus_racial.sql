-- 024_bonus_racial.sql — "Aumento no Valor de Habilidade" da raça/sub-raça soma sozinho.
-- O site calcula e grava dados.bonus_racial (ex.: {"CON":2,"SAB":1}); o servidor soma nas rolagens.
-- dados.escolhas_raciais guarda o atributo escolhido quando há opção ({"raca":["CAR"],"sub":["INT"]}).

CREATE OR REPLACE FUNCTION public.ficha_atributo_total(p_dados jsonb, p_atributo text) RETURNS integer
LANGUAGE sql IMMUTABLE AS $function$
    SELECT floor(
        COALESCE((p_dados -> 'atributos' ->> p_atributo)::numeric, 0)
        + COALESCE((p_dados -> 'bonus_racial' ->> p_atributo)::numeric, 0)
        + COALESCE((
            SELECT sum((e.value -> 'bonus' ->> p_atributo)::numeric)
            FROM jsonb_each(CASE WHEN jsonb_typeof(p_dados -> 'equipamentos') = 'object'
                                 THEN p_dados -> 'equipamentos' ELSE '{}'::jsonb END) e
            WHERE jsonb_typeof(e.value -> 'bonus') = 'object'
        ), 0)
        + COALESCE((
            SELECT sum((h -> 'bonus' ->> p_atributo)::numeric)
            FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_dados -> 'habilidades_unicas') = 'array'
                                           THEN p_dados -> 'habilidades_unicas' ELSE '[]'::jsonb END) h
            WHERE jsonb_typeof(h -> 'bonus') = 'object'
        ), 0)
    )::int;
$function$;

-- Uma aba antiga do site (sem o bônus de raça) não pode apagar o bônus ao salvar.
CREATE OR REPLACE FUNCTION tg_fichas_versao_antiga() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
    IF (OLD.dados ? 'bonus_racial') AND NOT (NEW.dados ? 'bonus_racial') AND NOT is_gm() THEN
        RAISE EXCEPTION 'O site foi atualizado: aperte F5 antes de salvar a ficha.';
    END IF;
    RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS trg_fichas_versao_antiga ON fichas;
CREATE TRIGGER trg_fichas_versao_antiga BEFORE UPDATE ON fichas
    FOR EACH ROW EXECUTE FUNCTION tg_fichas_versao_antiga();
