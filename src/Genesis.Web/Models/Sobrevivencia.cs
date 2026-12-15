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
