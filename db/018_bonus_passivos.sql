-- =====================================================================
-- Gênesis: Ascension — 018_bonus_passivos.sql
-- O atributo usado nas rolagens passa a somar também os bônus passivos
-- das Habilidades únicas (ex.: "Força de Aquiles: +5 FOR").
-- A Sanidade (avisos de faixa) soma o bônus de SANIDADE delas.
-- =====================================================================

CREATE OR REPLACE FUNCTION ficha_atributo_total(p_dados jsonb, p_atributo text) RETURNS int
LANGUAGE sql IMMUTABLE AS $$
    SELECT floor(
        COALESCE((p_dados -> 'atributos' ->> p_atributo)::numeric, 0)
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
$$;

CREATE OR REPLACE FUNCTION sanidade_valor(d jsonb) RETURNS int
LANGUAGE sql IMMUTABLE AS $$
    SELECT 100 - COALESCE((d ->> 'sanidade_perda')::int, 0) + COALESCE((d ->> 'sanidade_bonus')::int, 0)
         + COALESCE((
             SELECT sum((h -> 'bonus' ->> 'SANIDADE')::int)
             FROM jsonb_array_elements(CASE WHEN jsonb_typeof(d -> 'habilidades_unicas') = 'array'
                                            THEN d -> 'habilidades_unicas' ELSE '[]'::jsonb END) h
             WHERE jsonb_typeof(h -> 'bonus') = 'object'
         ), 0)::int
$$;
