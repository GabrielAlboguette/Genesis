namespace Genesis.Web.Models;

/// <summary>Listas fixas do sistema (vindas da Ficha_Genesis_2.4.xlsx).</summary>
public static class Regras
{
    public sealed record Atributo(string Sigla, string Nome);

    public static readonly Atributo[] Atributos =
    [
        new("FOR", "Força"),
        new("DES", "Destreza"),
        new("INT", "Inteligência"),
        new("SAB", "Sabedoria"),
        new("CAR", "Carisma"),
        new("CON", "Constituição"),
    ];

    public static string NomeAtributo(string sigla) =>
        Atributos.FirstOrDefault(a => a.Sigla == sigla)?.Nome ?? sigla;

    public sealed record Pericia(string Nome, string Atributo);

    public static readonly Pericia[] Pericias =
    [
        new("Atletismo", "FOR"), new("Brutalidade", "FOR"), new("Forja", "FOR"),
        new("Acrobacia", "DES"), new("Furtividade", "DES"), new("Prestidigitação", "DES"),
        new("Arcanismo", "INT"), new("História", "INT"), new("Investigação", "INT"),
        // Na planilha 2.4 Ciência está em INT; no livro revisado ela ficou só em SAB.
        new("Ciência", "SAB"),
        new("Percepção", "SAB"), new("Intuição", "SAB"), new("Medicina", "SAB"), new("Alquimia", "SAB"),
        new("Natureza", "SAB"), new("Venomancer", "SAB"), new("Culinária", "SAB"),
        new("Persuasão", "CAR"), new("Enganação", "CAR"), new("Intimidação", "CAR"), new("Performance", "CAR"),
        new("Resiliência", "CON"), new("Fôlego", "CON"),
    ];

    public sealed record Slot(string Chave, string Nome, bool Armadura = false);

    public static readonly Slot[] Slots =
    [
        new("armadura", "Armadura", Armadura: true),
        new("arma_principal", "Arma principal"),
        new("arma_secundaria", "Arma secundária"),
        new("diadema", "Diadema / Coroa / Tiara"),
        new("brinco_1", "Brinco 1"),
        new("brinco_2", "Brinco 2"),
        new("colar", "Colar"),
        new("pulseira", "Pulseira"),
        new("anel_1", "Anel 1"),
        new("anel_2", "Anel 2"),
        new("anel_3", "Anel 3"),
        new("anel_4", "Anel 4"),
        new("anel_5", "Anel 5"),
    ];

    /// <summary>Bônus que qualquer equipamento pode dar, além dos 6 atributos.</summary>
    public static readonly (string Chave, string Nome)[] BonusExtras =
    [
        ("HP", "HP"),
        ("RESISTENCIA", "Resistência"),
        ("BARREIRA", "Barreira"),
        ("DEF_CORTANTE", "Defesa Cortante"),
        ("DEF_PENETRANTE", "Defesa Penetrante"),
        ("DEF_MAGICA", "Defesa Mágica"),
    ];

    /// <summary>O que uma Habilidade única pode aumentar.</summary>
    public static IEnumerable<(string Chave, string Nome)> ChavesHabilidadeUnica =>
        Atributos.Select(a => (a.Sigla, a.Sigla))
            .Concat([("HP", "HP"), ("RESISTENCIA", "Resistência"), ("BARREIRA", "Barreira"), ("INICIATIVA", "Iniciativa"), ("SANIDADE", "Sanidade")])
            .Concat(BonusExtras.Where(b => b.Chave.StartsWith("DEF_")));

    public static IEnumerable<string> TodasChavesBonus =>
        Atributos.Select(a => a.Sigla).Concat(BonusExtras.Select(b => b.Chave));
}
