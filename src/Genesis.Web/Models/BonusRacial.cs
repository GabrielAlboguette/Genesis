namespace Genesis.Web.Models;

/// <summary>
/// "Aumento no Valor de Habilidade" das raças e sub-raças (livro do Homebrewery).
/// Quando há mais de uma opção ("ou" ou "/"), o jogador escolhe uma.
/// O Humano escolhe dois atributos diferentes para +1.
/// </summary>
public static class BonusRacial
{
    public sealed record Regra(string Origem, int Pontos, string[] Opcoes, int Escolhas = 1)
    {
        public bool Fixo => Opcoes.Length == Escolhas;
    }

    private static readonly string[] Todos = ["FOR", "DES", "CON", "INT", "SAB", "CAR"];

    private static Regra R(string origem, int pontos, params string[] opcoes) => new(origem, pontos, opcoes);

    /// <summary>Bônus da raça (chave = nome da raça no catálogo).</summary>
    public static readonly Dictionary<string, Regra> Racas = new(StringComparer.OrdinalIgnoreCase)
    {
        ["Híbrido"] = R("Híbrido", 2, "DES", "CAR"),
        ["Vampiro"] = R("Vampiro", 2, "CAR"),
        ["Revenant"] = R("Revenant", 2, "CON"),
        ["Fada"] = R("Fada", 2, "CAR"),
        ["Humano"] = new("Humano", 1, Todos, Escolhas: 2),
        ["Anjo"] = R("Anjo", 2, "CAR"),
        ["Thal’vorae"] = R("Thal’vorae", 2, "SAB"),
        ["Anão"] = R("Anão", 2, "CON"),
        ["Draconiano"] = R("Draconiano", 2, "CON"),
        ["Yokai"] = R("Yokai", 2, "CAR"),
        ["Alvorion"] = R("Alvorion", 2, "CON"),
        ["Echo"] = R("Echo", 2, "INT"),
        // Dakar e Elfo: a raça não dá atributo (só as sub-raças dos Elfos)
    };

    /// <summary>Bônus da sub-raça (chave = nome da sub-raça no catálogo).</summary>
    public static readonly Dictionary<string, Regra> SubRacas = new(StringComparer.OrdinalIgnoreCase)
    {
        ["Híbrido de Lobo"] = R("Híbrido de Lobo", 1, "CON"),
        ["Híbrido de Raposa"] = R("Híbrido de Raposa", 1, "CAR"),
        ["Híbrido de Gato"] = R("Híbrido de Gato", 1, "SAB"),
        ["Linhagem Pura"] = R("Linhagem Pura", 2, "INT", "CON"),
        ["Linhagem Corvo"] = R("Linhagem Corvo", 1, "DES"),
        ["Revenant Vingativo"] = R("Revenant Vingativo", 1, "FOR", "DES"),
        ["Revenant Guardião"] = R("Revenant Guardião", 1, "SAB", "CON"),
        ["Humanos APEX"] = R("Humanos APEX", 1, "INT", "DES"),
        ["Humanos Imperiais"] = R("Humanos Imperiais", 1, "CON"),
        ["Celestian"] = R("Celestian", 1, "SAB"),
        ["Banidos"] = R("Banidos", 1, "FOR", "DES"),
        ["Metálicos"] = R("Metálicos", 1, "INT"),
        ["Ondarins"] = R("Ondarins", 1, "FOR", "CON"),
        ["Sirenyas"] = R("Sirenyas", 1, "CAR"),
        ["Anão das Forjas"] = R("Anão das Forjas", 1, "FOR"),
        ["Anão da Montanha Viva"] = R("Anão da Montanha Viva", 1, "SAB"),
        ["Anão do Sangue de Ferro"] = R("Anão do Sangue de Ferro", 1, "DES"),
        ["Herdeiros de Zarathûl"] = R("Herdeiros de Zarathûl", 1, "FOR"),
        ["Drakônimos"] = R("Drakônimos", 1, "INT"),
        ["Pariahs"] = R("Pariahs", 1, "DES", "SAB"),
        ["Alvarinos"] = R("Alvarinos", 1, "INT", "CAR"),
        ["Silvanis"] = R("Silvanis", 1, "SAB", "DES"),
        ["Glacien"] = R("Glacien", 1, "CON", "FOR"),
        ["Umbraelis"] = R("Umbraelis", 1, "SAB", "DES"),
        ["Máscara Branca"] = R("Máscara Branca", 1, "SAB"),
        ["Máscara Vermelha"] = R("Máscara Vermelha", 1, "FOR"),
        ["Máscara Roxa"] = R("Máscara Roxa", 1, "CAR"),
        ["Legionários do Alvorecer"] = R("Legionários do Alvorecer", 1, "FOR"),
        ["Errantes do Fragmento"] = R("Errantes do Fragmento", 1, "DES"),
        ["Zeladores do Fragmento"] = R("Zeladores do Fragmento", 1, "SAB"),
        ["Andarilhos da Lua Cheia"] = R("Andarilhos da Lua Cheia", 1, "DES"),
        ["Guardiões do Espelho"] = R("Guardiões do Espelho", 1, "CAR"),
    };

    /// <summary>As regras que valem para esta raça/sub-raça, com a chave usada nas escolhas ("raca"/"sub").</summary>
    public static IEnumerable<(string Chave, Regra Regra)> Regras(string? raca, string? subRaca)
    {
        if (!string.IsNullOrWhiteSpace(raca) && Racas.TryGetValue(raca.Trim(), out var r)) yield return ("raca", r);
        if (!string.IsNullOrWhiteSpace(subRaca) && SubRacas.TryGetValue(subRaca.Trim(), out var s)) yield return ("sub", s);
    }

    /// <summary>Atributos escolhidos (ou fixos) de uma regra; escolhas inválidas são ignoradas.</summary>
    public static List<string> Escolhidos(Regra regra, Dictionary<string, List<string>> escolhas, string chave)
    {
        if (regra.Fixo) return [.. regra.Opcoes];
        var lista = escolhas.GetValueOrDefault(chave) ?? [];
        return lista.Where(regra.Opcoes.Contains).Distinct().Take(regra.Escolhas).ToList();
    }

    /// <summary>Bônus por atributo (ex.: {"CON": 2, "SAB": 1}).</summary>
    public static Dictionary<string, int> Calcular(string? raca, string? subRaca, Dictionary<string, List<string>> escolhas)
    {
        var total = new Dictionary<string, int>();
        foreach (var (chave, regra) in Regras(raca, subRaca))
            foreach (var attr in Escolhidos(regra, escolhas, chave))
                total[attr] = total.GetValueOrDefault(attr) + regra.Pontos;
        return total;
    }

    /// <summary>Regras que ainda esperam a escolha do jogador.</summary>
    public static List<(string Chave, Regra Regra)> Pendentes(string? raca, string? subRaca, Dictionary<string, List<string>> escolhas) =>
        Regras(raca, subRaca).Where(x => Escolhidos(x.Regra, escolhas, x.Chave).Count < x.Regra.Escolhas).ToList();

    /// <summary>Texto curto: "+2 CON (Alvorion) · +1 SAB (Zeladores do Fragmento)".</summary>
    public static string Texto(Regra r) =>
        r.Escolhas > 1 ? $"+{r.Pontos} em {r.Escolhas} atributos à escolha ({r.Origem})"
        : r.Fixo ? $"+{r.Pontos} {r.Opcoes[0]} ({r.Origem})"
        : $"+{r.Pontos} {string.Join(" ou ", r.Opcoes)} ({r.Origem})";
}
