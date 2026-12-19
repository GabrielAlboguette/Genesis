-- 036 — Perfis e página Jogadores sem separação por mesa: todo jogador logado vê e interage com todos
-- (comentar, elogiar, reagir). É o único lugar do site assim; chat, lore e fichas continuam por mesa.
CREATE OR REPLACE FUNCTION public.pode_ver_perfil(p_user text)
 RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$
  SELECT auth.user_id() IS NOT NULL AND EXISTS (SELECT 1 FROM perfis WHERE user_id = p_user)
$function$;
