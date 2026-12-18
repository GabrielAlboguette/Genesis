-- 032 — Conquistas: marco zero (só conta o que acontecer depois dele), conquistas guardadas e aviso de desbloqueio.

CREATE TABLE IF NOT EXISTS conquistas_base (
  ficha_id uuid PRIMARY KEY,
  nivel int NOT NULL
);
ALTER TABLE conquistas_base ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS conquistas_base_gm ON conquistas_base;
CREATE POLICY conquistas_base_gm ON conquistas_base FOR ALL TO authenticated USING (is_gm()) WITH CHECK (is_gm());

CREATE TABLE IF NOT EXISTS conquistas_obtidas (
  user_id text NOT NULL REFERENCES perfis(user_id) ON DELETE CASCADE,
  codigo text NOT NULL,
  obtida_em timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, codigo)
);
ALTER TABLE conquistas_obtidas ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS conquistas_obtidas_gm ON conquistas_obtidas;
CREATE POLICY conquistas_obtidas_gm ON conquistas_obtidas FOR ALL TO authenticated USING (is_gm()) WITH CHECK (is_gm());

CREATE OR REPLACE FUNCTION public.marco_conquistas()
 RETURNS timestamptz LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$ SELECT COALESCE((SELECT valor::timestamptz FROM configuracoes WHERE chave = 'conquistas_desde'), '2000-01-01'::timestamptz) $function$;

-- Números do jogador desde o marco (sem checar permissão: uso interno)
CREATE OR REPLACE FUNCTION public.numeros_do_jogador(v_user text)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE m timestamptz := marco_conquistas(); r jsonb;
BEGIN
  WITH rol AS (
    SELECT * FROM rolagens WHERE user_id = v_user AND NOT secreta AND npc_id IS NULL AND criado_em >= m
  ), dias AS (
    SELECT DISTINCT (criado_em AT TIME ZONE 'America/Sao_Paulo')::date d FROM rol
    UNION
    SELECT DISTINCT (criado_em AT TIME ZONE 'America/Sao_Paulo')::date FROM mensagens WHERE user_id = v_user AND criado_em >= m
  )
  SELECT jsonb_build_object(
    'rolagens', (SELECT count(*) FROM rol),
    'vintes', (SELECT count(*) FROM rol WHERE d20_natural = 20),
    'uns', (SELECT count(*) FROM rol WHERE d20_natural = 1),
    'media_d20', (SELECT round(avg(d20_natural)::numeric, 1) FROM rol WHERE d20_natural BETWEEN 1 AND 20),
    'pericia_top', (SELECT rotulo FROM rol WHERE coalesce(rotulo, '') <> '' GROUP BY rotulo ORDER BY count(*) DESC, rotulo LIMIT 1),
    'pericia_top_vezes', COALESCE((SELECT count(*) FROM rol WHERE coalesce(rotulo, '') <> '' GROUP BY rotulo ORDER BY count(*) DESC, rotulo LIMIT 1), 0),
    'maior_total', (SELECT max(total) FROM rol),
    'sessoes', (SELECT count(*) FROM dias),
    'ultima_sessao', (SELECT max(d) FROM dias),
    'niveis_subidos', COALESCE((SELECT sum(GREATEST(f.nivel - COALESCE(b.nivel, CASE WHEN f.criado_em >= m THEN 1 ELSE f.nivel END), 0))
                                 FROM fichas f LEFT JOIN conquistas_base b ON b.ficha_id = f.id WHERE f.dono_id = v_user), 0),
    'personagens', (SELECT count(*) FROM fichas WHERE dono_id = v_user AND criado_em >= m)
                   + (SELECT count(*) FROM personagens_antigos WHERE user_id = v_user AND arquivado_em >= m),
    'mvps', (SELECT count(*) FROM mvps WHERE user_id = v_user AND criado_em >= m),
    'titulos', (SELECT count(*) FROM titulos WHERE user_id = v_user AND criado_em >= m),
    'comentarios_feitos', (SELECT count(*) FROM perfil_comentarios WHERE autor_user = v_user AND criado_em >= m),
    'elogios_recebidos', (SELECT count(*) FROM elogios WHERE para_user = v_user AND criado_em >= m),
    'elogios_feitos', (SELECT count(*) FROM elogios WHERE de_user = v_user AND criado_em >= m),
    'mensagens', (SELECT count(*) FROM mensagens WHERE user_id = v_user AND tipo = 'texto' AND criado_em >= m))
  INTO r;
  RETURN r;
END $function$;

-- Regras das conquistas (código → número usado → meta). O site mostra nome e ícone pelo código.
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
    ('tagarela', 'mensagens', 200)
  ) AS c(codigo, campo, meta)
  WHERE COALESCE((n ->> c.campo)::numeric, 0) >= c.meta
$function$;

-- O site do jogador chama de tempos em tempos: grava as conquistas novas e devolve só as novas (para o pop-up)
CREATE OR REPLACE FUNCTION public.checar_minhas_conquistas()
 RETURNS text[] LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE v_eu text := auth.user_id()::text; novas text[];
BEGIN
  IF v_eu IS NULL OR is_gm() THEN RETURN '{}'; END IF;
  WITH ins AS (
    INSERT INTO conquistas_obtidas (user_id, codigo)
    SELECT v_eu, unnest(conquistas_atingidas(numeros_do_jogador(v_eu)))
    ON CONFLICT DO NOTHING
    RETURNING codigo
  ) SELECT COALESCE(array_agg(codigo), '{}') INTO novas FROM ins;
  RETURN novas;
END $function$;

-- Mestre: zerar as conquistas de todos (marco zero = agora)
CREATE OR REPLACE FUNCTION public.gm_zerar_conquistas()
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
BEGIN
  IF NOT is_gm() THEN RAISE EXCEPTION 'Só o Mestre pode fazer isso.'; END IF;
  INSERT INTO configuracoes (chave, valor) VALUES ('conquistas_desde', now()::text)
  ON CONFLICT (chave) DO UPDATE SET valor = EXCLUDED.valor;
  DELETE FROM conquistas_base;
  INSERT INTO conquistas_base (ficha_id, nivel) SELECT id, nivel FROM fichas;
  DELETE FROM conquistas_obtidas;
  RETURN true;
END $function$;

-- perfil_numeros: números desde o marco + conquistas guardadas + linha do tempo (esta continua com tudo)
CREATE OR REPLACE FUNCTION public.perfil_numeros(p_user text)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE v_user text := perfil_por_chave(p_user); r jsonb;
BEGIN
  IF v_user IS NULL OR NOT pode_ver_perfil(v_user) THEN RETURN NULL; END IF;
  WITH eventos AS (
    SELECT p.criado_em quando, 'entrou' tipo, 'Entrou no Gênesis' texto FROM perfis p WHERE p.user_id = v_user
    UNION ALL SELECT f.criado_em, 'personagem', 'Criou ' || coalesce(NULLIF(f.nome_personagem, ''), 'um personagem') FROM fichas f WHERE f.dono_id = v_user
    UNION ALL SELECT a.arquivado_em, 'aposentou', 'Se despediu de ' || coalesce(NULLIF(a.nome, ''), 'um personagem') FROM personagens_antigos a WHERE a.user_id = v_user
    UNION ALL SELECT (m.sessao::timestamp AT TIME ZONE 'America/Sao_Paulo') + interval '23 hours', 'mvp', 'MVP da sessão' || coalesce(' — ' || m.nota, '') FROM mvps m WHERE m.user_id = v_user
    UNION ALL SELECT t.criado_em, 'titulo', 'Recebeu o título “' || t.nome || '”' FROM titulos t WHERE t.user_id = v_user
    UNION ALL SELECT o.obtida_em, 'conquista', o.codigo FROM conquistas_obtidas o WHERE o.user_id = v_user
  )
  SELECT numeros_do_jogador(v_user) || jsonb_build_object(
    'desde', marco_conquistas(),
    'obtidas', COALESCE((SELECT jsonb_agg(jsonb_build_object('codigo', o.codigo, 'obtida_em', o.obtida_em)) FROM conquistas_obtidas o WHERE o.user_id = v_user), '[]'::jsonb),
    'linha_do_tempo', COALESCE((SELECT jsonb_agg(jsonb_build_object('quando', quando, 'tipo', tipo, 'texto', texto) ORDER BY quando DESC)
                                FROM eventos WHERE quando IS NOT NULL), '[]'::jsonb))
  INTO r;
  RETURN r;
END $function$;

REVOKE EXECUTE ON FUNCTION marco_conquistas(), numeros_do_jogador(text), checar_minhas_conquistas(), gm_zerar_conquistas() FROM PUBLIC, anonymous;
REVOKE EXECUTE ON FUNCTION numeros_do_jogador(text) FROM authenticated;
GRANT EXECUTE ON FUNCTION marco_conquistas(), checar_minhas_conquistas(), gm_zerar_conquistas() TO authenticated;
