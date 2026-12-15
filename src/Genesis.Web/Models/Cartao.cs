namespace Genesis.Web.Models;

/// <summary>Dados públicos do Cartão do personagem (função cartao_personagem).</summary>
public sealed class CartaoPersonagem
{
    public Guid Id { get; set; }
    public string Nome { get; set; } = "";
    public string? Raca { get; set; }
    public string? SubRaca { get; set; }
    public string? Cor { get; set; }
    public string? Emocao { get; set; }
    public int Nivel { get; set; } = 1;
    public string? Classe { get; set; }
    public List<ClasseNivel> Classes { get; set; } = [];
    public string? Alias { get; set; }
    public string? Idade { get; set; }
    public string? Altura { get; set; }
    public string? Alinhamento { get; set; }
    public string? Historia { get; set; }
    public string? Retrato { get; set; }
    public bool Publico { get; set; }
}
