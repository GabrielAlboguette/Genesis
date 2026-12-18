-- 035 — Trocar nome: o jogador (Minha conta) e o Mestre (Painel do GM). Também atualiza o nome no login (Neon Auth).
CREATE OR REPLACE FUNCTION public.validar_nome(p_nome text, p_user text)
 RETURNS text LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE v text := btrim(regexp_replace(coalesce(p_nome,''), '\s+', ' ', 'g'));
BEGIN
  IF length(v) < 2 OR length(v) > 40 THEN RAISE EXCEPTION 'O nome precisa ter de 2 a 40 letras.'; END IF;
  IF EXISTS (SELECT 1 FROM perfis WHERE lower(nome) = lower(v) AND user_id <> p_user) THEN
    RAISE EXCEPTION 'Já existe alguém com esse nome. Escolha outro.';
  END IF;
  RETURN v;
END $function$;

CREATE OR REPLACE FUNCTION public.mudar_meu_nome(p_nome text)
 RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE v text;
BEGIN
  IF auth.user_id() IS NULL THEN RAISE EXCEPTION 'Entre na sua conta primeiro.'; END IF;
  v := validar_nome(p_nome, auth.user_id()::text);
  UPDATE perfis SET nome = v WHERE user_id = auth.user_id()::text;
  UPDATE neon_auth."user" SET name = v, "updatedAt" = now() WHERE id::text = auth.user_id()::text;
  RETURN v;
END $function$;

CREATE OR REPLACE FUNCTION public.gm_renomear_jogador(p_user text, p_nome text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE v text; s text;
BEGIN
  IF NOT is_gm() THEN RAISE EXCEPTION 'Só o Mestre pode fazer isso.'; END IF;
  v := validar_nome(p_nome, p_user);
  UPDATE perfis SET nome = v WHERE user_id = p_user RETURNING slug INTO s;
  IF NOT FOUND THEN RAISE EXCEPTION 'Jogador não encontrado.'; END IF;
  UPDATE neon_auth."user" SET name = v, "updatedAt" = now() WHERE id::text = p_user;
  RETURN jsonb_build_object('nome', v, 'slug', s);
END $function$;

REVOKE EXECUTE ON FUNCTION validar_nome(text, text) FROM PUBLIC, anonymous, authenticated;
REVOKE EXECUTE ON FUNCTION gm_renomear_jogador(text, text) FROM PUBLIC, anonymous;
GRANT EXECUTE ON FUNCTION gm_renomear_jogador(text, text) TO authenticated;
