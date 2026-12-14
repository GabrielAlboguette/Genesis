-- =====================================================================
-- Gênesis: Ascension — 017_sanidade.sql
-- Quando a Sanidade de um personagem muda de faixa, o chat avisa
-- o Mestre e o dono da ficha (os outros jogadores não veem).
-- Faixas: 100–80 estável · 79–51 · 50–26 · 25–1 · 0
-- =====================================================================

CREATE OR REPLACE FUNCTION sanidade_valor(d jsonb) RETURNS int
LANGUAGE sql IMMUTABLE AS $$
    SELECT 100 - COALESCE((d ->> 'sanidade_perda')::int, 0) + COALESCE((d ->> 'sanidade_bonus')::int, 0)
$$;

CREATE OR REPLACE FUNCTION sanidade_faixa(v int) RETURNS int
LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE WHEN v >= 80 THEN 0 WHEN v >= 51 THEN 1 WHEN v >= 26 THEN 2 WHEN v >= 1 THEN 3 ELSE 4 END
$$;

CREATE OR REPLACE FUNCTION tg_fichas_sanidade() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_antes  int := sanidade_valor(OLD.dados);
    v_agora  int := sanidade_valor(NEW.dados);
    v_fa     int := sanidade_faixa(v_antes);
    v_fn     int := sanidade_faixa(v_agora);
    v_efeito text;
BEGIN
    IF v_fa = v_fn THEN
        RETURN NEW;
    END IF;
    v_efeito := CASE v_fn
        WHEN 0 THEN 'Mente estável: nenhum efeito.'
        WHEN 1 THEN 'Desvantagem em Intuição e Investigação. Pesadelos leves.'
        WHEN 2 THEN 'Desvantagem em todos os testes mentais (INT, SAB, CAR). Alucinações breves.'
        WHEN 3 THEN 'Desvantagem em todos os testes. Pode não distinguir aliados de inimigos sob estresse extremo.'
        ELSE 'Perda total de controle: o Mestre assume as ações do personagem.'
    END;
    INSERT INTO mensagens (user_id, ficha_id, autor, tipo, texto, para_gm)
    VALUES (NEW.dono_id, NEW.id, 'Sanidade', 'sistema',
            '🧠 ' || NEW.nome_personagem
            || CASE WHEN v_fn > v_fa THEN ' caiu para ' ELSE ' recuperou-se para ' END
            || 'Sanidade ' || v_agora || '. ' || v_efeito,
            true);
    RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS trg_fichas_sanidade ON fichas;
CREATE TRIGGER trg_fichas_sanidade
    AFTER UPDATE ON fichas
    FOR EACH ROW EXECUTE FUNCTION tg_fichas_sanidade();
