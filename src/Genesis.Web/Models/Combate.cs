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
    public DateTimeOffset AtualizadoEm { get; set; }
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
    /// <summary>Rodadas que faltam de cada condição (condição sem entrada aqui = sem prazo)</summary>
    public Dictionary<string, int> Duracoes { get; set; } = new();
    /// <summary>Escondido dos jogadores</summary>
    public bool Oculto { get; set; }
    /// <summary>Só na visão dos jogadores: "de pé", "ferido", "caído"</summary>
    public string? Estado { get; set; }
}

/// <summary>Expressão de dados simples: "2d6+3", "1d8", "d20-1".</summary>
public readonly record struct ExpressaoDado(int Qtd, int Lados, int Bonus)
{
    // no máximo 3 dígitos em cada número: "1d99999999999" não estoura a conversão
    private static readonly Regex Padrao = new(@"^\s*(\d{0,3})\s*[dD]\s*(\d{1,3})\s*(?:([+-])\s*(\d{1,3}))?\s*$");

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

/// <summary>Efeitos de Status do livro (Mecânicas de Ações).</summary>
public static class Condicoes
{
    public static readonly Dictionary<string, string> Efeitos = new()
    {
        ["Cegueira"] = "Falha em testes que dependam da visão. Ataques têm 0 de acerto.",
        ["Charme"] = "Trate o encantador como aliado. Não pode causar dano a ele.",
        ["Surdez"] = "Falha em testes que dependem da audição.",
        ["Pavor"] = "Desvantagem em testes mentais e não pode se aproximar da fonte.",
        ["Agarrado"] = "Não pode se afastar.",
        ["Incapacitado"] = "Não pode agir. Falha em testes automaticamente.",
        ["Invisível"] = "Ataques contra você têm desvantagem. Está escondido automaticamente.",
        ["Escondido"] = "Ataques contra alvos desavisados têm vantagem.",
        ["Paralisado"] = "Condição de incapacitado. Recebe acertos automáticos em melee.",
        ["Petrificado"] = "Como paralisado, mas com resistência a todo dano e imune a veneno.",
        ["Envenenado"] = "Desvantagem em testes. Inimigos têm vantagem contra suas magias.",
        ["Caído"] = "Só pode rastejar (3m). Ataques corpo-a-corpo contra você têm vantagem.",
        ["Restringido"] = "Desvantagem em ataques. Não pode se mover.",
        ["Enraizado"] = "Recebe todos os ataques com vantagem. Não pode se mover.",
        ["Atordoado"] = "Não pode agir. Todos os ataques contra você têm vantagem.",
        ["Arruinado"] = "Desabilita um equipamento, mas não desabilita equipamentos lendários ou míticos.",
        ["Inconsciente"] = "Incapacitado. Não pode falar ou interagir.",
    };

    public static IEnumerable<string> Comuns => Efeitos.Keys;

    public static string Efeito(string nome) => Efeitos.GetValueOrDefault(nome) ?? "";

    /// <summary>Texto do chip: "Envenenado · 2 rodadas"</summary>
    public static string Rotulo(string nome, int? rodadas) =>
        rodadas is int r ? $"{nome} · {r} {(r == 1 ? "rodada" : "rodadas")}" : nome;
}

/// <summary>Condição ativa vinda do combate (para mostrar na ficha).</summary>
public sealed class CondicaoAtiva
{
    public string Nome { get; set; } = "";
    public int? Rodadas { get; set; }
    public string? Combate { get; set; }
}
