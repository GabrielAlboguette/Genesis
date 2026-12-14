-- =====================================================================
-- Gênesis: Ascension — Site do sistema
-- 005_multiclasse.sql — personagem com mais de uma classe
--
-- Regras (definidas pelo Mestre):
--   * fichas.dados->'classes' = [{classe, nivel, subclasse}, ...]; toda classe nova começa no nível 1
--   * fichas.classe = primeira classe (a única que conta para o HP)
--   * fichas.nivel  = soma dos níveis (Proficiência, pontos, Resistência e Iniciativa usam o total)
--   * acesso a magias = nível da classe conjuradora (catalogo_classes.conjuradora)
-- =====================================================================

ALTER TABLE catalogo_classes ADD COLUMN IF NOT EXISTS conjuradora boolean NOT NULL DEFAULT false;
UPDATE catalogo_classes SET conjuradora = true WHERE nome = 'Feiticeiro';

-- Fichas antigas: vira "classe única" com o nível e a subclasse que já tinham
UPDATE fichas
SET dados = jsonb_set(dados, '{classes}', jsonb_build_array(jsonb_build_object(
        'classe', classe, 'nivel', nivel, 'subclasse', COALESCE(dados ->> 'subclasse', ''))))
WHERE classe IS NOT NULL
  AND (dados -> 'classes' IS NULL OR jsonb_array_length(dados -> 'classes') = 0);

-- Trava: jogador não escolhe classe bloqueada em NENHUMA posição da lista
-- (o GM pode; quem já tinha a classe antes do bloqueio não perde)
CREATE OR REPLACE FUNCTION tg_fichas_opcoes_liberadas() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_classe text;
BEGIN
    IF is_gm() THEN
        RETURN NEW;
    END IF;

    FOR v_classe IN
        SELECT DISTINCT c FROM (
            SELECT NEW.classe AS c
            UNION ALL
            SELECT e ->> 'classe' FROM jsonb_array_elements(
                CASE WHEN jsonb_typeof(NEW.dados -> 'classes') = 'array' THEN NEW.dados -> 'classes' ELSE '[]'::jsonb END) e
        ) x WHERE c IS NOT NULL AND c <> ''
    LOOP
        CONTINUE WHEN TG_OP = 'UPDATE' AND (
            v_classe = OLD.classe OR EXISTS (
                SELECT 1 FROM jsonb_array_elements(
                    CASE WHEN jsonb_typeof(OLD.dados -> 'classes') = 'array' THEN OLD.dados -> 'classes' ELSE '[]'::jsonb END) o
                WHERE o ->> 'classe' = v_classe));
        IF NOT EXISTS (SELECT 1 FROM catalogo_classes WHERE nome = v_classe AND liberada) THEN
            RAISE EXCEPTION 'A classe "%" não está liberada pelo Mestre.', v_classe;
        END IF;
    END LOOP;

    IF NEW.raca IS NOT NULL
       AND (TG_OP = 'INSERT' OR NEW.raca IS DISTINCT FROM OLD.raca)
       AND NOT EXISTS (SELECT 1 FROM catalogo_racas WHERE nome = NEW.raca AND liberada) THEN
        RAISE EXCEPTION 'A raça "%" não está liberada pelo Mestre.', NEW.raca;
    END IF;

    IF NEW.cor IS NOT NULL
       AND (TG_OP = 'INSERT' OR NEW.cor IS DISTINCT FROM OLD.cor)
       AND NOT EXISTS (SELECT 1 FROM catalogo_cores WHERE nome = NEW.cor) THEN
        RAISE EXCEPTION 'Cor "%" não existe.', NEW.cor;
    END IF;

    RETURN NEW;
END $$;
