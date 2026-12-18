-- 034 — perfil_publico: id dos personagens antigos como texto (o site esperava texto e não abria o perfil)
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
        SELECT jsonb_build_object('id', a.id::text, 'nome', a.nome, 'raca', a.raca, 'classe', a.classe, 'nivel', a.nivel,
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
