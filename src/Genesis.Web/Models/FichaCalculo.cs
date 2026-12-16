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

    /// <summary>Bônus passivos das Habilidades únicas (ex.: "Força de Aquiles: +5 FOR").</summary>
    public int BonusUnicas(string chave) =>
        D.HabilidadesUnicas.Sum(h => h.Bonus?.GetValueOrDefault(chave) ?? 0);

    /// <summary>Equipamentos + habilidades únicas.</summary>
    public int BonusPassivo(string chave) => BonusItens(chave) + BonusUnicas(chave);

    /// <summary>"Aumento no Valor de Habilidade" da raça e da sub-raça.</summary>
    public Dictionary<string, int> BonusRacialAtual => BonusRacial.Calcular(ficha.Raca, D.SubRaca, D.EscolhasRaciais);

    public int BonusRaca(string atributo) => BonusRacialAtual.GetValueOrDefault(atributo);

    public int Total(string atributo) => Base(atributo) + BonusRaca(atributo) + BonusPassivo(atributo);

    // ---------- Armadura pesada e feats com efeito automático ----------

    /// <summary>A armadura equipada está marcada como pesada.</summary>
    public bool ArmaduraPesada =>
        D.Equipamentos.TryGetValue("armadura", out var a) && a is { Pesada: true };

    public bool TemFeat(string id) => D.Feats.Contains(id);

    /// <summary>Brutamontes: +2 de HP por nível (+4 com armadura pesada), retroativo.</summary>
    public int HpDeFeats => TemFeat(EfeitosFeat.Brutamontes) ? (ArmaduraPesada ? 4 : 2) * Nivel : 0;

    /// <summary>Sempre Preparado: Proficiência na Iniciativa.</summary>
    public int IniciativaDeFeats => TemFeat(EfeitosFeat.SemprePreparado) ? Proficiencia : 0;

    /// <summary>Perícias que os feats tornam proficientes.</summary>
    public IEnumerable<string> PericiasDeFeats =>
        EfeitosFeat.Pericias.Where(x => TemFeat(x.Key)).Select(x => x.Value);

    /// <summary>Motivo de um feat escolhido não estar funcionando agora (ou nulo).</summary>
    public string? FeatInativo(string id) => EfeitosFeat.Inativo(id, ArmaduraPesada);

    /// <summary>2 + nível ÷ 2</summary>
    public int Proficiencia => Baixo(2 + Nivel / 2.0);

    /// <summary>15 + nível×3 + extras − pontos gastos (cada atributo começa em 1, por isso +6)</summary>
    public int PontosRestantes =>
        15 + Nivel * 3 + D.PontosExtras - Regras.Atributos.Sum(a => Base(a.Sigla)) + 6;

    /// <summary>Bônus de HP da classe + bônus de HP da Cor ("HP Total Base" da planilha)</summary>
    public int HpBaseTabela => bonusHpClasse + bonusHpCor;

    /// <summary>(HP base ÷ 2 × nível) + CON TOTAL × 2 + bônus + HP dos itens — o HP arredonda PARA CIMA.
    /// CON total = base + itens + habilidades únicas (antes era só a CON base).</summary>
    public int HpMaximo => Cima(HpBaseTabela / 2.0 * Nivel + Total("CON") * 2 + D.HpBonus + BonusPassivo("HP") + HpDeFeats);

    public int HpAtual => HpMaximo - D.HpDano;

    /// <summary>10 + nível ÷ 2 + CON TOTAL ÷ 1,3 (arredonda para baixo) + Resistência dos equipamentos</summary>
    /// <summary>10 + nível ÷ 2 + CON total ÷ 1,3 + bônus − 2 por nível de Sede</summary>
    public int Resistencia => Baixo(10 + Nivel / 2.0 + Total("CON") / 1.3) + BonusPassivo("RESISTENCIA") + Sobrevivencia.PenalidadeResistencia(D);

    /// <summary>DES total ÷ 2 + nível</summary>
    public int Iniciativa => Baixo(Total("DES") / 2.0 + Nivel) + IniciativaDeFeats + BonusUnicas("INICIATIVA") + Sobrevivencia.PenalidadeIniciativa(D);

    /// <summary>Movimento (metade com Exaustão 3)</summary>
    public int Movimento => Sobrevivencia.Movimento(D);

    /// <summary>100 − perdas + bônus</summary>
    public int Sanidade => 100 - D.SanidadePerda + D.SanidadeBonus + BonusUnicas("SANIDADE");

    public int BarreiraMaxima => BonusPassivo("BARREIRA") + D.BarreiraBonus;

    public int BarreiraAtual => BarreiraMaxima - D.BarreiraDano;

    public bool Proficiente(string pericia) => D.Pericias.Contains(pericia) || PericiasDeFeats.Contains(pericia);

    /// <summary>Proficiência vinda de um feat (não dá para desmarcar na ficha).</summary>
    public bool ProficienteDeFeat(string pericia) => PericiasDeFeats.Contains(pericia);

    /// <summary>Atributo total + Proficiência (se marcada)</summary>
    public int Pericia(Regras.Pericia p) => Total(p.Atributo) + (Proficiente(p.Nome) ? Proficiencia : 0);

    public int PercepcaoPassiva => Pericia(Regras.Pericias.First(p => p.Nome == "Percepção"));

    public decimal PesoItens => D.Inventario.Sum(i => i.Quantidade * i.PesoUnitario);

    public decimal PesoTotal => PesoItens + D.PesoPersonagem;

    private static int Baixo(double valor) => (int)Math.Floor(valor + 1e-9);

    private static int Cima(double valor) => (int)Math.Ceiling(valor - 1e-9);
}


/// <summary>Feats com efeito automático na ficha e as regras de armadura pesada.</summary>
public static class EfeitosFeat
{
    public const string Brutamontes = "feat-feats-brutamontes";
    public const string SemprePreparado = "feat-feats-sempre-preparado";
    public const string MoverSeComOVento = "feat-feats-mover-se-com-o-vento";
    public const string Indestrutivel = "feat-feats-indestrutivel";

    /// <summary>Feats que dão proficiência numa perícia da ficha.</summary>
    public static readonly Dictionary<string, string> Pericias = new()
    {
        ["feat-feats-detective"] = "Investigação",
        ["feat-feats-visao-verdadeira"] = "Percepção",
        ["feat-feats-forjador-de-batalha"] = "Forja",
        ["feat-feats-chefe-de-cozinha"] = "Culinária",
        ["feat-feats-venomancer"] = "Venomancer",
    };

    /// <summary>Feats que não podem ser escolhidos usando armadura pesada.</summary>
    public static readonly HashSet<string> ProibidosComPesada = [MoverSeComOVento];

    /// <summary>Feats que só funcionam com armadura pesada.</summary>
    public static readonly HashSet<string> SoComPesada = [Indestrutivel];

    public static string? Inativo(string id, bool pesada) =>
        ProibidosComPesada.Contains(id) && pesada ? "Inativo: não funciona com armadura pesada."
        : SoComPesada.Contains(id) && !pesada ? "Inativo: só funciona com armadura pesada."
        : null;

    /// <summary>Motivo para não deixar escolher o feat agora (ou nulo).</summary>
    public static string? Bloqueio(string id, bool pesada) =>
        ProibidosComPesada.Contains(id) && pesada ? "(não pode com armadura pesada)" : null;

    /// <summary>Resumo do efeito automático, para mostrar no cartão do feat.</summary>
    public static string? Resumo(string id) => id switch
    {
        Brutamontes => "Automático: +2 HP por nível (+4 com armadura pesada).",
        SemprePreparado => "Automático: Proficiência somada à Iniciativa.",
        _ when Pericias.TryGetValue(id, out var p) => $"Automático: proficiência em {p}.",
        _ => null,
    };
}
