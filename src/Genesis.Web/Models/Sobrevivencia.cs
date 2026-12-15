namespace Genesis.Web.Models;

/// <summary>
/// As Três Barras da Morte Lenta (livro): Fome (2), Sede (4) e Exaustão (6).
/// Na ficha são barras que começam cheias; cada ponto a menos é 1 nível.
/// </summary>
public static class Sobrevivencia
{
    public const int FomeMax = 2, SedeMax = 4, ExaustaoMax = 6;

    private static readonly string[] EfeitosExaustao =
    [
        "−2 em Iniciativa e testes de Destreza",
        "Desvantagem em testes de magia e perícias mentais",
        "Metade da velocidade de movimento",
        "Não pode usar Habilidades de Classe ou Magias",
        "Apaga em combate (inconsciente por 1d4 turnos)",
        "Morte por colapso total do corpo e da alma",
    ];

    public static int NivelFome(FichaDados d) => Math.Clamp(FomeMax - d.Fome, 0, FomeMax);
    public static int NivelSede(FichaDados d) => Math.Clamp(SedeMax - d.Sede, 0, SedeMax);
    public static int NivelExaustao(FichaDados d) => Math.Clamp(ExaustaoMax - d.Exaustao, 0, ExaustaoMax);

    // ------------------------------------------------------------ penalidades automáticas

    /// <summary>−2 de Resistência por nível de Sede.</summary>
    public static int PenalidadeResistencia(FichaDados d) => -2 * Math.Min(NivelSede(d), 3);

    /// <summary>−2 de Iniciativa a partir de Exaustão 1.</summary>
    public static int PenalidadeIniciativa(FichaDados d) => NivelExaustao(d) >= 1 ? -2 : 0;

    /// <summary>Exaustão 3: metade da velocidade de movimento.</summary>
    public static int Movimento(FichaDados d) => NivelExaustao(d) >= 3 ? d.Movimento / 2 : d.Movimento;

    /// <summary>Exaustão 4: não pode usar Habilidades de Classe ou Magias.</summary>
    public static bool BloqueiaClasseEMagia(FichaDados d) => NivelExaustao(d) >= 4;

    /// <summary>Sede 4 (desmaiado) ou Exaustão 6 (colapso): o personagem não age.</summary>
    public static string? Impedido(FichaDados d) =>
        NivelExaustao(d) >= 6 ? "Exaustão 6: colapso total do corpo e da alma."
        : NivelSede(d) >= 4 ? "Sede 4: o personagem está desmaiado até ser hidratado."
        : null;

    /// <summary>
    /// Penalidade de um teste de atributo/perícia ou de um acerto mágico:
    /// bônus a somar (negativo) e motivos de desvantagem.
    /// </summary>
    public static (int Bonus, List<string> Desvantagens, List<string> Motivos) Teste(FichaDados d, string? atributo, bool acertoMagico = false)
    {
        var bonus = 0;
        var desv = new List<string>();
        var motivos = new List<string>();
        var sede = Math.Min(NivelSede(d), 3);
        if (sede > 0 && atributo is "FOR" or "DES" or "CON")
        {
            bonus -= 2 * sede;
            motivos.Add($"Sede {sede}: −{2 * sede}");
        }
        var ex = NivelExaustao(d);
        if (ex >= 1 && atributo == "DES")
        {
            bonus -= 2;
            motivos.Add("Exaustão 1: −2 em DES");
        }
        if (ex >= 2 && (acertoMagico || atributo is "INT" or "SAB" or "CAR"))
            desv.Add(acertoMagico ? "Exaustão 2: desvantagem em magia" : "Exaustão 2: desvantagem em perícias mentais");
        if (NivelFome(d) >= 2 && atributo == "CON")
            desv.Add("Fome 2: desvantagem em CON");
        return (bonus, desv, motivos);
    }

    // ------------------------------------------------------------ comidas do catálogo
    // O catálogo usa uma escala de 0 a 100 (negativo = mata a fome/sede).
    // Conversão para os níveis do livro:
    //   Fome:  −50 ou mais forte → refeição completa (tira todos os níveis); −20 a −49 → 1 nível; menos que isso é lanche (0).
    //   Sede:  −50 ou mais forte → 1 porção (tira 1 nível, como a água); +50 ou mais → dá 1 nível de Sede (ex.: café solúvel).

    /// <summary>Níveis que a comida tira: Fome (2 = todos) e Sede (negativo = dá sede).</summary>
    public static (int Fome, int Sede) NiveisComida(int fome, int sede)
    {
        var f = fome <= -50 ? FomeMax : fome <= -20 ? 1 : 0;
        var s = sede <= -50 ? 1 : sede >= 50 ? -1 : 0;
        return (f, s);
    }

    public static string TextoComida(int fome, int sede)
    {
        var (f, s) = NiveisComida(fome, sede);
        var partes = new List<string>();
        if (f >= FomeMax) partes.Add("refeição completa");
        else if (f == 1) partes.Add("−1 nível de Fome");
        if (s > 0) partes.Add("−1 nível de Sede");
        else if (s < 0) partes.Add("+1 nível de Sede");
        return partes.Count == 0 ? "lanche (não tira níveis)" : string.Join(" · ", partes);
    }

    /// <summary>Linhas de efeito para mostrar na ficha (vazio = tudo em dia).</summary>
    public static List<(string Titulo, string Efeito, bool Grave)> Efeitos(FichaDados d)
    {
        var lista = new List<(string, string, bool)>();
        var fome = NivelFome(d);
        if (fome >= 2) lista.Add(($"Fome {fome}", "1d6 de dano ao acordar e desvantagem em testes de Constituição", true));
        else if (fome == 1) lista.Add(("Fome 1", "Mais um dia sem comer e chega a 2 níveis (1d6 de dano ao acordar)", false));

        var sede = NivelSede(d);
        if (sede >= 4) lista.Add(($"Sede {sede}", "Desmaiado até ser hidratado", true));
        else if (sede > 0) lista.Add(($"Sede {sede}", $"−{2 * sede} em perícias físicas (FOR, DES, CON) e −{2 * sede} de Resistência", sede >= 3));

        var ex = NivelExaustao(d);
        if (ex > 0) lista.Add(($"Exaustão {ex}", string.Join(" · ", EfeitosExaustao.Take(ex)), ex >= 4));
        return lista;
    }
}
