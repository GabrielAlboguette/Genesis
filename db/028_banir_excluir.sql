-- 028 — Painel do GM: banir / desbanir e excluir jogador.
ALTER TABLE perfis ADD COLUMN IF NOT EXISTS banido boolean NOT NULL DEFAULT false;

DROP FUNCTION IF EXISTS gm_banir(text, boolean, text);
DROP FUNCTION IF EXISTS gm_excluir_jogador(text);

-- Banir: marca no perfil e no Neon Auth (bloqueia novo login) e derruba as sessões abertas.
CREATE OR REPLACE FUNCTION public.gm_banir(p_user text, p_banir boolean, p_motivo text DEFAULT NULL)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
BEGIN
  IF NOT is_gm() THEN RAISE EXCEPTION 'Só o Mestre pode fazer isso.'; END IF;
  IF p_user = auth.user_id()::text THEN RAISE EXCEPTION 'Você não pode banir a si mesmo.'; END IF;
  IF EXISTS (SELECT 1 FROM perfis WHERE user_id = p_user AND papel = 'gm') THEN RAISE EXCEPTION 'Não dá para banir um Mestre.'; END IF;
  UPDATE perfis SET banido = p_banir WHERE user_id = p_user;
  IF NOT FOUND THEN RAISE EXCEPTION 'Jogador não encontrado.'; END IF;
  UPDATE neon_auth."user"
     SET banned = p_banir,
         "banReason" = CASE WHEN p_banir THEN NULLIF(btrim(coalesce(p_motivo, '')), '') END,
         "banExpires" = NULL, "updatedAt" = now()
   WHERE id::text = p_user;
  IF p_banir THEN DELETE FROM neon_auth.session WHERE "userId"::text = p_user; END IF;
  RETURN true;
END $function$;

-- Excluir: apaga a conta, o perfil e tudo que é dele (fichas, retratos, histórico, mensagens, rolagens, macros).
CREATE OR REPLACE FUNCTION public.gm_excluir_jogador(p_user text)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
BEGIN
  IF NOT is_gm() THEN RAISE EXCEPTION 'Só o Mestre pode fazer isso.'; END IF;
  IF p_user = auth.user_id()::text THEN RAISE EXCEPTION 'Você não pode excluir a própria conta por aqui.'; END IF;
  IF EXISTS (SELECT 1 FROM perfis WHERE user_id = p_user AND papel = 'gm') THEN RAISE EXCEPTION 'Não dá para excluir um Mestre.'; END IF;
  DELETE FROM rolagens WHERE user_id = p_user;
  DELETE FROM perfis WHERE user_id = p_user;            -- leva fichas, mensagens e macros junto
  DELETE FROM neon_auth."user" WHERE id::text = p_user; -- leva sessões e senha junto
  RETURN true;
END $function$;

REVOKE EXECUTE ON FUNCTION gm_banir(text, boolean, text) FROM PUBLIC, anonymous;
GRANT EXECUTE ON FUNCTION gm_banir(text, boolean, text) TO authenticated;
REVOKE EXECUTE ON FUNCTION gm_excluir_jogador(text) FROM PUBLIC, anonymous;
GRANT EXECUTE ON FUNCTION gm_excluir_jogador(text) TO authenticated;
