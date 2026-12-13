-- =====================================================================
-- Gênesis: Ascension — Site do sistema
-- 003_racas_livro.sql — raças que existem no livro (Homebrewery) mas não
-- estavam na planilha 2.4.
-- =====================================================================

INSERT INTO catalogo_racas (nome, liberada, ordem) VALUES
  ('Alvorion', true, 13),
  ('Echo', true, 14)
ON CONFLICT (nome) DO NOTHING;
