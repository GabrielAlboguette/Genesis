namespace Genesis.Web.Models;

/// <summary>Linha da tabela "perfis".</summary>
public sealed class Perfil
{
    public string UserId { get; set; } = "";
    public string Nome { get; set; } = "";
    /// <summary>Nome no link do perfil (ex.: "sralba" → /perfil/sralba).</summary>
    public string? Slug { get; set; }
    public string Papel { get; set; } = "jogador";
    public DateTimeOffset CriadoEm { get; set; }
    /// <summary>Só do GM: a mesa que ele está mestrando agora (null = todas).</summary>
    public Guid? MesaAtual { get; set; }
    /// <summary>Banido pelo Mestre: não entra mais no site.</summary>
    public bool Banido { get; set; }
    /// <summary>Foto de perfil (imagem reduzida ou link).</summary>
    public string? Foto { get; set; }

    public bool EhGm => Papel == "gm";
}

/// <summary>Uma mesa (grupo de jogadores) no mesmo mundo.</summary>
public sealed class Mesa
{
    public Guid Id { get; set; }
    public string Nome { get; set; } = "";
    /// <summary>Dia do mundo nesta mesa (passagem de tempo)</summary>
    public int Dia { get; set; } = 1;
}
