-- 031 — Perfil v3: link pelo nome (/perfil/sralba), cor, personagem em destaque, fundo (estilo Steam),
-- reações nos comentários, elogios entre jogadores, aviso de novidades, estatísticas, conquistas e linha do tempo.

-- ---------- Link pelo nome ----------
CREATE OR REPLACE FUNCTION public.slug_de(p text)
 RETURNS text LANGUAGE sql IMMUTABLE
AS $function$
  SELECT NULLIF(btrim(regexp_replace(regexp_replace(lower(translate(coalesce(p, ''), 'ÁÀÂÃÄáàâãäÉÈÊËéèêëÍÌÎÏíìîïÓÒÔÕÖóòôõöÚÙÛÜúùûüÇçÑñ', 'aaaaaaaaaaeeeeeeeeiiiiiiiioooooooooouuuuuuuuccnn')),
         '[^a-z0-9_-]+', '-', 'g'), '-{2,}', '-', 'g'), '-_'), '')
$function$;

ALTER TABLE perfis ADD COLUMN IF NOT EXISTS slug text;

CREATE OR REPLACE FUNCTION public.tg_perfis_slug()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE v_base text; v_slug text; n int := 1;
BEGIN
  IF TG_OP = 'UPDATE' AND NEW.nome IS NOT DISTINCT FROM OLD.nome AND NEW.slug IS NOT NULL THEN RETURN NEW; END IF;
  v_base := coalesce(slug_de(NEW.nome), 'jogador');
  -- nomes que viram páginas do site ficam com sufixo
  IF v_base IN ('editar', 'novo') THEN v_base := v_base || '-1'; END IF;
  v_slug := v_base;
  WHILE EXISTS (SELECT 1 FROM perfis WHERE slug = v_slug AND user_id <> NEW.user_id) LOOP
    n := n + 1; v_slug := v_base || '-' || n;
  END LOOP;
  NEW.slug := v_slug;
  RETURN NEW;
END $function$;
DROP TRIGGER IF EXISTS trg_perfis_slug ON perfis;
CREATE TRIGGER trg_perfis_slug BEFORE INSERT OR UPDATE OF nome, slug ON perfis FOR EACH ROW EXECUTE FUNCTION tg_perfis_slug();
-- preenche os que já existem (o gatilho calcula)
UPDATE perfis SET slug = NULL WHERE slug IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS perfis_slug ON perfis(slug);

-- id ou nome do link → user_id
CREATE OR REPLACE FUNCTION public.perfil_por_chave(p text)
 RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$ SELECT user_id FROM perfis WHERE user_id = p OR slug = lower(p) ORDER BY (user_id = p) DESC LIMIT 1 $function$;

-- ---------- Novos campos ----------
ALTER TABLE perfis ADD COLUMN IF NOT EXISTS cor text;
ALTER TABLE perfis ADD COLUMN IF NOT EXISTS destaque_ficha uuid;
ALTER TABLE perfis ADD COLUMN IF NOT EXISTS perfil_visto_em timestamptz NOT NULL DEFAULT now();

CREATE TABLE IF NOT EXISTS perfis_fundo (
  user_id text PRIMARY KEY REFERENCES perfis(user_id) ON DELETE CASCADE,
  imagem text NOT NULL,
  atualizado_em timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE perfis_fundo ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS perfis_fundo_gm ON perfis_fundo;
CREATE POLICY perfis_fundo_gm ON perfis_fundo FOR ALL TO authenticated USING (is_gm()) WITH CHECK (is_gm());
GRANT SELECT, INSERT, UPDATE, DELETE ON perfis_fundo TO authenticated;

CREATE TABLE IF NOT EXISTS comentario_reacoes (
  comentario_id bigint NOT NULL REFERENCES perfil_comentarios(id) ON DELETE CASCADE,
  user_id text NOT NULL REFERENCES perfis(user_id) ON DELETE CASCADE,
  emoji text NOT NULL CHECK (emoji IN ('❤️', '😂', '⚔️', '🔥')),
  PRIMARY KEY (comentario_id, user_id, emoji)
);
ALTER TABLE comentario_reacoes ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS comentario_reacoes_gm ON comentario_reacoes;
CREATE POLICY comentario_reacoes_gm ON comentario_reacoes FOR ALL TO authenticated USING (is_gm()) WITH CHECK (is_gm());
GRANT SELECT, INSERT, UPDATE, DELETE ON comentario_reacoes TO authenticated;

CREATE TABLE IF NOT EXISTS elogios (
  id bigserial PRIMARY KEY,
  de_user text NOT NULL REFERENCES perfis(user_id) ON DELETE CASCADE,
  para_user text NOT NULL REFERENCES perfis(user_id) ON DELETE CASCADE,
  texto text NOT NULL CHECK (length(btrim(texto)) BETWEEN 1 AND 200),
  dia date NOT NULL DEFAULT (now() AT TIME ZONE 'America/Sao_Paulo')::date,
  criado_em timestamptz NOT NULL DEFAULT now(),
  UNIQUE (de_user, para_user, dia)
);
CREATE INDEX IF NOT EXISTS elogios_para ON elogios(para_user, criado_em DESC);
ALTER TABLE elogios ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS elogios_gm ON elogios;
CREATE POLICY elogios_gm ON elogios FOR ALL TO authenticated USING (is_gm()) WITH CHECK (is_gm());
GRANT SELECT, INSERT, UPDATE, DELETE ON elogios TO authenticated;
GRANT USAGE ON SEQUENCE elogios_id_seq TO authenticated;

-- ---------- O jogador edita o próprio perfil ----------
DROP FUNCTION IF EXISTS salvar_meu_perfil(text, text);
CREATE OR REPLACE FUNCTION public.salvar_meu_perfil(p_frase text, p_bio text, p_cor text, p_destaque uuid)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
BEGIN
  IF auth.user_id() IS NULL THEN RAISE EXCEPTION 'Entre na sua conta primeiro.'; END IF;
  IF length(coalesce(p_frase, '')) > 140 THEN RAISE EXCEPTION 'A frase pode ter até 140 letras.'; END IF;
  IF length(coalesce(p_bio, '')) > 3000 THEN RAISE EXCEPTION 'A bio pode ter até 3000 letras.'; END IF;
  IF NULLIF(p_cor, '') IS NOT NULL AND NOT EXISTS (SELECT 1 FROM catalogo_cores WHERE nome = p_cor) THEN RAISE EXCEPTION 'Cor inválida.'; END IF;
  IF p_destaque IS NOT NULL AND NOT EXISTS (SELECT 1 FROM fichas WHERE id = p_destaque AND dono_id = auth.user_id()::text) THEN
    RAISE EXCEPTION 'Esse personagem não é seu.';
  END IF;
  UPDATE perfis SET frase = NULLIF(btrim(p_frase), ''), bio = NULLIF(btrim(p_bio), ''),
                    cor = NULLIF(p_cor, ''), destaque_ficha = p_destaque
   WHERE user_id = auth.user_id()::text;
  RETURN true;
END $function$;

CREATE OR REPLACE FUNCTION public.salvar_meu_fundo(p_imagem text)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
BEGIN
  IF auth.user_id() IS NULL THEN RAISE EXCEPTION 'Entre na sua conta primeiro.'; END IF;
  IF p_imagem IS NULL OR p_imagem = '' THEN
    DELETE FROM perfis_fundo WHERE user_id = auth.user_id()::text;
    RETURN true;
  END IF;
  IF NOT (p_imagem LIKE 'data:image/%' OR p_imagem LIKE 'https://%') THEN RAISE EXCEPTION 'Imagem inválida.'; END IF;
  IF length(p_imagem) > 1500000 THEN RAISE EXCEPTION 'O fundo ficou grande demais. Tente outra imagem.'; END IF;
  INSERT INTO perfis_fundo (user_id, imagem) VALUES (auth.user_id()::text, p_imagem)
  ON CONFLICT (user_id) DO UPDATE SET imagem = EXCLUDED.imagem, atualizado_em = now();
  RETURN true;
END $function$;

-- ---------- Reações, elogios e avisos ----------
CREATE OR REPLACE FUNCTION public.reagir_comentario(p_comentario bigint, p_emoji text)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE v_perfil text;
BEGIN
  IF auth.user_id() IS NULL THEN RAISE EXCEPTION 'Entre na sua conta primeiro.'; END IF;
  SELECT perfil_user INTO v_perfil FROM perfil_comentarios WHERE id = p_comentario;
  IF v_perfil IS NULL OR NOT pode_ver_perfil(v_perfil) THEN RAISE EXCEPTION 'Comentário não encontrado.'; END IF;
  IF EXISTS (SELECT 1 FROM comentario_reacoes WHERE comentario_id = p_comentario AND user_id = auth.user_id()::text AND emoji = p_emoji) THEN
    DELETE FROM comentario_reacoes WHERE comentario_id = p_comentario AND user_id = auth.user_id()::text AND emoji = p_emoji;
    RETURN false;
  END IF;
  INSERT INTO comentario_reacoes (comentario_id, user_id, emoji) VALUES (p_comentario, auth.user_id()::text, p_emoji);
  RETURN true;
END $function$;

CREATE OR REPLACE FUNCTION public.elogiar(p_para text, p_texto text)
 RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE v_id bigint; v_eu text := auth.user_id()::text;
BEGIN
  IF v_eu IS NULL THEN RAISE EXCEPTION 'Entre na sua conta primeiro.'; END IF;
  IF p_para = v_eu THEN RAISE EXCEPTION 'Elogio em si mesmo não vale!'; END IF;
  IF EXISTS (SELECT 1 FROM perfis WHERE user_id = v_eu AND banido) THEN RAISE EXCEPTION 'Conta suspensa.'; END IF;
  IF EXISTS (SELECT 1 FROM perfis WHERE user_id = p_para AND papel = 'gm') THEN RAISE EXCEPTION 'O Mestre já é o Rei MvP. 😉'; END IF;
  IF NOT pode_ver_perfil(p_para) THEN RAISE EXCEPTION 'Você só pode elogiar quem joga na sua mesa.'; END IF;
  IF length(btrim(coalesce(p_texto, ''))) NOT BETWEEN 1 AND 200 THEN RAISE EXCEPTION 'Escreva o motivo do elogio (até 200 letras).'; END IF;
  IF EXISTS (SELECT 1 FROM elogios WHERE de_user = v_eu AND para_user = p_para AND dia = (now() AT TIME ZONE 'America/Sao_Paulo')::date) THEN
    RAISE EXCEPTION 'Você já elogiou essa pessoa hoje. Amanhã tem mais!';
  END IF;
  INSERT INTO elogios (de_user, para_user, texto) VALUES (v_eu, p_para, btrim(p_texto)) RETURNING id INTO v_id;
  RETURN v_id;
END $function$;

-- quem recebeu: pode apagar; quem deu: pode desfazer; Mestre: tudo
CREATE OR REPLACE FUNCTION public.apagar_elogio(p_id bigint)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
BEGIN
  DELETE FROM elogios WHERE id = p_id AND (is_gm() OR de_user = auth.user_id()::text OR para_user = auth.user_id()::text);
  IF NOT FOUND THEN RAISE EXCEPTION 'Você não pode apagar este elogio.'; END IF;
  RETURN true;
END $function$;

CREATE OR REPLACE FUNCTION public.meus_avisos()
 RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$
  SELECT jsonb_build_object(
    'comentarios', (SELECT count(*) FROM perfil_comentarios k WHERE k.perfil_user = p.user_id AND k.autor_user <> p.user_id AND k.criado_em > p.perfil_visto_em),
    'elogios', (SELECT count(*) FROM elogios e WHERE e.para_user = p.user_id AND e.criado_em > p.perfil_visto_em))
  FROM perfis p WHERE p.user_id = auth.user_id()::text
$function$;

CREATE OR REPLACE FUNCTION public.marcar_perfil_visto()
 RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path TO 'public'
AS $function$ UPDATE perfis SET perfil_visto_em = now() WHERE user_id = auth.user_id()::text RETURNING true $function$;

-- Mestre: elogios dos últimos dias (para ajudar a escolher o MVP)
CREATE OR REPLACE FUNCTION public.gm_elogios_recentes(p_dias int)
 RETURNS TABLE (para_user text, para_nome text, total bigint, textos text[])
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$
  SELECT e.para_user, p.nome, count(*), array_agg(d.nome || ': ' || e.texto ORDER BY e.criado_em DESC)
    FROM elogios e JOIN perfis p ON p.user_id = e.para_user JOIN perfis d ON d.user_id = e.de_user
   WHERE is_gm() AND e.criado_em > now() - make_interval(days => GREATEST(coalesce(p_dias, 1), 1))
   GROUP BY e.para_user, p.nome ORDER BY count(*) DESC, p.nome
$function$;

-- ---------- Perfil completo ----------
CREATE OR REPLACE FUNCTION public.perfil_publico(p_user text)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE v_user text := perfil_por_chave(p_user); v_eu text := auth.user_id()::text; r jsonb;
BEGIN
  IF v_user IS NULL OR NOT pode_ver_perfil(v_user) THEN RETURN NULL; END IF;
  SELECT jsonb_build_object(
    'user_id', p.user_id, 'slug', p.slug, 'nome', p.nome, 'papel', p.papel, 'bio', p.bio, 'frase', p.frase, 'foto', p.foto,
    'cor', p.cor, 'desde', p.criado_em, 'banido', p.banido,
    'banner', (SELECT b.imagem FROM perfis_banner b WHERE b.user_id = p.user_id),
    'banner_posicao', COALESCE((SELECT b.posicao FROM perfis_banner b WHERE b.user_id = p.user_id), 50),
    'fundo', (SELECT f.imagem FROM perfis_fundo f WHERE f.user_id = p.user_id),
    'destaque', (SELECT jsonb_build_object('id', f.id, 'nome', f.nome_personagem, 'raca', f.raca, 'classe', f.classe, 'nivel', f.nivel, 'cor', f.cor,
                        'alias', f.dados ->> 'alias', 'historia', left(f.dados ->> 'historia', 400),
                        'retrato', COALESCE((SELECT r.imagem FROM retratos r WHERE r.ficha_id = f.id), NULLIF(f.dados ->> 'retrato_url', '')),
                        'enquadre', f.dados -> 'retrato_enquadre',
                        'cartao_publico', COALESCE((f.dados ->> 'cartao_publico')::boolean, false),
                        'abrir', (is_gm() OR f.dono_id = v_eu))
                   FROM fichas f WHERE f.id = p.destaque_ficha AND f.dono_id = p.user_id),
    'mvps', (SELECT count(*) FROM mvps m WHERE m.user_id = p.user_id),
    'historico_mvp', COALESCE((SELECT jsonb_agg(jsonb_build_object('id', m.id, 'sessao', m.sessao, 'nota', m.nota, 'mesa', ms.nome) ORDER BY m.sessao DESC, m.id DESC)
                               FROM mvps m LEFT JOIN mesas ms ON ms.id = m.mesa_id WHERE m.user_id = p.user_id), '[]'::jsonb),
    'titulos', COALESCE((SELECT jsonb_agg(jsonb_build_object('id', t.id, 'nome', t.nome, 'descricao', t.descricao) ORDER BY t.criado_em)
                         FROM titulos t WHERE t.user_id = p.user_id), '[]'::jsonb),
    'personagens', COALESCE((SELECT jsonb_agg(x ORDER BY x->>'antigo', x->>'nome') FROM (
        SELECT jsonb_build_object('id', f.id, 'nome', f.nome_personagem, 'raca', f.raca, 'classe', f.classe, 'nivel', f.nivel,
               'retrato', COALESCE((SELECT r.imagem FROM retratos r WHERE r.ficha_id = f.id), NULLIF(f.dados ->> 'retrato_url', '')),
               'enquadre', f.dados -> 'retrato_enquadre', 'antigo', false,
               'abrir', (is_gm() OR f.dono_id = v_eu)) AS x
          FROM fichas f WHERE f.dono_id = p.user_id
        UNION ALL
        SELECT jsonb_build_object('id', a.id, 'nome', a.nome, 'raca', a.raca, 'classe', a.classe, 'nivel', a.nivel,
               'retrato', a.retrato, 'enquadre', a.enquadre, 'antigo', true, 'abrir', false)
          FROM personagens_antigos a WHERE a.user_id = p.user_id) s), '[]'::jsonb),
    'comentarios', COALESCE((SELECT jsonb_agg(c ORDER BY (c->>'criado_em') DESC) FROM (
        SELECT jsonb_build_object('id', k.id, 'autor_user', k.autor_user, 'autor_slug', a.slug, 'autor_nome', a.nome, 'autor_foto', a.foto,
               'autor_gm', a.papel = 'gm', 'texto', k.texto, 'criado_em', k.criado_em,
               'pode_apagar', (is_gm() OR k.autor_user = v_eu OR k.perfil_user = v_eu),
               'reacoes', COALESCE((SELECT jsonb_agg(jsonb_build_object('emoji', q.emoji, 'total', q.total, 'minha', q.minha))
                                      FROM (SELECT cr.emoji, count(*) total, bool_or(cr.user_id = v_eu) minha
                                              FROM comentario_reacoes cr WHERE cr.comentario_id = k.id GROUP BY cr.emoji) q), '[]'::jsonb)) AS c
          FROM perfil_comentarios k JOIN perfis a ON a.user_id = k.autor_user
         WHERE k.perfil_user = p.user_id
         ORDER BY k.criado_em DESC LIMIT 100) s), '[]'::jsonb),
    'elogios', COALESCE((SELECT jsonb_agg(e ORDER BY (e->>'criado_em') DESC) FROM (
        SELECT jsonb_build_object('id', el.id, 'autor_user', el.de_user, 'autor_slug', d.slug, 'autor_nome', d.nome, 'autor_foto', d.foto,
               'texto', el.texto, 'criado_em', el.criado_em,
               'pode_apagar', (is_gm() OR el.de_user = v_eu OR el.para_user = v_eu)) AS e
          FROM elogios el JOIN perfis d ON d.user_id = el.de_user
         WHERE el.para_user = p.user_id
         ORDER BY el.criado_em DESC LIMIT 50) s), '[]'::jsonb),
    'total_elogios', (SELECT count(*) FROM elogios el WHERE el.para_user = p.user_id),
    'ja_elogiei_hoje', EXISTS (SELECT 1 FROM elogios el WHERE el.para_user = p.user_id AND el.de_user = v_eu
                                AND el.dia = (now() AT TIME ZONE 'America/Sao_Paulo')::date))
  INTO r
  FROM perfis p WHERE p.user_id = v_user;
  RETURN r;
END $function$;

-- ---------- Números: estatísticas, presença e linha do tempo ----------
CREATE OR REPLACE FUNCTION public.perfil_numeros(p_user text)
 RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE v_user text := perfil_por_chave(p_user); r jsonb;
BEGIN
  IF v_user IS NULL OR NOT pode_ver_perfil(v_user) THEN RETURN NULL; END IF;
  WITH rol AS (
    SELECT * FROM rolagens WHERE user_id = v_user AND NOT secreta AND npc_id IS NULL
  ), dias AS (
    SELECT DISTINCT (criado_em AT TIME ZONE 'America/Sao_Paulo')::date d FROM rol
    UNION
    SELECT DISTINCT (criado_em AT TIME ZONE 'America/Sao_Paulo')::date FROM mensagens WHERE user_id = v_user
  ), eventos AS (
    SELECT p.criado_em quando, 'entrou' tipo, 'Entrou no Gênesis' texto FROM perfis p WHERE p.user_id = v_user
    UNION ALL SELECT f.criado_em, 'personagem', 'Criou ' || coalesce(NULLIF(f.nome_personagem, ''), 'um personagem') FROM fichas f WHERE f.dono_id = v_user
    UNION ALL SELECT a.arquivado_em, 'aposentou', 'Se despediu de ' || coalesce(NULLIF(a.nome, ''), 'um personagem') FROM personagens_antigos a WHERE a.user_id = v_user
    UNION ALL SELECT (m.sessao::timestamp AT TIME ZONE 'America/Sao_Paulo') + interval '23 hours', 'mvp', 'MVP da sessão' || coalesce(' — ' || m.nota, '') FROM mvps m WHERE m.user_id = v_user
    UNION ALL SELECT t.criado_em, 'titulo', 'Recebeu o título “' || t.nome || '”' FROM titulos t WHERE t.user_id = v_user
    UNION ALL (SELECT min(criado_em), 'vinte', 'Tirou o primeiro 20 natural' FROM rol WHERE d20_natural = 20 HAVING count(*) > 0)
  )
  SELECT jsonb_build_object(
    'rolagens', (SELECT count(*) FROM rol),
    'vintes', (SELECT count(*) FROM rol WHERE d20_natural = 20),
    'uns', (SELECT count(*) FROM rol WHERE d20_natural = 1),
    'media_d20', (SELECT round(avg(d20_natural)::numeric, 1) FROM rol WHERE d20_natural BETWEEN 1 AND 20),
    'pericia_top', (SELECT rotulo FROM rol WHERE coalesce(rotulo, '') <> '' GROUP BY rotulo ORDER BY count(*) DESC, rotulo LIMIT 1),
    'pericia_top_vezes', (SELECT count(*) FROM rol WHERE rotulo = (SELECT rotulo FROM rol WHERE coalesce(rotulo, '') <> '' GROUP BY rotulo ORDER BY count(*) DESC, rotulo LIMIT 1)),
    'maior_total', (SELECT max(total) FROM rol),
    'sessoes', (SELECT count(*) FROM dias),
    'ultima_sessao', (SELECT max(d) FROM dias),
    'nivel_max', GREATEST(coalesce((SELECT max(nivel) FROM fichas WHERE dono_id = v_user), 0), coalesce((SELECT max(nivel) FROM personagens_antigos WHERE user_id = v_user), 0)),
    'personagens', (SELECT count(*) FROM fichas WHERE dono_id = v_user) + (SELECT count(*) FROM personagens_antigos WHERE user_id = v_user),
    'mvps', (SELECT count(*) FROM mvps WHERE user_id = v_user),
    'titulos', (SELECT count(*) FROM titulos WHERE user_id = v_user),
    'comentarios_feitos', (SELECT count(*) FROM perfil_comentarios WHERE autor_user = v_user),
    'elogios_recebidos', (SELECT count(*) FROM elogios WHERE para_user = v_user),
    'elogios_feitos', (SELECT count(*) FROM elogios WHERE de_user = v_user),
    'mensagens', (SELECT count(*) FROM mensagens WHERE user_id = v_user AND tipo = 'texto'),
    'linha_do_tempo', COALESCE((SELECT jsonb_agg(jsonb_build_object('quando', quando, 'tipo', tipo, 'texto', texto) ORDER BY quando DESC)
                                FROM eventos WHERE quando IS NOT NULL), '[]'::jsonb))
  INTO r;
  RETURN r;
END $function$;

-- perfis_visiveis agora traz o link pelo nome e a cor
DROP FUNCTION IF EXISTS perfis_visiveis();
CREATE OR REPLACE FUNCTION public.perfis_visiveis()
 RETURNS TABLE (user_id text, slug text, nome text, papel text, foto text, frase text, cor text, mvps bigint, titulos bigint)
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$
  SELECT p.user_id, p.slug, p.nome, p.papel, p.foto, p.frase, p.cor,
         (SELECT count(*) FROM mvps m WHERE m.user_id = p.user_id),
         (SELECT count(*) FROM titulos t WHERE t.user_id = p.user_id)
    FROM perfis p
   WHERE NOT p.banido AND pode_ver_perfil(p.user_id)
$function$;

REVOKE EXECUTE ON FUNCTION perfil_por_chave(text), salvar_meu_perfil(text, text, text, uuid), salvar_meu_fundo(text),
  reagir_comentario(bigint, text), elogiar(text, text), apagar_elogio(bigint), meus_avisos(), marcar_perfil_visto(),
  gm_elogios_recentes(int), perfil_numeros(text), perfis_visiveis() FROM PUBLIC, anonymous;
GRANT EXECUTE ON FUNCTION perfil_por_chave(text), salvar_meu_perfil(text, text, text, uuid), salvar_meu_fundo(text),
  reagir_comentario(bigint, text), elogiar(text, text), apagar_elogio(bigint), meus_avisos(), marcar_perfil_visto(),
  gm_elogios_recentes(int), perfil_numeros(text), perfis_visiveis() TO authenticated;
