-- =====================================================================
-- Gênesis: Ascension — Site do sistema
-- 004_subracas.sql — sub-raças no catálogo, com liberar/bloquear pelo GM
-- (lista tirada do livro: wwwroot/data/skills.json)
-- =====================================================================

CREATE TABLE IF NOT EXISTS catalogo_subracas (
    raca      text NOT NULL REFERENCES catalogo_racas(nome) ON UPDATE CASCADE ON DELETE CASCADE,
    nome      text NOT NULL,
    liberada  boolean NOT NULL DEFAULT true,
    ordem     int NOT NULL DEFAULT 0,
    PRIMARY KEY (raca, nome)
);

ALTER TABLE catalogo_subracas ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE, DELETE ON catalogo_subracas TO authenticated;
REVOKE ALL ON catalogo_subracas FROM anonymous;
DROP POLICY IF EXISTS catalogo_subracas_ver ON catalogo_subracas;
CREATE POLICY catalogo_subracas_ver ON catalogo_subracas FOR SELECT TO authenticated USING (true);
DROP POLICY IF EXISTS catalogo_subracas_gm ON catalogo_subracas;
CREATE POLICY catalogo_subracas_gm ON catalogo_subracas FOR ALL TO authenticated USING (is_gm()) WITH CHECK (is_gm());

INSERT INTO catalogo_subracas (raca, nome, liberada, ordem) VALUES
  ('Híbrido', 'Híbrido de Lobo', true, 1),
  ('Híbrido', 'Híbrido de Raposa', true, 2),
  ('Híbrido', 'Híbrido de Gato', true, 3),
  ('Dakar', 'Filhos do Deserto', true, 4),
  ('Dakar', 'Sombras do Exílio', true, 5),
  ('Vampiro', 'Linhagem Pura', true, 6),
  ('Vampiro', 'Linhagem Corvo', true, 7),
  ('Vampiro', 'Ascendidos', true, 8),
  ('Revenant', 'Revenant Vingativo', true, 9),
  ('Revenant', 'Revenant Guardião', true, 10),
  ('Fada', 'Fada Crepuscular', true, 11),
  ('Fada', 'Fada da Raiz', true, 12),
  ('Fada', 'Fada da Fenda Temporal', true, 13),
  ('Humano', 'Humanos APEX', true, 14),
  ('Humano', 'Humanos Imperiais', true, 15),
  ('Anjo', 'Celestian', true, 16),
  ('Anjo', 'Banidos', true, 17),
  ('Anjo', 'Metálicos', true, 18),
  ('Thal’vorae', 'Ondarins', true, 19),
  ('Thal’vorae', 'Sirenyas', true, 20),
  ('Anão', 'Anão das Forjas', true, 21),
  ('Anão', 'Anão da Montanha Viva', true, 22),
  ('Anão', 'Anão do Sangue de Ferro', true, 23),
  ('Draconiano', 'Herdeiros de Zarathûl', true, 24),
  ('Draconiano', 'Drakônimos', true, 25),
  ('Draconiano', 'Pariahs', true, 26),
  ('Elfo', 'Alvarinos', true, 27),
  ('Elfo', 'Silvanis', true, 28),
  ('Elfo', 'Glacien', true, 29),
  ('Elfo', 'Umbraelis', true, 30),
  ('Yokai', 'Máscara Branca', true, 31),
  ('Yokai', 'Máscara Vermelha', true, 32),
  ('Yokai', 'Máscara Roxa', true, 33),
  ('Alvorion', 'Legionários do Alvorecer', true, 34),
  ('Alvorion', 'Errantes do Fragmento', true, 35),
  ('Alvorion', 'Zeladores do Fragmento', true, 36),
  ('Echo', 'Andarilhos da Lua Cheia', true, 37),
  ('Echo', 'Guardiões do Espelho', true, 38)
ON CONFLICT (raca, nome) DO NOTHING;

-- Trava: jogador não escolhe sub-raça bloqueada (fica em fichas.dados->>'sub_raca')
CREATE OR REPLACE FUNCTION tg_fichas_subraca_liberada() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_nova text := NULLIF(NEW.dados ->> 'sub_raca', '');
BEGIN
    IF is_gm() OR v_nova IS NULL THEN
        RETURN NEW;
    END IF;
    IF TG_OP = 'UPDATE'
       AND v_nova IS NOT DISTINCT FROM NULLIF(OLD.dados ->> 'sub_raca', '')
       AND NEW.raca IS NOT DISTINCT FROM OLD.raca THEN
        RETURN NEW;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM catalogo_subracas WHERE raca = NEW.raca AND nome = v_nova AND liberada) THEN
        RAISE EXCEPTION 'A sub-raça "%" não está liberada pelo Mestre.', v_nova;
    END IF;
    RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS trg_fichas_subraca ON fichas;
CREATE TRIGGER trg_fichas_subraca
    BEFORE INSERT OR UPDATE ON fichas
    FOR EACH ROW EXECUTE FUNCTION tg_fichas_subraca_liberada();
