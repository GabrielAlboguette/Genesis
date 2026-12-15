namespace Genesis.Web.Models;

/// <summary>Linha da tabela "campanha": sessão, quest, lore ou nota privada do Mestre.</summary>
public sealed class EntradaCampanha
{
    public Guid Id { get; set; }
    /// <summary>sessao, quest, lore ou nota</summary>
    public string Tipo { get; set; } = "sessao";
    public string Titulo { get; set; } = "";
    public string Conteudo { get; set; } = "";
    /// <summary>Revelado aos jogadores</summary>
    public bool Visivel { get; set; }
    /// <summary>Quests: ativa, concluida ou falhou</summary>
    public string? Status { get; set; }
    public DateOnly? DataSessao { get; set; }
    public DateTimeOffset CriadoEm { get; set; }
    /// <summary>Mesas que podem ler (vazio = todas as mesas)</summary>
    public List<Guid> Mesas { get; set; } = [];
}
