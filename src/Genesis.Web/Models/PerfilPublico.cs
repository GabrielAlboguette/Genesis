namespace Genesis.Web.Models;

/// <summary>Perfil do jogador como os outros veem (função perfil_publico).</summary>
public sealed class PerfilPublico
{
    public string UserId { get; set; } = "";
    public string? Slug { get; set; }
    public string Nome { get; set; } = "";
    public string Papel { get; set; } = "jogador";
    public string? Cor { get; set; }
    public string? Fundo { get; set; }
    public PersonagemDestaque? Destaque { get; set; }
    public List<Elogio> Elogios { get; set; } = [];
    public int TotalElogios { get; set; }
    public bool JaElogieiHoje { get; set; }
    public string? Bio { get; set; }
    public string? Frase { get; set; }
    public string? Foto { get; set; }
    public DateTimeOffset? Desde { get; set; }
    public bool Banido { get; set; }
    public string? Banner { get; set; }
    public int BannerPosicao { get; set; } = 50;
    public List<ComentarioPerfil> Comentarios { get; set; } = [];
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
    public string? Slug { get; set; }
    public string? Cor { get; set; }
    public string Nome { get; set; } = "";
    public string Papel { get; set; } = "jogador";
    public string? Foto { get; set; }
    public string? Frase { get; set; }
    public int Mvps { get; set; }
    public int Titulos { get; set; }
}

public sealed class ComentarioPerfil
{
    public long Id { get; set; }
    public string AutorUser { get; set; } = "";
    public string? AutorSlug { get; set; }
    public List<Reacao> Reacoes { get; set; } = [];
    public string AutorNome { get; set; } = "";
    public string? AutorFoto { get; set; }
    public bool AutorGm { get; set; }
    public string Texto { get; set; } = "";
    public DateTimeOffset CriadoEm { get; set; }
    public bool PodeApagar { get; set; }
}

public sealed class Reacao
{
    public string Emoji { get; set; } = "";
    public int Total { get; set; }
    public bool Minha { get; set; }
}

public sealed class Elogio
{
    public long Id { get; set; }
    public string AutorUser { get; set; } = "";
    public string? AutorSlug { get; set; }
    public string AutorNome { get; set; } = "";
    public string? AutorFoto { get; set; }
    public string Texto { get; set; } = "";
    public DateTimeOffset CriadoEm { get; set; }
    public bool PodeApagar { get; set; }
}

public sealed class PersonagemDestaque
{
    public Guid Id { get; set; }
    public string? Nome { get; set; }
    public string? Alias { get; set; }
    public string? Raca { get; set; }
    public string? Classe { get; set; }
    public int? Nivel { get; set; }
    public string? Cor { get; set; }
    public string? Historia { get; set; }
    public string? Retrato { get; set; }
    public RetratoEnquadre? Enquadre { get; set; }
    public bool CartaoPublico { get; set; }
    public bool Abrir { get; set; }
}

/// <summary>Números do jogador (função perfil_numeros): estatísticas, presença e linha do tempo.</summary>
public sealed class PerfilNumeros
{
    public int Rolagens { get; set; }
    public int Vintes { get; set; }
    public int Uns { get; set; }
    public decimal? MediaD20 { get; set; }
    public string? PericiaTop { get; set; }
    public int PericiaTopVezes { get; set; }
    public int? MaiorTotal { get; set; }
    public int Sessoes { get; set; }
    public DateOnly? UltimaSessao { get; set; }
    public int NiveisSubidos { get; set; }
    public int Personagens { get; set; }
    /// <summary>Marco zero: números e conquistas contam a partir daqui.</summary>
    public DateTimeOffset? Desde { get; set; }
    public List<ConquistaObtida> Obtidas { get; set; } = [];
    public int Mvps { get; set; }
    public int Titulos { get; set; }
    public int ComentariosFeitos { get; set; }
    public int ElogiosRecebidos { get; set; }
    public int ElogiosFeitos { get; set; }
    public int Mensagens { get; set; }
    public List<EventoLinha> LinhaDoTempo { get; set; } = [];
}

public sealed class EventoLinha
{
    public DateTimeOffset Quando { get; set; }
    public string Tipo { get; set; } = "";
    public string Texto { get; set; } = "";

    public string Icone => Tipo switch
    {
        "entrou" => "🚪",
        "personagem" => "✨",
        "aposentou" => "🕯",
        "mvp" => "🏆",
        "titulo" => "👑",
        "conquista" => "🏅",
        _ => "•"
    };
}

public sealed class ConquistaObtida
{
    public string Codigo { get; set; } = "";
    public DateTimeOffset ObtidaEm { get; set; }
}
