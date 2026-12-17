-- 026 — Jogador sem mesa: enquanto o Mestre não põe a ficha dele numa mesa,
-- o que ele manda no chat vai só para o Mestre (antes aparecia em todas as mesas).
CREATE OR REPLACE FUNCTION public.tg_mensagens_mesa()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE v_gm boolean := EXISTS (SELECT 1 FROM perfis p WHERE p.user_id = NEW.user_id AND p.papel = 'gm');
BEGIN
  IF NEW.mesa_id IS NOT NULL AND v_gm THEN RETURN NEW; END IF;
  NEW.mesa_id := NULL;
  IF NEW.ficha_id IS NOT NULL THEN
    SELECT f.mesa_id INTO NEW.mesa_id FROM fichas f WHERE f.id = NEW.ficha_id;
  END IF;
  IF NEW.mesa_id IS NULL THEN NEW.mesa_id := mesa_do_usuario(NEW.user_id); END IF;
  IF NEW.mesa_id IS NULL AND NOT v_gm AND EXISTS (SELECT 1 FROM mesas) THEN
    NEW.para_gm := true;
  END IF;
  RETURN NEW;
END $function$;

-- o site pergunta se o jogador já está em alguma mesa (para avisar no chat)
CREATE OR REPLACE FUNCTION public.sem_mesa()
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$ SELECT NOT is_gm() AND EXISTS (SELECT 1 FROM mesas) AND cardinality(minhas_mesas()) = 0 $function$;
REVOKE EXECUTE ON FUNCTION sem_mesa() FROM PUBLIC, anonymous;
GRANT EXECUTE ON FUNCTION sem_mesa() TO authenticated;

-- Jogador troca o próprio nome (Minha conta)
CREATE OR REPLACE FUNCTION public.mudar_meu_nome(p_nome text)
 RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE v text := btrim(regexp_replace(coalesce(p_nome,''), '\s+', ' ', 'g'));
BEGIN
  IF auth.user_id() IS NULL THEN RAISE EXCEPTION 'Entre na sua conta primeiro.'; END IF;
  IF length(v) < 2 OR length(v) > 40 THEN RAISE EXCEPTION 'O nome precisa ter de 2 a 40 letras.'; END IF;
  IF EXISTS (SELECT 1 FROM perfis WHERE lower(nome) = lower(v) AND user_id <> auth.user_id()::text) THEN
    RAISE EXCEPTION 'Já existe alguém com esse nome. Escolha outro.';
  END IF;
  UPDATE perfis SET nome = v WHERE user_id = auth.user_id()::text;
  RETURN v;
END $function$;
REVOKE EXECUTE ON FUNCTION mudar_meu_nome(text) FROM PUBLIC, anonymous;
GRANT EXECUTE ON FUNCTION mudar_meu_nome(text) TO authenticated;
