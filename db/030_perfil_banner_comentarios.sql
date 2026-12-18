-- 030 — Perfil: banner (como o do YouTube) e comentários de outros jogadores.

-- Banner fica numa tabela à parte: é uma imagem grande e não deve vir junto em toda lista de perfis.
CREATE TABLE IF NOT EXISTS perfis_banner (
  user_id text PRIMARY KEY REFERENCES perfis(user_id) ON DELETE CASCADE,
  imagem text NOT NULL,
  posicao int NOT NULL DEFAULT 50 CHECK (posicao BETWEEN 0 AND 100),
  atualizado_em timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE perfis_banner ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS perfis_banner_gm ON perfis_banner;
CREATE POLICY perfis_banner_gm ON perfis_banner FOR ALL TO authenticated USING (is_gm()) WITH CHECK (is_gm());
GRANT SELECT, INSERT, UPDATE, DELETE ON perfis_banner TO authenticated;

CREATE TABLE IF NOT EXISTS perfil_comentarios (
  id bigserial PRIMARY KEY,
  perfil_user text NOT NULL REFERENCES perfis(user_id) ON DELETE CASCADE,
  autor_user text NOT NULL REFERENCES perfis(user_id) ON DELETE CASCADE,
  texto text NOT NULL CHECK (length(btrim(texto)) BETWEEN 1 AND 500),
  criado_em timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS perfil_comentarios_perfil ON perfil_comentarios(perfil_user, criado_em DESC);
ALTER TABLE perfil_comentarios ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS perfil_comentarios_gm ON perfil_comentarios;
CREATE POLICY perfil_comentarios_gm ON perfil_comentarios FOR ALL TO authenticated USING (is_gm()) WITH CHECK (is_gm());
GRANT SELECT, INSERT, UPDATE, DELETE ON perfil_comentarios TO authenticated;
GRANT USAGE ON SEQUENCE perfil_comentarios_id_seq TO authenticated;

CREATE OR REPLACE FUNCTION public.salvar_meu_banner(p_imagem text, p_posicao int)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
BEGIN
  IF auth.user_id() IS NULL THEN RAISE EXCEPTION 'Entre na sua conta primeiro.'; END IF;
  IF p_imagem IS NULL OR p_imagem = '' THEN
    DELETE FROM perfis_banner WHERE user_id = auth.user_id()::text;
    RETURN true;
  END IF;
  IF NOT (p_imagem LIKE 'data:image/%' OR p_imagem LIKE 'https://%') THEN RAISE EXCEPTION 'Imagem inválida.'; END IF;
  IF length(p_imagem) > 900000 THEN RAISE EXCEPTION 'O banner ficou grande demais. Tente outra imagem.'; END IF;
  INSERT INTO perfis_banner (user_id, imagem, posicao) VALUES (auth.user_id()::text, p_imagem, LEAST(GREATEST(coalesce(p_posicao, 50), 0), 100))
  ON CONFLICT (user_id) DO UPDATE SET imagem = EXCLUDED.imagem, posicao = EXCLUDED.posicao, atualizado_em = now();
  RETURN true;
END $function$;

-- só a posição (arrastar o banner para cima/baixo) sem reenviar a imagem
CREATE OR REPLACE FUNCTION public.posicionar_meu_banner(p_posicao int)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
BEGIN
  IF auth.user_id() IS NULL THEN RAISE EXCEPTION 'Entre na sua conta primeiro.'; END IF;
  UPDATE perfis_banner SET posicao = LEAST(GREATEST(coalesce(p_posicao, 50), 0), 100), atualizado_em = now()
   WHERE user_id = auth.user_id()::text;
  RETURN true;
END $function$;

CREATE OR REPLACE FUNCTION public.comentar_perfil(p_user text, p_texto text)
 RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE v_id bigint; v_eu text := auth.user_id()::text;
BEGIN
  IF v_eu IS NULL THEN RAISE EXCEPTION 'Entre na sua conta primeiro.'; END IF;
  IF p_user = v_eu THEN RAISE EXCEPTION 'Você não pode comentar no próprio perfil.'; END IF;
  IF EXISTS (SELECT 1 FROM perfis WHERE user_id = v_eu AND banido) THEN RAISE EXCEPTION 'Conta suspensa.'; END IF;
  IF NOT pode_ver_perfil(p_user) THEN RAISE EXCEPTION 'Você só pode comentar no perfil de quem joga na sua mesa.'; END IF;
  IF length(btrim(coalesce(p_texto, ''))) NOT BETWEEN 1 AND 500 THEN RAISE EXCEPTION 'O comentário precisa ter de 1 a 500 letras.'; END IF;
  IF (SELECT count(*) FROM perfil_comentarios WHERE autor_user = v_eu AND criado_em > now() - interval '10 minutes') >= 5 THEN
    RAISE EXCEPTION 'Calma! Espere uns minutos antes de comentar de novo.';
  END IF;
  INSERT INTO perfil_comentarios (perfil_user, autor_user, texto) VALUES (p_user, v_eu, btrim(p_texto)) RETURNING id INTO v_id;
  RETURN v_id;
END $function$;

-- apaga: quem escreveu, o dono do perfil ou o Mestre
CREATE OR REPLACE FUNCTION public.apagar_comentario(p_id bigint)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
BEGIN
  DELETE FROM perfil_comentarios
   WHERE id = p_id AND (is_gm() OR autor_user = auth.user_id()::text OR perfil_user = auth.user_id()::text);
  IF NOT FOUND THEN RAISE EXCEPTION 'Você não pode apagar este comentário.'; END IF;
  RETURN true;
END $function$;

-- perfil completo, agora com banner e comentários
CREATE OR REPLACE FUNCTION public.perfil_publico(p_user text)
 RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$
  SELECT jsonb_build_object(
    'user_id', p.user_id, 'nome', p.nome, 'papel', p.papel, 'bio', p.bio, 'frase', p.frase, 'foto', p.foto,
    'desde', p.criado_em, 'banido', p.banido,
    'banner', (SELECT b.imagem FROM perfis_banner b WHERE b.user_id = p.user_id),
    'banner_posicao', COALESCE((SELECT b.posicao FROM perfis_banner b WHERE b.user_id = p.user_id), 50),
    'mvps', (SELECT count(*) FROM mvps m WHERE m.user_id = p.user_id),
    'historico_mvp', COALESCE((SELECT jsonb_agg(jsonb_build_object('id', m.id, 'sessao', m.sessao, 'nota', m.nota, 'mesa', ms.nome) ORDER BY m.sessao DESC, m.id DESC)
                               FROM mvps m LEFT JOIN mesas ms ON ms.id = m.mesa_id WHERE m.user_id = p.user_id), '[]'::jsonb),
    'titulos', COALESCE((SELECT jsonb_agg(jsonb_build_object('id', t.id, 'nome', t.nome, 'descricao', t.descricao) ORDER BY t.criado_em)
                         FROM titulos t WHERE t.user_id = p.user_id), '[]'::jsonb),
    'personagens', COALESCE((SELECT jsonb_agg(x ORDER BY x->>'antigo', x->>'nome') FROM (
        SELECT jsonb_build_object('id', f.id, 'nome', f.nome_personagem, 'raca', f.raca, 'classe', f.classe, 'nivel', f.nivel,
               'retrato', COALESCE((SELECT r.imagem FROM retratos r WHERE r.ficha_id = f.id), NULLIF(f.dados ->> 'retrato_url', '')),
               'enquadre', f.dados -> 'retrato_enquadre', 'antigo', false,
               'abrir', (is_gm() OR f.dono_id = auth.user_id()::text)) AS x
          FROM fichas f WHERE f.dono_id = p.user_id
        UNION ALL
        SELECT jsonb_build_object('id', a.id, 'nome', a.nome, 'raca', a.raca, 'classe', a.classe, 'nivel', a.nivel,
               'retrato', a.retrato, 'enquadre', a.enquadre, 'antigo', true, 'abrir', false)
          FROM personagens_antigos a WHERE a.user_id = p.user_id) s), '[]'::jsonb),
    'comentarios', COALESCE((SELECT jsonb_agg(c ORDER BY (c->>'criado_em') DESC) FROM (
        SELECT jsonb_build_object('id', k.id, 'autor_user', k.autor_user, 'autor_nome', a.nome, 'autor_foto', a.foto,
               'autor_gm', a.papel = 'gm', 'texto', k.texto, 'criado_em', k.criado_em,
               'pode_apagar', (is_gm() OR k.autor_user = auth.user_id()::text OR k.perfil_user = auth.user_id()::text)) AS c
          FROM perfil_comentarios k JOIN perfis a ON a.user_id = k.autor_user
         WHERE k.perfil_user = p.user_id
         ORDER BY k.criado_em DESC LIMIT 100) s), '[]'::jsonb))
  FROM perfis p WHERE p.user_id = p_user AND pode_ver_perfil(p_user)
$function$;

REVOKE EXECUTE ON FUNCTION salvar_meu_banner(text, int), posicionar_meu_banner(int), comentar_perfil(text, text), apagar_comentario(bigint) FROM PUBLIC, anonymous;
GRANT EXECUTE ON FUNCTION salvar_meu_banner(text, int), posicionar_meu_banner(int), comentar_perfil(text, text), apagar_comentario(bigint) TO authenticated;
