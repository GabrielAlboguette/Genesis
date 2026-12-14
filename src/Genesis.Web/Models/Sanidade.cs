namespace Genesis.Web.Models;

/// <summary>Faixas de Sanidade e os efeitos de cada uma (regra da mesa).</summary>
public static class Sanidade
{
    public sealed record Faixa(int Min, int Max, string Nome, string Efeito, string Classe);

    public static readonly Faixa[] Faixas =
    [
        new(80, 999, "Mente estável", "Nenhum efeito.", "san-ok"),
        new(51, 79, "Abalado", "Desvantagem em testes de Intuição e Investigação. Pesadelos leves.", "san-1"),
        new(26, 50, "Perturbado", "Desvantagem em todos os testes mentais (INT, SAB, CAR). Alucinações breves, a critério do Mestre.", "san-2"),
        new(1, 25, "À beira da loucura", "Desvantagem em todos os testes. Pode não distinguir aliados de inimigos em momentos de estresse extremo.", "san-3"),
        new(int.MinValue, 0, "Perda total de controle", "O Mestre assume as ações do personagem até ele recuperar ao menos 1 ponto de Sanidade.", "san-0"),
    ];

    public static Faixa De(int valor) => Faixas.First(f => valor >= f.Min && valor <= f.Max);

    /// <summary>
    /// Motivo da desvantagem num teste (atributo ou perícia), ou nulo se a Sanidade não atrapalha.
    /// Vale para testes, não para ataques nem dano.
    /// </summary>
    public static string? Desvantagem(int valor, string? atributo, string? pericia)
    {
        if (valor <= 25) return "Sanidade 25 ou menos: desvantagem em todos os testes";
        if (valor <= 50 && atributo is "INT" or "SAB" or "CAR") return "Sanidade 50 ou menos: desvantagem em testes mentais";
        if (valor <= 79 && pericia is "Intuição" or "Investigação") return "Sanidade 79 ou menos: desvantagem em Intuição e Investigação";
        return null;
    }
}
