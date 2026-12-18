-- 029 — Perfil do jogador: foto, frase, bio, MVPs, títulos e personagens que já foram dele.
-- Quem vê o perfil: o próprio jogador, o Mestre e quem joga na mesma mesa.

ALTER TABLE perfis ADD COLUMN IF NOT EXISTS bio text;
ALTER TABLE perfis ADD COLUMN IF NOT EXISTS frase text;
ALTER TABLE perfis ADD COLUMN IF NOT EXISTS foto text;

-- MVP da sessão (o Mestre escolhe no fim de cada sessão)
CREATE TABLE IF NOT EXISTS mvps (
  id bigserial PRIMARY KEY,
  user_id text NOT NULL REFERENCES perfis(user_id) ON DELETE CASCADE,
  mesa_id uuid REFERENCES mesas(id) ON DELETE SET NULL,
  sessao date NOT NULL DEFAULT current_date,
  nota text,
  criado_em timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS mvps_user ON mvps(user_id);

-- Títulos dados pelo Mestre
CREATE TABLE IF NOT EXISTS titulos (
  id bigserial PRIMARY KEY,
  user_id text NOT NULL REFERENCES perfis(user_id) ON DELETE CASCADE,
  nome text NOT NULL CHECK (length(btrim(nome)) BETWEEN 1 AND 60),
  descricao text CHECK (descricao IS NULL OR length(descricao) <= 300),
  criado_em timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS titulos_user ON titulos(user_id);

-- Personagens que já foram do jogador: quando uma ficha é apagada, fica uma lembrança dela aqui
CREATE TABLE IF NOT EXISTS personagens_antigos (
  id bigserial PRIMARY KEY,
  user_id text NOT NULL,
  ficha_id uuid,
  nome text,
  raca text,
  classe text,
  nivel int,
  retrato text,
  enquadre jsonb,
  arquivado_em timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS personagens_antigos_user ON personagens_antigos(user_id);

ALTER TABLE mvps ENABLE ROW LEVEL SECURITY;
ALTER TABLE titulos ENABLE ROW LEVEL SECURITY;
ALTER TABLE personagens_antigos ENABLE ROW LEVEL SECURITY;
-- tudo passa pelas funções abaixo; direto na tabela, só o Mestre
DROP POLICY IF EXISTS mvps_gm ON mvps;
CREATE POLICY mvps_gm ON mvps FOR ALL TO authenticated USING (is_gm()) WITH CHECK (is_gm());
DROP POLICY IF EXISTS titulos_gm ON titulos;
CREATE POLICY titulos_gm ON titulos FOR ALL TO authenticated USING (is_gm()) WITH CHECK (is_gm());
DROP POLICY IF EXISTS personagens_antigos_gm ON personagens_antigos;
CREATE POLICY personagens_antigos_gm ON personagens_antigos FOR ALL TO authenticated USING (is_gm()) WITH CHECK (is_gm());
GRANT SELECT, INSERT, UPDATE, DELETE ON mvps, titulos, personagens_antigos TO authenticated;
GRANT USAGE ON SEQUENCE mvps_id_seq, titulos_id_seq, personagens_antigos_id_seq TO authenticated;

CREATE OR REPLACE FUNCTION public.tg_fichas_arquivar()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
BEGIN
  INSERT INTO personagens_antigos (user_id, ficha_id, nome, raca, classe, nivel, retrato, enquadre)
  VALUES (OLD.dono_id, OLD.id, OLD.nome_personagem, OLD.raca, OLD.classe, OLD.nivel,
          COALESCE((SELECT r.imagem FROM retratos r WHERE r.ficha_id = OLD.id), NULLIF(OLD.dados ->> 'retrato_url', '')),
          OLD.dados -> 'retrato_enquadre');
  RETURN OLD;
END $function$;
DROP TRIGGER IF EXISTS trg_fichas_arquivar ON fichas;
CREATE TRIGGER trg_fichas_arquivar BEFORE DELETE ON fichas FOR EACH ROW EXECUTE FUNCTION tg_fichas_arquivar();

-- Quem pode ver o perfil de p_user
CREATE OR REPLACE FUNCTION public.pode_ver_perfil(p_user text)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$
  SELECT auth.user_id() IS NOT NULL AND (
    is_gm() OR p_user = auth.user_id()::text
    OR EXISTS (SELECT 1 FROM perfis WHERE user_id = p_user AND papel = 'gm')
    OR EXISTS (SELECT 1 FROM fichas f WHERE f.dono_id = p_user AND f.mesa_id = ANY (minhas_mesas())))
$function$;

-- O perfil completo
CREATE OR REPLACE FUNCTION public.perfil_publico(p_user text)
 RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$
  SELECT jsonb_build_object(
    'user_id', p.user_id, 'nome', p.nome, 'papel', p.papel, 'bio', p.bio, 'frase', p.frase, 'foto', p.foto,
    'desde', p.criado_em, 'banido', p.banido,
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
          FROM personagens_antigos a WHERE a.user_id = p.user_id) s), '[]'::jsonb))
  FROM perfis p WHERE p.user_id = p_user AND pode_ver_perfil(p_user)
$function$;

-- Lista de jogadores que eu posso ver (página "Jogadores")
CREATE OR REPLACE FUNCTION public.perfis_visiveis()
 RETURNS TABLE (user_id text, nome text, papel text, foto text, frase text, mvps bigint, titulos bigint)
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$
  SELECT p.user_id, p.nome, p.papel, p.foto, p.frase,
         (SELECT count(*) FROM mvps m WHERE m.user_id = p.user_id),
         (SELECT count(*) FROM titulos t WHERE t.user_id = p.user_id)
    FROM perfis p
   WHERE NOT p.banido AND pode_ver_perfil(p.user_id)
   ORDER BY (SELECT count(*) FROM mvps m WHERE m.user_id = p.user_id) DESC, p.nome
$function$;

-- O jogador edita o próprio perfil
CREATE OR REPLACE FUNCTION public.salvar_meu_perfil(p_frase text, p_bio text)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
BEGIN
  IF auth.user_id() IS NULL THEN RAISE EXCEPTION 'Entre na sua conta primeiro.'; END IF;
  IF length(coalesce(p_frase, '')) > 140 THEN RAISE EXCEPTION 'A frase pode ter até 140 letras.'; END IF;
  IF length(coalesce(p_bio, '')) > 3000 THEN RAISE EXCEPTION 'A bio pode ter até 3000 letras.'; END IF;
  UPDATE perfis SET frase = NULLIF(btrim(p_frase), ''), bio = NULLIF(btrim(p_bio), '')
   WHERE user_id = auth.user_id()::text;
  RETURN true;
END $function$;

CREATE OR REPLACE FUNCTION public.salvar_minha_foto(p_foto text)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
BEGIN
  IF auth.user_id() IS NULL THEN RAISE EXCEPTION 'Entre na sua conta primeiro.'; END IF;
  IF p_foto IS NOT NULL AND p_foto <> '' THEN
    IF NOT (p_foto LIKE 'data:image/%' OR p_foto LIKE 'https://%') THEN RAISE EXCEPTION 'Imagem inválida.'; END IF;
    IF length(p_foto) > 300000 THEN RAISE EXCEPTION 'A imagem ficou grande demais. Tente outra.'; END IF;
  END IF;
  UPDATE perfis SET foto = NULLIF(p_foto, '') WHERE user_id = auth.user_id()::text;
  RETURN true;
END $function$;

-- Mestre: MVP da sessão (avisa no chat da mesa)
CREATE OR REPLACE FUNCTION public.gm_dar_mvp(p_user text, p_mesa uuid, p_sessao date, p_nota text)
 RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE v_id bigint; v_nome text;
BEGIN
  IF NOT is_gm() THEN RAISE EXCEPTION 'Só o Mestre pode fazer isso.'; END IF;
  SELECT nome INTO v_nome FROM perfis WHERE user_id = p_user;
  IF v_nome IS NULL THEN RAISE EXCEPTION 'Jogador não encontrado.'; END IF;
  IF length(coalesce(p_nota, '')) > 300 THEN RAISE EXCEPTION 'O motivo pode ter até 300 letras.'; END IF;
  INSERT INTO mvps (user_id, mesa_id, sessao, nota)
  VALUES (p_user, p_mesa, coalesce(p_sessao, current_date), NULLIF(btrim(p_nota), ''))
  RETURNING id INTO v_id;
  INSERT INTO mensagens (user_id, autor, tipo, texto, mesa_id)
  VALUES (auth.user_id()::text, 'MVP', 'sistema',
          '🏆 MVP da sessão: ' || v_nome || '!' || CASE WHEN NULLIF(btrim(p_nota), '') IS NOT NULL THEN ' — ' || btrim(p_nota) ELSE '' END,
          p_mesa);
  RETURN v_id;
END $function$;

CREATE OR REPLACE FUNCTION public.gm_tirar_mvp(p_id bigint)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
BEGIN
  IF NOT is_gm() THEN RAISE EXCEPTION 'Só o Mestre pode fazer isso.'; END IF;
  DELETE FROM mvps WHERE id = p_id;
  RETURN true;
END $function$;

-- Mestre: títulos
CREATE OR REPLACE FUNCTION public.gm_dar_titulo(p_user text, p_nome text, p_descricao text)
 RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE v_id bigint;
BEGIN
  IF NOT is_gm() THEN RAISE EXCEPTION 'Só o Mestre pode fazer isso.'; END IF;
  IF length(btrim(coalesce(p_nome, ''))) NOT BETWEEN 1 AND 60 THEN RAISE EXCEPTION 'O título precisa ter de 1 a 60 letras.'; END IF;
  IF length(coalesce(p_descricao, '')) > 300 THEN RAISE EXCEPTION 'A descrição pode ter até 300 letras.'; END IF;
  INSERT INTO titulos (user_id, nome, descricao) VALUES (p_user, btrim(p_nome), NULLIF(btrim(p_descricao), ''))
  RETURNING id INTO v_id;
  RETURN v_id;
END $function$;

CREATE OR REPLACE FUNCTION public.gm_tirar_titulo(p_id bigint)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
BEGIN
  IF NOT is_gm() THEN RAISE EXCEPTION 'Só o Mestre pode fazer isso.'; END IF;
  DELETE FROM titulos WHERE id = p_id;
  RETURN true;
END $function$;

-- Excluir jogador também apaga a lembrança dos personagens dele
CREATE OR REPLACE FUNCTION public.gm_excluir_jogador(p_user text)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
BEGIN
  IF NOT is_gm() THEN RAISE EXCEPTION 'Só o Mestre pode fazer isso.'; END IF;
  IF p_user = auth.user_id()::text THEN RAISE EXCEPTION 'Você não pode excluir a própria conta por aqui.'; END IF;
  IF EXISTS (SELECT 1 FROM perfis WHERE user_id = p_user AND papel = 'gm') THEN RAISE EXCEPTION 'Não dá para excluir um Mestre.'; END IF;
  DELETE FROM rolagens WHERE user_id = p_user;
  DELETE FROM perfis WHERE user_id = p_user;
  DELETE FROM personagens_antigos WHERE user_id = p_user;
  DELETE FROM neon_auth."user" WHERE id::text = p_user;
  RETURN true;
END $function$;

REVOKE EXECUTE ON FUNCTION pode_ver_perfil(text), perfil_publico(text), perfis_visiveis(), salvar_meu_perfil(text, text),
  salvar_minha_foto(text), gm_dar_mvp(text, uuid, date, text), gm_tirar_mvp(bigint), gm_dar_titulo(text, text, text),
  gm_tirar_titulo(bigint) FROM PUBLIC, anonymous;
GRANT EXECUTE ON FUNCTION pode_ver_perfil(text), perfil_publico(text), perfis_visiveis(), salvar_meu_perfil(text, text),
  salvar_minha_foto(text), gm_dar_mvp(text, uuid, date, text), gm_tirar_mvp(bigint), gm_dar_titulo(text, text, text),
  gm_tirar_titulo(bigint) TO authenticated;
