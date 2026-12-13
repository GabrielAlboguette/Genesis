namespace Genesis.Web.Models;

/// <summary>
/// Fórmulas da Ficha_Genesis_2.4.xlsx. Regra da mesa: arredonda PARA BAIXO, exceto o HP, que arredonda PARA CIMA.
/// </summary>
public sealed class FichaCalculo(Ficha ficha, int bonusHpClasse, int bonusHpCor)
{
    private FichaDados D => ficha.Dados;

    public int Nivel => Math.Max(1, ficha.Nivel);

    /// <summary>Soma de um bônus em todos os equipamentos.</summary>
    public int BonusItens(string chave) =>
        D.Equipamentos.Values.Sum(e => e?.Bonus?.GetValueOrDefault(chave) ?? 0);

    public int Base(string atributo) => D.Atributos.GetValueOrDefault(atributo, 1);

    public int Total(string atributo) => Base(atributo) + BonusItens(atributo);

    /// <summary>2 + nível ÷ 2</summary>
    public int Proficiencia => Baixo(2 + Nivel / 2.0);

    /// <summary>15 + nível×3 + extras − pontos gastos (cada atributo começa em 1, por isso +6)</summary>
    public int PontosRestantes =>
        15 + Nivel * 3 + D.PontosExtras - Regras.Atributos.Sum(a => Base(a.Sigla)) + 6;

    /// <summary>Bônus de HP da classe + bônus de HP da Cor ("HP Total Base" da planilha)</summary>
    public int HpBaseTabela => bonusHpClasse + bonusHpCor;

    /// <summary>(HP base ÷ 2 × nível) + CON BASE × 2 + bônus + HP dos itens — o HP arredonda PARA CIMA</summary>
    public int HpMaximo => Cima(HpBaseTabela / 2.0 * Nivel + Base("CON") * 2 + D.HpBonus + BonusItens("HP"));

    public int HpAtual => HpMaximo - D.HpDano;

    /// <summary>10 + nível ÷ 2 + CON TOTAL ÷ 1,3 (arredonda para baixo) + Resistência dos equipamentos</summary>
    public int Resistencia => Baixo(10 + Nivel / 2.0 + Total("CON") / 1.3) + BonusItens("RESISTENCIA");

    /// <summary>DES total ÷ 2 + nível</summary>
    public int Iniciativa => Baixo(Total("DES") / 2.0 + Nivel);

    /// <summary>100 − perdas + bônus</summary>
    public int Sanidade => 100 - D.SanidadePerda + D.SanidadeBonus;

    public int BarreiraMaxima => BonusItens("BARREIRA") + D.BarreiraBonus;

    public int BarreiraAtual => BarreiraMaxima - D.BarreiraDano;

    public bool Proficiente(string pericia) => D.Pericias.Contains(pericia);

    /// <summary>Atributo total + Proficiência (se marcada)</summary>
    public int Pericia(Regras.Pericia p) => Total(p.Atributo) + (Proficiente(p.Nome) ? Proficiencia : 0);

    public int PercepcaoPassiva => Pericia(Regras.Pericias.First(p => p.Nome == "Percepção"));

    public decimal PesoItens => D.Inventario.Sum(i => i.Quantidade * i.PesoUnitario);

    public decimal PesoTotal => PesoItens + D.PesoPersonagem;

    private static int Baixo(double valor) => (int)Math.Floor(valor + 1e-9);

    private static int Cima(double valor) => (int)Math.Ceiling(valor - 1e-9);
}
