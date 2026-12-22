-- 038 — Nova conquista oculta dada pelo Mestre: Efeito Borboleta (mudou o destino de um NPC salvando ele).

CREATE OR REPLACE FUNCTION public.conquistas_do_mestre()
 RETURNS text[] LANGUAGE sql IMMUTABLE
AS $function$ SELECT ARRAY[
  'oc_matador_chefes', 'oc_fim_jornada', 'oc_campeao_cor', 'oc_heroi_nacional', 'oc_vilao_nacional',
  'oc_regicida', 'oc_imortal', 'oc_voltou_abismo', 'oc_viu_cerca', 'oc_tocado_caos', 'oc_traidor',
  'oc_pacifista', 'oc_lenda_viva', 'oc_domador', 'oc_herdeiro', 'oc_ultimo_de_pe', 'oc_pacto', 'oc_deus_ex',
  'oc_efeito_borboleta'
] $function$;
