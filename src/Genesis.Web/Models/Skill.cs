namespace Genesis.Web.Models;

/// <summary>Uma habilidade do livro (wwwroot/data/skills.json, gerado por tools/extrair_skills.py).</summary>
public sealed class Skill
{
    public string Id { get; set; } = "";
    /// <summary>classe, subclasse, raca, subraca, feat, magia, cor</summary>
    public string Tipo { get; set; } = "";
    /// <summary>Nome da classe/raça/cor, "Feats" ou "Grimório"</summary>
    public string Origem { get; set; } = "";
    /// <summary>Subclasse ou sub-raça</summary>
    public string? Sub { get; set; }
    public int? Nivel { get; set; }
    public string? Categoria { get; set; }
    public string Nome { get; set; } = "";
    public string Descricao { get; set; } = "";
    /// <summary>Texto entre parênteses no título, ex.: "Reação, 2 P.D."</summary>
    public string? Tags { get; set; }
    /// <summary>Usos por descanso longo</summary>
    public int? Pd { get; set; }
    /// <summary>Atributo da CD (CD = Proficiência + atributo)</summary>
    public string? Cd { get; set; }
    /// <summary>Atributo da escola (magias)</summary>
    public string? Atributo { get; set; }
    public List<SkillDado> Dados { get; set; } = [];
}

public sealed class SkillDado
{
    public int Qtd { get; set; }
    public int Lados { get; set; }
    public string? Atributo { get; set; }

    public string Texto => $"{Qtd}d{Lados}{(Atributo is null ? "" : $" + {Atributo}")}";
}

/// <summary>Linha da tabela "rolagens" (com o nome do personagem e do jogador embutidos).</summary>
public sealed class Rolagem
{
    public long Id { get; set; }
    /// <summary>Vazio nas rolagens de NPC</summary>
    public Guid? FichaId { get; set; }
    public Guid? MesaId { get; set; }
    public string UserId { get; set; } = "";
    public string Rotulo { get; set; } = "";
    public string Expressao { get; set; } = "";
    public List<int> Dados { get; set; } = [];
    public int Modificador { get; set; }
    public int Total { get; set; }
    public DateTimeOffset CriadoEm { get; set; }
    public string Modo { get; set; } = "normal";
    public bool Secreta { get; set; }
    /// <summary>O d20 que valeu (só em rolagens de 1d20)</summary>
    public int? D20Natural { get; set; }
    public FichaDaRolagem? Fichas { get; set; }
    public Guid? NpcId { get; set; }
    public NpcNome? Npcs { get; set; }
    /// <summary>Preenchido nas rolagens feitas pelo chat (/r)</summary>
    public string? Autor { get; set; }
    /// <summary>ficha ou chat</summary>
    public string Origem { get; set; } = "ficha";

    public string QuemRolou => Fichas?.NomePersonagem ?? Npcs?.Nome ?? Autor ?? "?";

    public string DadosTexto => string.Join(", ", Dados);
    public bool Critico => D20Natural == 20;
    public bool FalhaCritica => D20Natural == 1;
    /// <summary>Jogador rolou em segredo: o servidor não devolve o resultado</summary>
    public bool Oculta => Secreta && Dados.Count == 0;
}

public sealed class NpcNome
{
    public string Nome { get; set; } = "";
}

public sealed class FichaDaRolagem
{
    public string NomePersonagem { get; set; } = "";
    public PerfilNome? Perfis { get; set; }
}
