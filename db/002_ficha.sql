-- =====================================================================
-- Gênesis: Ascension — Site do sistema
-- 002_ficha.sql — catálogos (classes, raças, cores, comidas), trava de
-- opções bloqueadas pelo GM e rolagem usando atributos totais da ficha.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. CATÁLOGOS
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS catalogo_classes (
    nome      text PRIMARY KEY,
    bonus_hp  int  NOT NULL,
    liberada  boolean NOT NULL DEFAULT true,   -- false = só o GM pode escolher
    ordem     int  NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS catalogo_racas (
    nome      text PRIMARY KEY,
    liberada  boolean NOT NULL DEFAULT true,
    ordem     int  NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS catalogo_cores (
    nome            text PRIMARY KEY,
    bonus_hp        int  NOT NULL,
    explicacao      text,
    emocao          text,
    resistencia_a   text,
    efeito_controle text,   -- planilha: tabela 1, "Efeito de Controle (falha no teste)"
    efeito_falha    text,   -- planilha: tabela 2, "Efeito de Controle (falha no teste)"
    ordem           int  NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS catalogo_comidas (
    id            bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nome          text NOT NULL,
    peso          numeric(6,2) NOT NULL DEFAULT 0,
    fome          int NOT NULL DEFAULT 0,
    sede          int NOT NULL DEFAULT 0,
    infelicidade  int NOT NULL DEFAULT 0
);

-- Todo mundo logado lê; só o GM altera
DO $$
DECLARE t text;
BEGIN
    FOREACH t IN ARRAY ARRAY['catalogo_classes','catalogo_racas','catalogo_cores','catalogo_comidas'] LOOP
        EXECUTE format('ALTER TABLE %I ENABLE ROW LEVEL SECURITY', t);
        EXECUTE format('GRANT SELECT, INSERT, UPDATE, DELETE ON %I TO authenticated', t);
        EXECUTE format('REVOKE ALL ON %I FROM anonymous', t);
        EXECUTE format('DROP POLICY IF EXISTS %I ON %I', t || '_ver', t);
        EXECUTE format('CREATE POLICY %I ON %I FOR SELECT TO authenticated USING (true)', t || '_ver', t);
        EXECUTE format('DROP POLICY IF EXISTS %I ON %I', t || '_gm', t);
        EXECUTE format('CREATE POLICY %I ON %I FOR ALL TO authenticated USING (is_gm()) WITH CHECK (is_gm())', t || '_gm', t);
    END LOOP;
END $$;

GRANT USAGE ON SEQUENCE catalogo_comidas_id_seq TO authenticated;

-- ---------------------------------------------------------------------
-- 2. TRAVA: jogador não escolhe classe/raça bloqueada
-- (o GM pode; e quem já tinha a opção antes do bloqueio não perde)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION tg_fichas_opcoes_liberadas() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
    IF is_gm() THEN
        RETURN NEW;
    END IF;

    IF NEW.classe IS NOT NULL
       AND (TG_OP = 'INSERT' OR NEW.classe IS DISTINCT FROM OLD.classe)
       AND NOT EXISTS (SELECT 1 FROM catalogo_classes WHERE nome = NEW.classe AND liberada) THEN
        RAISE EXCEPTION 'A classe "%" não está liberada pelo Mestre.', NEW.classe;
    END IF;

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

DROP TRIGGER IF EXISTS trg_fichas_opcoes ON fichas;
CREATE TRIGGER trg_fichas_opcoes
    BEFORE INSERT OR UPDATE ON fichas
    FOR EACH ROW EXECUTE FUNCTION tg_fichas_opcoes_liberadas();

-- ---------------------------------------------------------------------
-- 3. REGRAS DA FICHA NO BANCO (mesmas fórmulas do site)
--    Proficiência = 2 + nível/2, arredondado para baixo
--    Atributo total = base + bônus de todos os equipamentos
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION ficha_proficiencia(p_nivel int) RETURNS int
LANGUAGE sql IMMUTABLE AS $$
    SELECT floor(2 + p_nivel / 2.0)::int;
$$;

CREATE OR REPLACE FUNCTION ficha_atributo_total(p_dados jsonb, p_atributo text) RETURNS int
LANGUAGE sql IMMUTABLE AS $$
    SELECT floor(
        COALESCE((p_dados -> 'atributos' ->> p_atributo)::numeric, 0)
        + COALESCE((
            SELECT sum((e.value -> 'bonus' ->> p_atributo)::numeric)
            FROM jsonb_each(CASE WHEN jsonb_typeof(p_dados -> 'equipamentos') = 'object'
                                 THEN p_dados -> 'equipamentos' ELSE '{}'::jsonb END) e
            WHERE jsonb_typeof(e.value -> 'bonus') = 'object'
        ), 0)
    )::int;
$$;

-- rolar(): mesma assinatura do 001, agora com atributo total e proficiência pelo nível
CREATE OR REPLACE FUNCTION rolar(
    p_ficha_id    uuid,
    p_rotulo      text,
    p_qtd         int     DEFAULT 1,
    p_lados       int     DEFAULT 20,
    p_atributo    text    DEFAULT NULL,
    p_proficiente boolean DEFAULT false,
    p_bonus       int     DEFAULT 0
) RETURNS rolagens
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_ficha  fichas;
    v_uid    text := auth.user_id()::text;
    v_dados  int[] := '{}';
    v_attr   int := 0;
    v_prof   int := 0;
    v_mod    int;
    v_expr   text;
    v_linha  rolagens;
    i        int;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Não autenticado';
    END IF;
    SELECT * INTO v_ficha FROM fichas WHERE id = p_ficha_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Ficha não encontrada';
    END IF;
    IF v_ficha.dono_id <> v_uid AND NOT is_gm() THEN
        RAISE EXCEPTION 'Essa ficha não é sua';
    END IF;
    IF p_qtd NOT BETWEEN 1 AND 20 THEN
        RAISE EXCEPTION 'Quantidade de dados inválida (1 a 20)';
    END IF;
    IF p_lados NOT IN (2, 4, 6, 8, 10, 12, 20, 100) THEN
        RAISE EXCEPTION 'Dado inválido: d%', p_lados;
    END IF;
    IF p_bonus NOT BETWEEN -20 AND 20 THEN
        RAISE EXCEPTION 'Bônus fora do limite (-20 a 20)';
    END IF;
    IF p_atributo IS NOT NULL THEN
        IF p_atributo NOT IN ('FOR','DES','CON','INT','SAB','CAR') THEN
            RAISE EXCEPTION 'Atributo inválido: %', p_atributo;
        END IF;
        v_attr := ficha_atributo_total(v_ficha.dados, p_atributo);
    END IF;
    IF p_proficiente THEN
        v_prof := ficha_proficiencia(v_ficha.nivel);
    END IF;
    FOR i IN 1..p_qtd LOOP
        v_dados := v_dados || (1 + floor(random() * p_lados))::int;
    END LOOP;
    v_mod  := v_attr + v_prof + p_bonus;
    v_expr := format('%sd%s', p_qtd, p_lados)
           || CASE WHEN p_atributo IS NOT NULL THEN format(' + %s(%s)', p_atributo, v_attr) ELSE '' END
           || CASE WHEN p_proficiente THEN format(' + PROF(%s)', v_prof) ELSE '' END
           || CASE WHEN p_bonus <> 0 THEN format(' %s %s', CASE WHEN p_bonus > 0 THEN '+' ELSE '-' END, abs(p_bonus)) ELSE '' END;
    INSERT INTO rolagens (ficha_id, user_id, rotulo, expressao, dados, modificador, total)
    VALUES (p_ficha_id, v_uid, left(p_rotulo, 120), v_expr, v_dados, v_mod,
            (SELECT sum(d) FROM unnest(v_dados) d)::int + v_mod)
    RETURNING * INTO v_linha;
    RETURN v_linha;
END $$;

REVOKE ALL ON FUNCTION rolar(uuid, text, int, int, text, boolean, int) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION rolar(uuid, text, int, int, text, boolean, int) TO authenticated;

-- ---------------------------------------------------------------------
-- 4. DADOS INICIAIS (da planilha). Necromante começa bloqueada.
-- ---------------------------------------------------------------------
-- Dados gerados a partir de Ficha_Genesis_2.4.xlsx

INSERT INTO catalogo_classes (nome, bonus_hp, liberada, ordem) VALUES
  ('Selvagem', 10, true, 1),
  ('Feiticeiro', 6, true, 2),
  ('Necromante', 8, false, 3),
  ('Caçador', 8, true, 4),
  ('Guardião', 12, true, 5),
  ('Bardo', 6, true, 6),
  ('Ladino', 8, true, 7)
ON CONFLICT (nome) DO NOTHING;

INSERT INTO catalogo_racas (nome, liberada, ordem) VALUES
  ('Híbrido', true, 1),
  ('Dakar', true, 2),
  ('Vampiro', true, 3),
  ('Revenant', true, 4),
  ('Fada', true, 5),
  ('Humano', true, 6),
  ('Anjo', true, 7),
  ('Thal’vorae', true, 8),
  ('Anão', true, 9),
  ('Draconiano', true, 10),
  ('Elfo', true, 11),
  ('Yokai', true, 12)
ON CONFLICT (nome) DO NOTHING;

INSERT INTO catalogo_cores (nome, bonus_hp, explicacao, resistencia_a, efeito_controle, emocao, efeito_falha, ordem) VALUES
  ('Prata Harmoniosa', 2, 'Esperança e resiliência.', 'Trevas', 'Desesperançado — desvantagem em todos os testes de resistência por 1 turno', 'Esperança e resiliência', 'Desesperança Total — desvantagem em todos os testes de resistência; se cair abaixo de 50% PV, não pode mais recuperar PV enquanto durar', 1),
  ('Preto Vanta', 1, 'Mistério e poder, com leve aumento na resistência.', 'Psíquico', 'Confuso — age de forma aleatória no próximo turno (Mestre decide)', 'Mistério e poder', 'Desmascarado — não pode se esconder ou ficar invisível; todos os ataques contra ele têm vantagem', 2),
  ('Branco Sagrado', 3, 'Misericórdia e paz, conferindo alta resistência física e espiritual.', 'Necrótico', 'Pacificado — não consegue atacar você (nem aliados a até 3m de você) por 1 turno', 'Misericórdia e paz', 'Fúria Profana — obrigado a atacar a criatura mais próxima; cura mágica recebida vira dano do mesmo valor', 3),
  ('Rosa Estelar', 1, 'Amor e vulnerabilidade emocional, com bônus modesto.', 'Psíquico', 'Enamorado — desvantagem em ataques contra você por 1 turno', 'Amor e vulnerabilidade', 'Frieza Absoluta — não pode ser alvo de cura de aliados; desvantagem em testes de Carisma', 4),
  ('Roxo Maníaco', 1, 'Luxúria e desejo, equilibrando força e fragilidade.', 'Charme', 'Obcecado — é forçado a atacar você preferencialmente, se possível', 'Luxúria e desejo', 'Apatia Total — não pode usar ações bônus; desvantagem em Iniciativa', 5),
  ('Verde Incansável', 2, 'Determinação e crescimento, aumentando resistência.', 'Veneno', 'Exausto — desvantagem em testes físicos (Força, Destreza, Constituição) por 1 turno', 'Determinação e crescimento', 'Estagnação — deslocamento reduzido a 0; desvantagem em testes de resistência contra controle', 6),
  ('Cinza Nebuloso', 1, 'Egoísmo e independência, reduzindo preocupação com saúde.', 'Controle Mental', 'Isolado — não pode receber vantagem de aliados por 1 turno', 'Egoísmo e independência', 'Dependência Forçada — não pode se afastar mais de 3m do aliado mais próximo', 7),
  ('Azul Lunar', 2, 'Obediência e disciplina, promovendo resistência e controle.', 'Charme', 'Subjugado — obrigado a atacar a criatura mais próxima (mesmo que seja aliado)', 'Obediência e disciplina', 'Rebeldia Descontrolada — deve atacar um alvo aleatório em alcance (incluindo aliados)', 8),
  ('Vermelho Escarlate', 3, 'Raiva e fúria, concedendo grande vitalidade para suportar combates intensos.', 'Fogo', 'Enfurecido — obrigado a atacar a criatura mais próxima com toda sua força (perde controle tático)', 'Raiva e fúria', 'Calma Forçada — não pode causar dano crítico; seus ataques causam metade do dano', 9),
  ('Amarelo Gritante', 1, 'Tristeza e desespero, enfraquecendo resistência física.', 'Necrótico', 'Deprimido — não pode usar reações por 1 turno', 'Tristeza e desespero', 'Vazio Emocional — não pode ser alvo de buffs, inspiração ou efeitos de moral de aliados', 10),
  ('Laranja Borrado', 1, 'Medo e vontade, equilibrando vulnerabilidade e determinação.', 'Medo', 'Amedrontado — não pode se aproximar de você por 1 turno', 'Medo e vontade', 'Paralisia da Vontade — perde a ação bônus e a reação enquanto durar', 11),
  ('Octarina Exaltada', 2, 'Misticismo e perpetuidade, conferindo grande vantagem em resistência.', 'Arcano', 'Instável — sofre 1d4 de dano mágico aleatório no início do turno dele', 'Misticismo e perpetuidade', 'Dissonância Arcana — toda magia que tentar lançar tem 25% de chance de falhar automaticamente', 12),
  ('Espelhado Invertido', 1, 'Loucura e compreensão, aumentando vulnerabilidade física devido à instabilidade.', 'Psíquico (perde Sanidade em vez de resistir)', 'Errático — ao atacar, tem 50% de chance de mudar de alvo aleatoriamente', 'Loucura e compreensão', 'Lucidez Forçada — perde todos os bônus ligados à sua instabilidade e sofre 2d6 de perda de Sanidade imediatamente', 13),
  ('Metálico Bruto', 3, 'Soberania e justiça, promovendo força e resistência física.', 'Físico', 'Julgado — desvantagem em ataques contra qualquer aliado seu na área', 'Soberania e justiça', 'Anarquia — não pode receber ordens/comandos de aliados; ataques contra aliados próprios têm vantagem', 14),
  ('Dourado', 2, 'Felicidade e honra, conferindo boa resistência devido à confiança e otimismo.', 'Psíquico/Medo', 'Cego — não enxerga por 1 turno', 'Felicidade e honra', 'Desespero Absoluto — desvantagem em todos os testes; não pode recuperar PV de forma alguma enquanto durar', 15)
ON CONFLICT (nome) DO NOTHING;

INSERT INTO catalogo_comidas (nome, peso, fome, sede, infelicidade)
SELECT * FROM (VALUES
  ('Lata de Feijão', 1, -70, 0, 0),
  ('Chili enlatado', 1, -55, 0, 0),
  ('Milho em conserva', 1, -35, -10, 0),
  ('Carne Enlatada', 1, -25, 0, 0),
  ('Coquetel de frutas enlatadas', 1, -15, 0, 0),
  ('Sopa de cogumelos enlatados', 1, -30, -10, 0),
  ('Pêssegos em calda', 1, -15, 0, 0),
  ('Ervilhas enlatadas', 1, -15, -10, 0),
  ('Abacaxi enlatado', 1, -15, 0, 0),
  ('Batata enlatada', 1, -50, -10, 0),
  ('Sardinha enlatada', 1, -30, 0, 0),
  ('Sopa enlatada', 1, -70, -10, 0),
  ('Espaguete enlatado bolonhês', 1, -50, 0, 0),
  ('Tomate enlatado', 1, -15, -25, 0),
  ('Atum enlatado', 1, -15, 0, 0),
  ('Comida de cão', 0.5, -30, 0, 0),
  ('Jarra de pimentão', 0.5, -30, -20, 0),
  ('Jarro de brócolis', 0.5, -30, -20, 0),
  ('Jarro de repolho', 0.5, -30, -20, 0),
  ('Jarro de cenouras', 0.5, -30, -20, 0),
  ('Jarro de berinjelas', 0.5, -30, -20, 0),
  ('Jarra de alho -poró', 0.5, -30, -20, 0),
  ('Jarra de batatas', 0.5, -30, -20, 0),
  ('Jarro de rabanetes', 0.5, -30, -20, 0),
  ('Jarro de tomates', 0.5, -35, -20, 0),
  ('Ovo cozido', 0.1, -30, 0, 0),
  ('Tigela de feijão', 1, -25, 0, 0),
  ('Tigela de cereal', 1, -50, -20, 0),
  ('Tigela de aveia', 1, -50, 0, 0),
  ('Tigela de pasta', 1, -70, 0, 0),
  ('Tigela de arroz', 1, -70, 0, 0),
  ('Tigela de sopa', 1, -70, -25, 0),
  ('Tigela de carne moida', 1, -50, 0, 0),
  ('Massa de pao', 1.5, -30, 0, 0),
  ('Massa de bolo', 1.5, -20, 0, 0),
  ('Bolo', 2, -100, 0, 0),
  ('Fatia de bolo', 0.2, -25, 0, 0),
  ('Sushi', 0.1, -10, 0, 0),
  ('Anéis de cebola fritos', 0.1, -10, 0, 0),
  ('Camarão frito', 0.1, -40, 0, 0),
  ('Molho', 0.2, -20, 0, 0),
  ('Abobora', 1, -20, 0, 0),
  ('Maki', 0.1, -20, 0, 0),
  ('Muffin', 0.1, -35, 0, 0),
  ('Banda de assadeira de muffin', 1.5, -100, 0, 0),
  ('Miojo', 1, -50, 0, 0),
  ('Massa de torta', 0.3, -10, 0, 0),
  ('Torta crua', 0.5, -30, 0, 0),
  ('Pedaço de torta pronta', 0.5, -50, 0, 0),
  ('Ovo escalfado', 0.1, -10, 0, 0),
  ('Ovo mexido', 0.1, -40, 0, 0),
  ('Hambúrger', 0.3, -25, 0, 0),
  ('Burrito', 0.1, -10, 0, 0),
  ('Bolo recheado', 0.2, -100, 0, 0),
  ('Bebida quente', 0.5, -10, -70, 0),
  ('Bandeja de assadeira muffin', 1.5, -100, 0, 0),
  ('Omelete', 0.1, -50, 0, 0),
  ('Panquecas', 0.3, -50, 0, 0),
  ('Pasta (panela)', 5, -100, 0, 0),
  ('Macarrão (panela)', 5, -100, 0, 0),
  ('Torta', 1, -100, 0, 0),
  ('(Panela de cozinha) arroz', 5, -100, 0, 0),
  ('Arroz porção', 1, -50, 0, 0),
  ('Vegetais assados', 1.3, -50, 0, 0),
  ('Salada', 0.5, -30, 0, 0),
  ('Salada (fruta)', 0.7, -60, 0, 0),
  ('Sanduíche (pão)', 0.2, -50, 0, 0),
  ('Sanduíche (baguete)', 0.2, -35, 0, 0),
  ('Sopa', 4, -70, 0, 0),
  ('Ensopado', 4, -70, 0, 0),
  ('Batata frita', 1.2, -30, 0, 0),
  ('Batata assada', 1.2, -50, 0, 0),
  ('Taco', 0.3, -20, 0, 0),
  ('Waffles', 0.3, -20, 0, 0),
  ('Açúcar mascavo', 0.6, -10, 0, 0),
  ('Molho picante', 0.2, -5, 0, 0),
  ('Ketchup', 0.2, -5, 0, 0),
  ('Xarope', 0.2, -30, 0, 0),
  ('Marinara', 0.2, -10, 0, 0),
  ('Maionese', 0.5, -5, 0, 0),
  ('Mostarda', 0.2, -5, 0, 0),
  ('Azeite', 0.2, -5, 0, 0),
  ('Pimenta', 0.2, -10, 0, 0),
  ('Vinagrete', 0.2, -20, 0, 0),
  ('Sal', 0.2, -5, 0, 0),
  ('Molho', 0.2, -5, -50, 0),
  ('Açúcar', 0.6, -5, 0, 0),
  ('Óleo vegetal', 0.2, -5, 0, 0),
  ('Wasabi', 0.2, -5, 0, 0),
  ('Garrafa de cerveja', 0.4, -20, -70, 0),
  ('Lata de cerveja', 0.3, -10, -70, 0),
  ('Alvejante', 0.3, -20, 0, 0),
  ('Bourbon', 0.7, -20, 0, 0),
  ('Café', 1, -10, -50, 0),
  ('Chá', 0.5, -10, -50, 0),
  ('Caixa de suco', 0.1, -10, -100, 0),
  ('Leite', 1, -30, -60, 0),
  ('Refrigerante de laranja', 0.8, -5, -50, 0),
  ('Pop', 0.3, -5, -50, 0),
  ('Vinho tinto', 1, -10, -60, 0),
  ('Vinho branco', 1, -10, -60, 0),
  ('Bacon', 0.3, -12, 0, 0),
  ('Pedaços de bacon', 0.1, -15, 0, 0),
  ('Rashers de bacon', 0.1, -15, 0, 0),
  ('Mortadela', 0.1, -30, 0, 0),
  ('Carne seca', 0.2, -15, 0, 0),
  ('Frango', 0.3, -35, 0, 0),
  ('Pé de galinha', 0.1, -12, 0, 0),
  ('Bastão de carne desidratada', 0.1, -10, 0, 0),
  ('Ovo', 0.1, -10, 0, 0),
  ('Carton de ovo', 1, -50, 0, 0),
  ('Carne de sapo', 0.2, -10, 0, 0),
  ('presunto', 1, -60, 0, 0),
  ('Fatia de presunto', 0.2, -10, 0, 0),
  ('Patty de carne', 0.3, -40, 0, 0),
  ('Carne moida', 0.3, -40, 0, 0),
  ('Costeletas de carneiro', 0.3, -30, 0, 0),
  ('Pepperoni', 0.1, -20, 0, 0),
  ('Costelinha de porco', 0.3, -30, 0, 0),
  ('Salame', 0.1, -20, 0, 0),
  ('Salsicha', 0.1, -20, 0, 0),
  ('Bife', 0.3, -40, 0, 0),
  ('tofu', 0.3, -10, 0, 0),
  ('Graves', 1.1, -15, 0, 0),
  ('Peixe-gato', 0.4, -15, 0, 0),
  ('Tipo de peixe', 0.4, -15, 0, 0),
  ('Lagostim', 0.2, -10, 0, 0),
  ('Filé de peixe', 0.2, -25, 0, 0),
  ('Espetinho', 0.1, -10, 0, 0),
  ('Pequeno peixe de isca', 0.1, -5, 0, 0),
  ('Lagosta', 0.4, -40, 0, 0),
  ('Ostras', 0.1, -5, 0, 0),
  ('Poleiro', 0.4, -15, 0, 0),
  ('Pique', 0.4, -15, 0, 0),
  ('Salmão', 0.3, -30, 0, 0),
  ('Camarão', 0.1, -10, 0, 0),
  ('Lula', 0.2, -30, 0, 0),
  ('Lula Calamari', 0.1, -10, 0, 0),
  ('Sunfish', 0.4, -15, 0, 0),
  ('Truta', 0.4, -15, 0, 0),
  ('Maçã', 0.2, -15, 0, 0),
  ('Banana', 0.2, -17, 0, 0),
  ('baga', 0.1, -10, 0, 0),
  ('Cereja', 0.3, -10, 0, 0),
  ('Toranja', 0.3, -20, 0, 0),
  ('Uvas', 0.2, -15, 0, 0),
  ('Limão', 0.2, -10, 0, 0),
  ('Lima', 0.2, -10, 0, 0),
  ('Manga', 0.3, -20, 0, 0),
  ('Laranja', 0.2, -12, -20, 0),
  ('Pêssego', 0.2, -12, 0, 0),
  ('Pera', 0.2, -15, 0, 0),
  ('Abacaxi', 0.3, -25, 0, 0),
  ('Morangos', 0.1, -10, 0, 0),
  ('Melancia', 3, -60, -40, 0),
  ('Pedaços de melancia', 0.6, -30, 0, 0),
  ('Fatia de melancia', 0.3, -10, 0, 0),
  ('Bagel', 0.1, -10, 0, 0),
  ('Baguete', 0.3, -30, 0, 0),
  ('Pão', 0.3, -30, 0, 0),
  ('Fatias de pão', 0.1, -10, 0, 0),
  ('Lata de aveia', 0.8, -50, 0, 0),
  ('Cereal', 0.2, -40, 0, 0),
  ('Pão de milho', 0.1, -10, 0, 0),
  ('Biscoitos', 0.1, -10, 0, 0),
  ('Croissant', 0.1, -10, 0, 0),
  ('Macarrão seco ramen', 0.2, -15, 0, 0),
  ('Farinha', 1, -5, 0, 0),
  ('Crackers de Graham', 0.1, -5, 0, 0),
  ('Barra de granola', 0.2, -15, 0, 0),
  ('Pipoca instantânea', 0.3, -10, 0, 0),
  ('Massa', 2, -60, 0, 0),
  ('Bagel de papoula', 0.1, -10, 0, 0),
  ('Arroz', 2, -60, 0, 0),
  ('Papel de arroz', 0.1, -5, 0, 0),
  ('Bagel de gergelim', 0.1, -10, 0, 0),
  ('Casca de taco', 0.1, -5, 0, 0),
  ('Tortilha', 0.1, -5, 0, 0),
  ('Tortilha Chips', 0.2, -15, 0, 0),
  ('Bolacha', 0.1, -15, 0, 0),
  ('Fatia de bolo de floresta negra', 0.2, -10, 0, 0),
  ('Alcaçuz preto', 0.1, -5, 0, 0),
  ('Fatia de bolo', 0.2, -5, 0, 0),
  ('Cane de doces', 0.2, -10, 0, 0),
  ('Pacote de doces', 0.6, -20, 0, 0),
  ('Fatia de bolo de cenoura', 0.2, -30, 0, 0),
  ('Fatia de bolo de queijo', 0.2, -30, 0, 0),
  ('Salgadinhos', 0.2, -15, 0, 0),
  ('Chocolate', 0.2, -15, 0, 0),
  ('Pão de chocolate', 0.1, -30, 0, 0),
  ('Fatia de bolo de chocolate', 0.2, -30, 0, 0),
  ('Chips de chocolate', 0.1, -5, 0, 0),
  ('Biscoito de chocolate', 0.1, -5, 0, 0),
  ('Donut de chocolate', 0.1, -5, 0, 0),
  ('Rolo de canela', 0.1, -10, 0, 0),
  ('Bolacha', 0.1, -5, 0, 0),
  ('Bolinho', 0.2, -20, 0, 0),
  ('Rosquinha', 0.1, -5, 0, 0),
  ('Donut fosco', 0.1, -5, 0, 0),
  ('Muffin de frutas', 0.1, -5, 0, 0),
  ('Sorvete', 0.2, -30, 0, 0),
  ('Sorvete de Casquinha', 0.2, -25, 0, 0),
  ('Congestão', 0.1, -10, 0, 0),
  ('Donut de geléia', 0.1, -5, 0, 0),
  ('Pirulito', 0.1, -5, 0, 0),
  ('Marshmallow', 0.1, -5, 0, 0),
  ('Candy de hortelã', 0.1, -5, 0, 0),
  ('Doce de leite', 0.1, -10, 0, 0),
  ('Cookie de aveia', 0.1, -5, 0, 0),
  ('Hortelã -pimenta', 0.2, -10, 0, 0),
  ('Fatia de torta de abóbora', 0.5, -30, 0, 0),
  ('Bread de framboesa', 0.1, -5, 0, 0),
  ('Alcaçuz vermelho', 0.1, -5, 0, 0),
  ('Fatia de bolo de veludo vermelho', 0.2, -30, 0, 0),
  ('Cookie Shortbread', 0.1, -5, 0, 0),
  ('Smore', 0.1, -10, 0, 0),
  ('Fatia de bolo de morango', 0.2, -8, 0, 0),
  ('Bicarbonato de sódio', 0.3, -1, 0, 0),
  ('Manteiga', 0.3, -25, 0, 0),
  ('Hambúrguer', 0.3, -25, 0, 0),
  ('Queijo', 0.3, -15, 0, 0),
  ('Sanduiche de queijo', 0.3, -50, 0, 0),
  ('Nuggets de frango', 0.2, -10, 0, 0),
  ('Cacau em pó', 0.2, -10, 0, 0),
  ('Café solúvel', 1, -30, 60, 0),
  ('Cone', 0.1, -5, 0, 0),
  ('Corndog', 0.1, -10, 0, 0),
  ('Sushi de ovo', 0.1, -10, 0, 0),
  ('Frango frito', 0.1, -15, 0, 0),
  ('Peixe frito', 0.2, -30, 0, 0),
  ('Ostras fritas', 0.1, -5, 0, 0),
  ('Tofu frito', 0.3, -15, 0, 0),
  ('Fritas', 0.4, -10, 0, 0),
  ('Geléia de frutas', 0.2, -30, 0, 0),
  ('Mistura de molho', 0.1, -5, 0, 0),
  ('guacamole', 0.1, -5, 0, 0),
  ('Chiclete', 0.1, -1, 0, 0),
  ('Querida', 0.4, -20, 0, 0),
  ('Cachorro-quente', 0.3, -20, 0, 0),
  ('Macarrão com queijo', 0.5, -40, 0, 0),
  ('Marmelada', 0.2, -30, 0, 0),
  ('Bolinho de carne', 0.1, -10, 0, 0),
  ('Pão de vapor de carne', 0.1, -15, 0, 0),
  ('Onigiri', 0.1, -10, 0, 0),
  ('Mix de panquecas', 0.1, -5, 0, 0),
  ('Panquecas', 0.3, -20, 0, 0),
  ('Manteiga de amendoim', 0.3, -25, 0, 0),
  ('Sanduíche de manteiga de amendoim', 0.4, -40, 0, 0),
  ('Amendoim', 0.2, -10, 0, 0),
  ('Perogias', 0.1, -5, 0, 0),
  ('Pedaço de torta', 0.5, -30, 0, 0),
  ('Pizza', 0.3, -25, 0, 0),
  ('Panquecas de batata', 0.1, -15, 0, 0),
  ('Queijo processado', 0.3, -5, 0, 0),
  ('Feijão frito', 0.2, -10, 0, 0),
  ('Bolinho de camarão', 0.1, -15, 0, 0),
  ('Rolinho primavera', 0.1, -20, 0, 0),
  ('Sementes de girassol', 0.1, -5, 0, 0),
  ('Saquinho de chá', 0.1, -5, 0, 0),
  ('Marmita', 0.4, -20, 0, 0),
  ('Vinagre', 0.3, -5, 0, 0),
  ('Waffles', 0.3, -15, 0, 0),
  ('Iogurte', 0.3, -10, 0, 0),
  ('Abacate', 0.3, -15, 0, 0),
  ('Pimentão', 0.2, -5, 0, 0),
  ('Feijões pretos', 0.1, -30, 0, 0),
  ('Brócolis', 0.2, -5, 0, 0),
  ('Repolho', 0.2, -25, 0, 0),
  ('Cenouras', 0.2, -10, 0, 0),
  ('Milho', 0.2, -10, 0, 0),
  ('Daikon', 0.2, -10, 0, 0),
  ('Feijão preto seco', 2, -60, 0, 0),
  ('Grão de bico secos', 2, -60, 0, 0),
  ('Ervilhas secas', 2, -60, 0, 0),
  ('Lentilhas secas', 2, -60, 0, 0),
  ('Ervilhas secas', 2, -60, 0, 0),
  ('Feijão branco seco', 2, -60, 0, 0),
  ('Edamame', 0.1, -5, 0, 0),
  ('Beringela', 0.2, -15, 0, 0),
  ('Gengibre em conserva', 0.1, -5, 0, 0),
  ('Habanero', 0.1, -2, 0, 0),
  ('Pimenta jalapeno', 0.1, -2, 0, 0),
  ('Alho-poró', 0.2, -5, 0, 0),
  ('Alface', 0.7, -15, 0, 0),
  ('Cogumelo', 0.2, -10, 0, 0),
  ('Cebola', 0.2, -10, 0, 0),
  ('Anéis de cebola', 0.1, -5, 0, 0),
  ('Ervilhas', 0.6, -20, 0, 0),
  ('Picles', 0.1, -5, 0, 0),
  ('Batata', 0.2, -25, 0, 0),
  ('Abóbora', 1, -40, 0, 0),
  ('Rabanete', 0.1, -5, 0, 0),
  ('Algas marinhas', 0.2, -5, 0, 0),
  ('Tomate', 0.2, -10, 0, 0),
  ('Abobrinha', 0.3, -10, 0, 0),
  ('Água', 1, 0, -100, 0)
) AS v(nome, peso, fome, sede, infelicidade)
WHERE NOT EXISTS (SELECT 1 FROM catalogo_comidas);

