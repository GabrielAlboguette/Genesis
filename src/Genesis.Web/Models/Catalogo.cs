namespace Genesis.Web.Models;

public sealed class Classe
{
    public string Nome { get; set; } = "";
    public int BonusHp { get; set; }
    public bool Liberada { get; set; } = true;
    /// <summary>Classe conjuradora: o nível dela define o acesso a magias</summary>
    public bool Conjuradora { get; set; }
    public int Ordem { get; set; }
}

public sealed class Raca
{
    public string Nome { get; set; } = "";
    public bool Liberada { get; set; } = true;
    public int Ordem { get; set; }
}

public sealed class SubRaca
{
    public string Raca { get; set; } = "";
    public string Nome { get; set; } = "";
    public bool Liberada { get; set; } = true;
    public int Ordem { get; set; }
}

public sealed class Cor
{
    public string Nome { get; set; } = "";
    public int BonusHp { get; set; }
    public string? Explicacao { get; set; }
    public string? Emocao { get; set; }
    public string? ResistenciaA { get; set; }
    public string? EfeitoControle { get; set; }
    public string? EfeitoFalha { get; set; }
    public int Ordem { get; set; }
}

public sealed class Comida
{
    public long Id { get; set; }
    public string Nome { get; set; } = "";
    public decimal Peso { get; set; }
    public int Fome { get; set; }
    public int Sede { get; set; }
}
