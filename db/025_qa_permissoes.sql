-- 025 — QA da versão 1.0: permissões das funções
-- (já aplicado direto no Neon em 17/12/2026; este arquivo é o registro)
--
-- Por padrão o Postgres libera EXECUTE de toda função para PUBLIC, o que incluía
-- o papel "anonymous" (visitante sem login). Só o cartão do personagem precisa ser público.

REVOKE EXECUTE ON FUNCTION combate_atual() FROM PUBLIC, anonymous;
GRANT  EXECUTE ON FUNCTION combate_atual() TO authenticated;

REVOKE EXECUTE ON FUNCTION condicoes_da_ficha(uuid) FROM PUBLIC, anonymous;
GRANT  EXECUTE ON FUNCTION condicoes_da_ficha(uuid) TO authenticated;

REVOKE EXECUTE ON FUNCTION fichas_para_troca(uuid) FROM PUBLIC, anonymous;
GRANT  EXECUTE ON FUNCTION fichas_para_troca(uuid) TO authenticated;

REVOKE EXECUTE ON FUNCTION minhas_mesas() FROM PUBLIC, anonymous;
GRANT  EXECUTE ON FUNCTION minhas_mesas() TO authenticated;

-- usada só por dentro de outras funções (triggers e políticas)
REVOKE EXECUTE ON FUNCTION mesa_do_usuario(text) FROM PUBLIC, anonymous, authenticated;

-- is_gm() continua liberada via PUBLIC: só responde true/false para quem chama
REVOKE EXECUTE ON FUNCTION is_gm() FROM anonymous;

-- Dados: mensagens e rolagens antigas (de antes das mesas) passam para a mesa da ficha,
-- para não aparecerem em todas as mesas.
UPDATE mensagens m SET mesa_id = f.mesa_id
  FROM fichas f WHERE f.id = m.ficha_id AND m.mesa_id IS NULL AND f.mesa_id IS NOT NULL;
UPDATE rolagens r SET mesa_id = f.mesa_id
  FROM fichas f WHERE f.id = r.ficha_id AND r.mesa_id IS NULL AND f.mesa_id IS NOT NULL;
