using System.Text.RegularExpressions;

namespace Genesis.Web.Models;

/// <summary>Linha da tabela "npcs" (só o GM vê).</summary>
public sealed class Npc
{
    public Guid Id { get; set; }
    public string Nome { get; set; } = "";
    /// <summary>npc, monstro ou chefe</summary>
    public string Tipo { get; set; } = "npc";
    public int Nivel { get; set; } = 1;
    public NpcDados Dados { get; set; } = new();
}

public sealed class NpcDados
{
    public int Hp { get; set; } = 10;
    public int Barreira { get; set; }
    public int Resistencia { get; set; } = 10;
    /// <summary>Bônus somado ao 1d20 de iniciativa</summary>
    public int Iniciativa { get; set; }
    public Dictionary<string, int> Atributos { get; set; } = Regras.Atributos.ToDictionary(a => a.Sigla, _ => 1);
    public List<AtaqueNpc> Ataques { get; set; } = [];
    public string Habilidades { get; set; } = "";
    public string Anotacoes { get; set; } = "";

    public void Normalizar()
    {
        Atributos ??= new();
        foreach (var a in Regras.Atributos)
            Atributos.TryAdd(a.Sigla, 1);
        Ataques ??= [];
    }
}

public sealed class AtaqueNpc
{
    public string Nome { get; set; } = "";
    /// <summary>Bônus de acerto (1d20 + acerto)</summary>
    public int Acerto { get; set; }
    /// <summary>Expressão de dano, ex.: "2d6+3"</summary>
    public string Dano { get; set; } = "";
}

/// <summary>Linha da tabela "combates".</summary>
public sealed class Combate
{
    public Guid Id { get; set; }
    public string Nome { get; set; } = "Combate";
    public bool Ativo { get; set; } = true;
    public int Rodada { get; set; } = 1;
    public int Turno { get; set; }
    public Guid? MesaId { get; set; }
    public List<Participante> Participantes { get; set; } = [];
}

public sealed class Participante
{
    public string Id { get; set; } = Guid.NewGuid().ToString("N")[..8];
    /// <summary>ficha ou npc</summary>
    public string Tipo { get; set; } = "npc";
    public Guid RefId { get; set; }
    public string Nome { get; set; } = "";
    public int? Iniciativa { get; set; }
    /// <summary>Só NPCs (o HP dos personagens fica na ficha)</summary>
    public int? Hp { get; set; }
    public int? HpMax { get; set; }
    public int? Barreira { get; set; }
    public List<string> Condicoes { get; set; } = [];
    /// <summary>Escondido dos jogadores</summary>
    public bool Oculto { get; set; }
    /// <summary>Só na visão dos jogadores: "de pé", "ferido", "caído"</summary>
    public string? Estado { get; set; }
}

/// <summary>Expressão de dados simples: "2d6+3", "1d8", "d20-1".</summary>
public readonly record struct ExpressaoDado(int Qtd, int Lados, int Bonus)
{
    private static readonly Regex Padrao = new(@"^\s*(\d*)\s*[dD]\s*(\d+)\s*(?:([+-])\s*(\d+))?\s*$");

    public static bool TentarLer(string? texto, out ExpressaoDado dado)
    {
        dado = default;
        var m = Padrao.Match(texto ?? "");
        if (!m.Success) return false;
        var qtd = m.Groups[1].Value == "" ? 1 : int.Parse(m.Groups[1].Value);
        var lados = int.Parse(m.Groups[2].Value);
        var bonus = m.Groups[4].Success ? int.Parse(m.Groups[4].Value) * (m.Groups[3].Value == "-" ? -1 : 1) : 0;
        if (qtd is < 1 or > 40 || lados is not (2 or 4 or 6 or 8 or 10 or 12 or 20 or 100)) return false;
        dado = new ExpressaoDado(qtd, lados, bonus);
        return true;
    }
}

public static class Condicoes
{
    public static readonly string[] Comuns =
    [
        "Atordoado", "Envenenado", "Caído", "Cego", "Surdo", "Amedrontado", "Enfeitiçado",
        "Paralisado", "Agarrado", "Contido", "Invisível", "Concentrando", "Sangrando", "Exausto"
    ];
}
