-- 027 — Discord por um intermediário (Cloudflare Worker).
-- O link do webhook não sai mais do banco para o navegador dos jogadores:
-- o navegador avisa o Worker "rolei a rolagem N"; o Worker pede ao banco os dados
-- dessa rolagem com uma chave que só ele conhece, e posta no Discord.

ALTER TABLE rolagens ADD COLUMN IF NOT EXISTS discord_enviado timestamptz;

-- chave que o Worker usa (gerada aqui; fica só no banco e no segredo do Worker)
INSERT INTO configuracoes (chave, valor)
SELECT 'discord_chave', replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '')
WHERE NOT EXISTS (SELECT 1 FROM configuracoes WHERE chave = 'discord_chave');

-- só o Mestre lê o link (Painel do GM)
CREATE OR REPLACE FUNCTION public.discord_webhook()
 RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$ SELECT CASE WHEN is_gm() THEN (SELECT NULLIF(valor, '') FROM configuracoes WHERE chave = 'discord_webhook') END $function$;

-- O Worker chama com o JWT do próprio jogador + a chave secreta.
-- Cada rolagem só sai uma vez, só se for pública, recente e de quem chamou.
CREATE OR REPLACE FUNCTION public.discord_preparar(p_rolagem bigint, p_chave text)
 RETURNS json LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public'
AS $function$
DECLARE r rolagens; v_nome text; v_webhook text;
BEGIN
  IF p_chave IS NULL OR p_chave <> (SELECT valor FROM configuracoes WHERE chave = 'discord_chave') THEN
    RETURN NULL;
  END IF;
  v_webhook := (SELECT NULLIF(valor, '') FROM configuracoes WHERE chave = 'discord_webhook');
  IF v_webhook IS NULL THEN RETURN NULL; END IF;
  UPDATE rolagens SET discord_enviado = now()
   WHERE id = p_rolagem AND discord_enviado IS NULL AND NOT secreta AND npc_id IS NULL
     AND criado_em > now() - interval '2 minutes'
     AND (user_id = auth.user_id()::text OR is_gm())
  RETURNING * INTO r;
  IF r.id IS NULL THEN RETURN NULL; END IF;
  SELECT f.nome_personagem INTO v_nome FROM fichas f WHERE f.id = r.ficha_id;
  RETURN json_build_object(
    'webhook', v_webhook,
    'personagem', coalesce(v_nome, r.autor, 'Alguém'),
    'rotulo', r.rotulo, 'expressao', r.expressao, 'dados', r.dados,
    'total', r.total, 'd20', r.d20_natural);
END $function$;
REVOKE EXECUTE ON FUNCTION discord_preparar(bigint, text) FROM PUBLIC, anonymous;
GRANT EXECUTE ON FUNCTION discord_preparar(bigint, text) TO authenticated;
