-- Gênesis: Ascension — 014_limpar_rolagens.sql
-- Botão "Limpar Rolagens" (só GM). Substituído pelo 015: apaga só as rolagens do chat.
-- Conversas e handouts ficam.
CREATE OR REPLACE FUNCTION limpar_rolagens() RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_n integer;
BEGIN
    IF NOT is_gm() THEN
        RAISE EXCEPTION 'Só o Mestre pode limpar as rolagens';
    END IF;
    DELETE FROM mensagens WHERE tipo = 'rolagem';
    GET DIAGNOSTICS v_n = ROW_COUNT;
    DELETE FROM rolagens;
    RETURN v_n;
END $$;

REVOKE ALL ON FUNCTION limpar_rolagens() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION limpar_rolagens() TO authenticated;
