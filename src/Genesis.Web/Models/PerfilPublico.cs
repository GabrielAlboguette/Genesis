namespace Genesis.Web.Models;

/// <summary>Perfil do jogador como os outros veem (função perfil_publico).</summary>
public sealed class PerfilPublico
{
    public string UserId { get; set; } = "";
    public string Nome { get; set; } = "";
    public string Papel { get; set; } = "jogador";
    public string? Bio { get; set; }
    public string? Frase { get; set; }
    public string? Foto { get; set; }
    public DateTimeOffset? Desde { get; set; }
    public bool Banido { get; set; }
    public int Mvps { get; set; }
    public List<MvpSessao> HistoricoMvp { get; set; } = [];
    public List<Titulo> Titulos { get; set; } = [];
    public List<PersonagemDoJogador> Personagens { get; set; } = [];

    public bool EhGm => Papel == "gm";
}

public sealed class MvpSessao
{
    public long Id { get; set; }
    public DateOnly Sessao { get; set; }
    public string? Nota { get; set; }
    public string? Mesa { get; set; }
}

public sealed class Titulo
{
    public long Id { get; set; }
    public string Nome { get; set; } = "";
    public string? Descricao { get; set; }
}

public sealed class PersonagemDoJogador
{
    /// <summary>Id da ficha (personagem atual) ou do registro antigo.</summary>
    public string Id { get; set; } = "";
    public string? Nome { get; set; }
    public string? Raca { get; set; }
    public string? Classe { get; set; }
    public int? Nivel { get; set; }
    public string? Retrato { get; set; }
    public RetratoEnquadre? Enquadre { get; set; }
    /// <summary>Ficha apagada: fica só a lembrança.</summary>
    public bool Antigo { get; set; }
    /// <summary>Quem está vendo pode abrir a ficha (dono ou Mestre).</summary>
    public bool Abrir { get; set; }
}

/// <summary>Linha da página "Jogadores" (função perfis_visiveis).</summary>
public sealed class PerfilResumo
{
    public string UserId { get; set; } = "";
    public string Nome { get; set; } = "";
    public string Papel { get; set; } = "jogador";
    public string? Foto { get; set; }
    public string? Frase { get; set; }
    public int Mvps { get; set; }
    public int Titulos { get; set; }
}
