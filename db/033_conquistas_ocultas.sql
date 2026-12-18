-- 033 — Conquistas ocultas: algumas o site descobre sozinho; as de história o Mestre concede.
-- Também: pop-up para conquistas dadas pelo Mestre (coluna "vista").

ALTER TABLE conquistas_obtidas ADD COLUMN IF NOT EXISTS vista boolean NOT NULL DEFAULT false;

-- números extras usados pelas ocultas automáticas
CREATE OR REPLACE FUNCTION public.numeros_ocultos(v_user text)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE m timestamptz := marco_conquistas(); r jsonb;
BEGIN
  WITH rol AS (
    SELECT d20_natural, criado_em,
           lag(d20_natural, 1) OVER (ORDER BY criado_em, id) a1,
           lag(d20_natural, 2) OVER (ORDER BY criado_em, id) a2
      FROM rolagens WHERE user_id = v_user AND NOT secreta AND npc_id IS NULL AND criado_em >= m AND d20_natural IS NOT NULL
  )
  SELECT jsonb_build_object(
    'acima_20', CASE WHEN EXISTS (SELECT 1 FROM fichas WHERE dono_id = v_user AND nivel > 20) THEN 1 ELSE 0 END,
    'tres_vintes', (SELECT count(*) FROM rol WHERE d20_natural = 20 AND a1 = 20 AND a2 = 20),
    'tres_uns', (SELECT count(*) FROM rol WHERE d20_natural = 1 AND a1 = 1 AND a2 = 1),
    'madrugada', (SELECT count(*) FROM rolagens WHERE user_id = v_user AND npc_id IS NULL AND criado_em >= m
                    AND extract(hour FROM criado_em AT TIME ZONE 'America/Sao_Paulo') = 3),
    'korins_max', COALESCE((SELECT max(NULLIF(dados ->> 'korins', '')::numeric) FROM fichas WHERE dono_id = v_user), 0),
    'sanidade_zero', (SELECT count(*) FROM mensagens ms JOIN fichas f ON f.id = ms.ficha_id
                       WHERE f.dono_id = v_user AND ms.autor = 'Sanidade' AND ms.criado_em >= m AND ms.texto LIKE '%para Sanidade 0.%'))
  INTO r;
  RETURN r;
END $function$;

CREATE OR REPLACE FUNCTION public.conquistas_atingidas(n jsonb)
 RETURNS text[] LANGUAGE sql IMMUTABLE
AS $function$
  SELECT COALESCE(array_agg(c.codigo), '{}') FROM (VALUES
    ('primeira_rolagem', 'rolagens', 1), ('rolador', 'rolagens', 100), ('viciado', 'rolagens', 1000),
    ('vinte', 'vintes', 1), ('abencoado', 'vintes', 10), ('azarado', 'uns', 1), ('amaldicoado', 'uns', 10),
    ('presente', 'sessoes', 5), ('veterano', 'sessoes', 10), ('lenda', 'sessoes', 50),
    ('subiu', 'niveis_subidos', 1), ('aventureiro', 'niveis_subidos', 5), ('heroi', 'niveis_subidos', 10), ('lendario', 'niveis_subidos', 15),
    ('mil_faces', 'personagens', 3), ('mvp', 'mvps', 1), ('estrela', 'mvps', 5), ('condecorado', 'titulos', 1),
    ('querido', 'elogios_recebidos', 10), ('companheiro', 'elogios_feitos', 10), ('sociavel', 'comentarios_feitos', 10),
    ('tagarela', 'mensagens', 200),
    -- ocultas automáticas
    ('oc_alem_do_limite', 'acima_20', 1), ('oc_trinca_divina', 'tres_vintes', 1), ('oc_trinca_maldita', 'tres_uns', 1),
    ('oc_coruja', 'madrugada', 1), ('oc_midas', 'korins_max', 10000), ('oc_loucura', 'sanidade_zero', 1)
  ) AS c(codigo, campo, meta)
  WHERE COALESCE((n ->> c.campo)::numeric, 0) >= c.meta
$function$;

-- ocultas que só o Mestre concede (história)
CREATE OR REPLACE FUNCTION public.conquistas_do_mestre()
 RETURNS text[] LANGUAGE sql IMMUTABLE
AS $function$ SELECT ARRAY[
  'oc_matador_chefes', 'oc_fim_jornada', 'oc_campeao_cor', 'oc_heroi_nacional', 'oc_vilao_nacional',
  'oc_regicida', 'oc_imortal', 'oc_voltou_abismo', 'oc_viu_cerca', 'oc_tocado_caos', 'oc_traidor',
  'oc_pacifista', 'oc_lenda_viva', 'oc_domador', 'oc_herdeiro', 'oc_ultimo_de_pe', 'oc_pacto', 'oc_deus_ex'
] $function$;

-- grava as novas e devolve as que o jogador ainda não viu (automáticas ou dadas pelo Mestre)
CREATE OR REPLACE FUNCTION public.checar_minhas_conquistas()
 RETURNS text[] LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE v_eu text := auth.user_id()::text; novas text[];
BEGIN
  IF v_eu IS NULL OR is_gm() THEN RETURN '{}'; END IF;
  INSERT INTO conquistas_obtidas (user_id, codigo)
  SELECT v_eu, unnest(conquistas_atingidas(numeros_do_jogador(v_eu) || numeros_ocultos(v_eu)))
  ON CONFLICT DO NOTHING;
  WITH vistas AS (
    UPDATE conquistas_obtidas SET vista = true WHERE user_id = v_eu AND NOT vista RETURNING codigo
  ) SELECT COALESCE(array_agg(codigo), '{}') INTO novas FROM vistas;
  RETURN novas;
END $function$;

CREATE OR REPLACE FUNCTION public.gm_dar_conquista(p_user text, p_codigo text)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
BEGIN
  IF NOT is_gm() THEN RAISE EXCEPTION 'Só o Mestre pode fazer isso.'; END IF;
  IF NOT (p_codigo = ANY (conquistas_do_mestre())) THEN RAISE EXCEPTION 'Essa conquista não é dada pelo Mestre.'; END IF;
  IF EXISTS (SELECT 1 FROM perfis WHERE user_id = p_user AND papel = 'gm') THEN RAISE EXCEPTION 'O Mestre não coleciona conquistas. 👑'; END IF;
  INSERT INTO conquistas_obtidas (user_id, codigo) VALUES (p_user, p_codigo) ON CONFLICT DO NOTHING;
  IF NOT FOUND THEN RAISE EXCEPTION 'Esse jogador já tem essa conquista.'; END IF;
  RETURN true;
END $function$;

CREATE OR REPLACE FUNCTION public.gm_tirar_conquista(p_user text, p_codigo text)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
BEGIN
  IF NOT is_gm() THEN RAISE EXCEPTION 'Só o Mestre pode fazer isso.'; END IF;
  DELETE FROM conquistas_obtidas WHERE user_id = p_user AND codigo = p_codigo;
  RETURN true;
END $function$;

REVOKE EXECUTE ON FUNCTION numeros_ocultos(text) FROM PUBLIC, anonymous, authenticated;
REVOKE EXECUTE ON FUNCTION gm_dar_conquista(text, text), gm_tirar_conquista(text, text) FROM PUBLIC, anonymous;
GRANT EXECUTE ON FUNCTION gm_dar_conquista(text, text), gm_tirar_conquista(text, text) TO authenticated;
